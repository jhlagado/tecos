"""Prepare the exact ROM81403 input tree.

Only a root allocation permits copying.
No compiler or child process is used.
"""
import time
ENTRY = time.clock_gettime_ns(time.CLOCK_BOOTTIME)
import resource
ENTRY_USAGE = resource.getrusage(resource.RUSAGE_SELF)
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import signal
import stat
import sys
import traceback

HERE = Path(__file__).resolve().parent
ROOT = Path('/workspace/scratch/p5-dbe53-rom81403')
RECEIPT = Path('/workspace/scratch/p5-dbe53-rom81403.preparation.dat')
FAILURE = Path('/workspace/scratch/romprep1.fail')
ALLOCATION = Path('/workspace/scratch/romprep1.alc')
PRESTART = Path('/workspace/scratch/romprep1.hst')
DEADLINE = ENTRY + 120000000000
SIGNALS = set()
AUTHORISED = False
CREATED = False
COPIED = []
ACTIVE = 'entry'
CONTEXT = {}


def need(value, message):
    if not value:
        raise ValueError(message)


def now():
    return time.clock_gettime_ns(time.CLOCK_BOOTTIME)


def clock(tail=False):
    limit = DEADLINE if tail else DEADLINE - 2000000000
    need(not SIGNALS and now() < limit, 'original DATA interval or signal')


def latch(number, _frame):
    SIGNALS.add(number)


def usage(value):
    return {name: getattr(value, name) for name in dir(value) if name.startswith('ru_')}


def stable(value):
    return (value.st_dev, value.st_ino, value.st_size, value.st_mtime_ns,
            value.st_ctime_ns, value.st_nlink, stat.S_IMODE(value.st_mode))


def safe_relative(text):
    value = PurePosixPath(text)
    need(text and not value.is_absolute() and str(value) == text and
         all(part not in ('.', '..') for part in value.parts), 'literal contained relative')
    return text


def parents(path):
    need(path.is_absolute(), 'absolute path')
    for parent in path.parents:
        need(stat.S_ISDIR(parent.lstat().st_mode), 'plain parent directory')


# Bind the descriptor and its path before
# and after the complete EOF read.
def read_file(path, maximum, expected=None, retain=False, tail=False, failure_retention=False):
    path = Path(path)
    parents(path)
    before = path.lstat()
    need(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and
         before.st_size <= maximum, 'bounded regular input: ' + str(path))
    if expected is not None:
        need(str(path.resolve()) == expected['realpath'] and
             before.st_size == expected['bytes'] and
             oct(stat.S_IMODE(before.st_mode)) == expected['mode'], 'exact input metadata')
    value = hashlib.sha256()
    total = 0
    parts = []
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        descriptor = os.fstat(fd)
        need(stable(before) == stable(descriptor), 'opened input identity')
        while True:
            if not failure_retention:
                clock(tail)
            block = os.read(fd, 131072)
            if not block:
                break
            total += len(block)
            need(total <= maximum, 'read byte cap')
            value.update(block)
            if retain:
                parts.append(block)
        after = os.fstat(fd)
    finally:
        os.close(fd)
    need(total == before.st_size and stable(before) == stable(after) == stable(path.lstat()),
         'stable complete input EOF')
    digest = value.hexdigest()
    if expected is not None:
        need(digest == expected['sha256'], 'exact input digest: ' + str(path))
    result = dict(path=str(path), realpath=str(path.resolve()), bytes=total,
                  mode=oct(stat.S_IMODE(after.st_mode)), sha256=digest)
    return (result, b''.join(parts)) if retain else result


def data(path, maximum):
    row, raw = read_file(path, maximum, retain=True)
    return json.loads(raw), row


def check_members(offer):
    need(len(offer['members']) == len({row['path'] for row in offer['members']}), 'unique source/provider members')
    for row in offer['members']:
        read_file(row['path'], row['bytes'], row)


def runtime_sets(runtime):
    for row in runtime['symlinks']:
        path = Path(row['path'])
        need(path.is_symlink() and os.readlink(path) == row['target'] and
             str(path.resolve()) == row['realpath'], 'exact runtime alias')
    for name in runtime['absentPaths']:
        need(not os.path.lexists(name), 'runtime absence')
    for tree in runtime['closedTrees']:
        root = Path(tree['path'])
        need(root.resolve() == root and stat.S_ISDIR(root.lstat().st_mode), 'canonical runtime directory')
        files, directories = set(), set()
        for current, dirs, names in os.walk(root, followlinks=False):
            if Path(current) == root:
                dirs[:] = [name for name in dirs if name not in tree.get('excludedTopDirectories', [])]
            for name in dirs + names:
                clock()
                path = Path(current) / name
                relative = path.relative_to(root).as_posix()
                kind = path.lstat().st_mode
                if stat.S_ISREG(kind):
                    files.add(relative)
                elif stat.S_ISDIR(kind):
                    directories.add(relative)
                else:
                    raise ValueError('special runtime tree entry')
        need(files == set(tree['files']) and directories == set(tree['directories']), 'complete runtime tree set')


def sync_dir(path, tail=False, failure_retention=False):
    if not failure_retention:
        clock(tail)
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def write_all(fd, block, tail=False, failure_retention=False):
    pending = memoryview(block)
    while pending:
        if not failure_retention:
            clock(tail)
        written = os.write(fd, pending)
        need(written > 0, 'positive complete write')
        pending = pending[written:]


# A failed copy leaves its first partial
# destination for independent review.
def copy_one(row):
    clock()
    source = Path(row['source']['path'])
    target = Path(row['destination']['path'])
    parents(source)
    parents(target)
    need(source.resolve() == source and target.parent.resolve() == target.parent,
         'canonical copy paths')
    before = source.lstat()
    want = row['source']
    need(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and
         before.st_size == want['bytes'] and oct(stat.S_IMODE(before.st_mode)) == want['mode'], 'copy source metadata')
    dst = None
    digest = hashlib.sha256()
    total = 0
    src = os.open(source, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        need(stable(before) == stable(os.fstat(src)), 'copy source descriptor')
        clock()
        dst = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
        os.fchmod(dst, 0o600)
        while True:
            clock()
            block = os.read(src, 131072)
            if not block:
                break
            total += len(block)
            need(total <= want['bytes'], 'copy overflow')
            digest.update(block)
            write_all(dst, block)
        need(total == want['bytes'] and digest.hexdigest() == want['sha256'] and
             stable(before) == stable(os.fstat(src)) == stable(source.lstat()), 'complete stable source copy')
        os.fsync(dst)
        stored = os.fstat(dst)
        need(stat.S_ISREG(stored.st_mode) and stored.st_nlink == 1 and
             stored.st_size == total and stat.S_IMODE(stored.st_mode) == 0o600,
             'complete destination descriptor')
    finally:
        try:
            if dst is not None:
                os.close(dst)
        finally:
            os.close(src)
    actual = read_file(target, total, row['destination'])
    need(stable(stored) == stable(target.lstat()), 'destination remained the created file')
    return dict(relative=row['destination']['relative'], source=want,
                destination=actual)


def census(recipe):
    files, directories, links = set(), set(), set()
    need(ROOT.resolve() == ROOT and stat.S_ISDIR(ROOT.lstat().st_mode) and
         stat.S_IMODE(ROOT.stat().st_mode) == 0o700, 'private root')
    for current, dirs, names in os.walk(ROOT, followlinks=False):
        for name in dirs + names:
            clock()
            path = Path(current) / name
            relative = path.relative_to(ROOT).as_posix()
            value = path.lstat()
            if stat.S_ISREG(value.st_mode):
                need(value.st_nlink == 1 and stat.S_IMODE(value.st_mode) == 0o600, 'private regular file')
                files.add(relative)
            elif stat.S_ISDIR(value.st_mode):
                need(stat.S_IMODE(value.st_mode) == 0o700, 'private directory')
                directories.add(relative)
            elif stat.S_ISLNK(value.st_mode):
                links.add(relative)
            else:
                raise ValueError('special prepared entry')
            need(len(files) <= 240 and len(directories) <= 35 and len(links) <= 1, 'finite prepared census')
    need(files == {row['destination']['relative'] for row in recipe['rows']} and
         directories == set(recipe['directories']) and links == {recipe['alias']['relative']}, 'complete prepared census')
    alias = ROOT / recipe['alias']['relative']
    need(os.readlink(alias) == '../../package' and str(alias.resolve()) == recipe['alias']['canonicalTarget'], 'sole contained package alias')
    actual = []
    for row in recipe['rows']:
        actual.append(read_file(row['destination']['path'], row['destination']['bytes'], row['destination']))
    return actual


def put(path, value, failure_retention=False):
    raw = (json.dumps(value, separators=(',', ':'), allow_nan=False) + '\n').encode()
    need(len(raw) <= 262144, '256KiB complete receipt cap')
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    try:
        os.fchmod(fd, 0o600)
        write_all(fd, raw, tail=True, failure_retention=failure_retention)
        os.fsync(fd)
    finally:
        os.close(fd)
    return read_file(path, 262144, expected=dict(path=str(path), realpath=str(path),
        bytes=len(raw), mode='0o600', sha256=hashlib.sha256(raw).hexdigest()),
        tail=True, failure_retention=failure_retention)


def main():
    global AUTHORISED, CREATED, ACTIVE, DEADLINE, CONTEXT
    need(sys.platform == 'linux' and sys.flags.isolated and sys.flags.no_site and
         sys.dont_write_bytecode and len(sys.argv) == 2 and Path(sys.argv[1]) == ALLOCATION,
         'exact isolated DATA invocation')
    os.umask(0o077)
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGALRM):
        signal.signal(number, latch)
    signal.setitimer(signal.ITIMER_REAL, max(0.001, (DEADLINE - 2000000000 - now()) / 1e9))
    offer, offer_row = data(HERE / 'offer.dat', 1048576)
    allocation, allocation_row = data(ALLOCATION, 16384)
    need(offer['runtimeAuthority'] is False and offer['allocationIssued'] is False and
         allocation.get('kind') == 'ROM81403_DATA_PREPARATION_ALLOCATION' and allocation.get('runtimeAuthority') is True and
         allocation.get('rootLogicalSlotAssigned') is True and
         allocation.get('offerSha256') == offer_row['sha256'] and allocation.get('copySha256') == read_file(Path(__file__), 65536)['sha256'] and
         allocation.get('budget') == offer['budget'] and allocation.get('sourceAllocation') == 'b4dbe0cc' and
         isinstance(allocation.get('packetCommit'), str) and len(allocation['packetCommit']) == 40 and
         all(char in '0123456789abcdef' for char in allocation['packetCommit']), 'separate published root allocation')
    need(allocation_row['mode'] == '0o600' and str(ALLOCATION.resolve()) == str(ALLOCATION), 'private actual allocation')
    prestart, prestart_row = data(PRESTART, 32768)
    need(prestart_row['sha256'] == allocation['prestartSha256'] and prestart_row['mode'] == '0o600' and
         prestart['kind'] == 'ROM81403_DATA_ORIGINAL_PRESTART' and prestart['completedBeforePythonStartup'] is True and
         prestart['offerSha256'] == offer_row['sha256'] and prestart['runtimeManifestSha256'] == offer['runtimeManifestSha256'] and
         prestart['copySha256'] == allocation['copySha256'] and prestart['packetCommit'] == allocation['packetCommit'] and
         all(prestart[name] is True for name in ('allMembersVerified', 'allRuntimeTreesLinksAbsencesVerified',
             'all240SourcesVerified', 'freshRootReceiptFailureVerified', 'originalEnvironmentVerified',
             'originalGuardEnvironmentAbsent')),
         'original before-start source/provider observation')
    need(type(prestart['externalEntryBoottimeNs']) is int and 0 < prestart['externalEntryBoottimeNs'] <= ENTRY and
         prestart['clockDomain'] == 'CLOCK_BOOTTIME', 'original external clock before bootstrap')
    DEADLINE = prestart['externalEntryBoottimeNs'] + 120000000000
    clock()
    signal.setitimer(signal.ITIMER_REAL, max(0.001, (DEADLINE - 2000000000 - now()) / 1e9))
    need(sys.executable == offer['python'] and process_environment() == offer['environment'] and
         os.getcwd() == offer['cwd'] and sys.orig_argv == offer['subjectArgv'] and
         sys.argv == offer['subjectArgv'][4:], 'exact Python, flags, cwd and cleared environment')
    need(offer['budget'] == dict(wholeSeconds=120, wholeMiB=600, actorBound=1,
         finalReceiptReserveMiB=8, receiptMaxBytes=262144, cooperativeStopBeforeWholeSeconds=2), 'exact one-process DATA budget')
    need(Path('/proc/sys/kernel/random/boot_id').read_text().strip() == offer['hostContext']['bootId'] == prestart['hostContext']['bootId'] and
         Path('/proc/sys/kernel/osrelease').read_text().strip() == offer['hostContext']['kernelRelease'] == prestart['hostContext']['kernelRelease'], 'same original host clock context')
    need(not any(os.path.lexists(path) for path in (ROOT, RECEIPT, FAILURE)), 'fresh first DATA outcome')
    CONTEXT = dict(allocation=allocation_row, originalPrestart=prestart_row,
        offer=offer_row, packetCommit=allocation['packetCommit'])
    AUTHORISED = True
    ACTIVE = 'source-preflight'
    check_members(offer)
    runtime, runtime_row = data(HERE / 'runtime.dat', 524288)
    need(runtime_row['sha256'] == offer['runtimeManifestSha256'], 'exact runtime manifest')
    runtime_sets(runtime)
    recipe, recipe_row = data(HERE / 'recipe.dat', 262144)
    need(recipe_row['sha256'] == offer['recipeSha256'] and recipe['kind'] == 'ROM81403_FINITE_LITERAL_COPY_DATA_PREPARATION_RECIPE' and
         recipe['runtimeAuthority'] is False and recipe['actualPreparation'] is False and
         recipe['root'] == str(ROOT) and recipe['actualReceipt'] == str(RECEIPT) and
         recipe['counts'] == dict(files=240, bytes=2380682, historyFiles=31, npmFiles=208, captureCopies=1, directories=35, symlinks=1), 'exact admitted finite recipe')
    rows = recipe['rows']
    names = [safe_relative(row['destination']['relative']) for row in rows]
    dirs = [safe_relative(name) for name in recipe['directories']]
    need(len(rows) == len(set(names)) == len({row['source']['path'] for row in rows}) == 240 and
         len(dirs) == len(set(dirs)) == 35 and
         sum(row['destination']['bytes'] for row in rows) == 2380682, 'finite unique input map')
    need(recipe['alias'] == dict(relative='history/node_modules/atom-z80', target='../../package', canonicalTarget=str(ROOT / 'package')) and
         recipe['modes'] == dict(root='0o700', directories='0o700', regular='0o600', receipt='0o600'), 'unchanged alias and private modes')
    wanted_dirs = set()
    for relative in names + [recipe['alias']['relative']]:
        wanted_dirs.update(str(parent) for parent in PurePosixPath(relative).parents if str(parent) != '.')
    need(wanted_dirs == set(dirs), 'all and only required parent directories')
    for row in rows:
        source, target = row['source'], row['destination']
        need(target['path'] == target['realpath'] == str(ROOT / target['relative']) and
             target['bytes'] == source['bytes'] and target['sha256'] == source['sha256'] and target['mode'] == '0o600', 'literal source/destination byte join')
        read_file(source['path'], source['bytes'], source)
    plan, plan_row = data(Path(offer['nativePlan']), 2097152)
    need(plan_row['sha256'] == offer['nativePlanSha256'] and plan['privateInputs'] == [row['destination'] for row in rows] and
         plan['privateDirectories'] == dirs and plan['alias'] == recipe['alias'] and plan['privateRoot'] == str(ROOT) and
         plan['preparation']['recipe']['sha256'] == recipe_row['sha256'] and
         plan['preparation']['completedAsData'] is False and plan['preparationIdentity']['sha256'] is None and
         plan['preparationIdentity']['bytes'] is None and plan['preparationIdentity']['path'] == str(RECEIPT), 'admitted native plan remains unresolved')
    parents(ROOT)
    need(ROOT.parent.resolve() == ROOT.parent and not any(os.path.lexists(path) for path in (ROOT, RECEIPT, FAILURE)), 'fresh canonical creation parent')
    ACTIVE = 'copy'
    clock()
    ROOT.mkdir(mode=0o700)
    CREATED = True
    os.chmod(ROOT, 0o700)
    for relative in sorted(dirs, key=lambda name: (len(PurePosixPath(name).parts), name)):
        clock()
        directory = ROOT / relative
        directory.mkdir(mode=0o700)
        os.chmod(directory, 0o700)
    for row in rows:
        ACTIVE = row['destination']['relative']
        COPIED.append(copy_one(row))
    ACTIVE = 'alias-and-complete-readback'
    clock()
    os.symlink('../../package', ROOT / recipe['alias']['relative'])
    census(recipe)
    for row in rows:
        read_file(row['source']['path'], row['source']['bytes'], row['source'])
    check_members(offer)
    runtime_sets(runtime)
    need(read_file(ALLOCATION, 16384)['sha256'] == allocation_row['sha256'] and
         read_file(PRESTART, 32768)['sha256'] == prestart_row['sha256'] and
         read_file(HERE / 'offer.dat', 1048576)['sha256'] == offer_row['sha256'], 'unchanged actual authority and offer')
    for relative in sorted(dirs, key=lambda name: (-len(PurePosixPath(name).parts), name)):
        sync_dir(ROOT / relative)
    sync_dir(ROOT)
    sync_dir(ROOT.parent)
    actual = census(recipe)
    clock()
    final_usage = resource.getrusage(resource.RUSAGE_SELF)
    need(final_usage.ru_maxrss >= ENTRY_USAGE.ru_maxrss > 0, 'actual DATA SELF maximum')
    conservative = final_usage.ru_maxrss * 1024 + 8388608
    need(conservative <= 629145600, 'one-process SELF plus8MiB price')
    before_tail = now()
    result = dict(kind='ROM81403_DATA_PREPARATION_PENDING_INDEPENDENT_REVIEW',
        copyComplete=True, preparationPerformed=True, rootAdmissionAccepted=False, preparedNativeAuthority=False,
        nativeExecuted=False, compilerImported=False, childCreationCallsInThisSource=0, retry=False,
        pid=os.getpid(), parentPid=os.getppid(), executable=sys.executable, argv=sys.argv, originalArgv=sys.orig_argv,
        environment=dict(os.environ), cwd=os.getcwd(), allocation=allocation_row, packetCommit=allocation['packetCommit'],
        originalPrestart=prestart_row, recipe=recipe_row, nativePlan=plan_row,
        runtimeManifest=runtime_row, runtimeMembers=len(runtime['members']),
        root=str(ROOT), files=actual, fileCount=240, fileBytes=2380682, directories=dirs,
        rootMode='0o700', directoryMode='0o700', alias=recipe['alias'], completeSourceRecheck=True,
        allFilesReadThroughEOF=True, bottomUpDirectoriesFsynced=True,
        processEntryBoottimeNs=ENTRY, externalEntryBoottimeNs=prestart['externalEntryBoottimeNs'],
        originalDeadlineBoottimeNs=DEADLINE, beforeTailBoottimeNs=before_tail,
        processIntervalBeforeTailNs=before_tail-ENTRY, externalIntervalBeforeTailNs=before_tail-prestart['externalEntryBoottimeNs'],
        entrySelfRawUsage=usage(ENTRY_USAGE), finalSelfRawUsage=usage(final_usage),
        normalDataPrice=dict(actorBound=1, finalSelfPeakBytes=final_usage.ru_maxrss*1024,
            finalReceiptReserveBytes=8388608, conservativeBytes=conservative, limitBytes=629145600,
            aggregateChildrenIgnored=True), signals=[])
    ACTIVE = 'actual-receipt-tail'
    receipt_row = put(RECEIPT, result)
    sync_dir(RECEIPT.parent, True)
    clock(True)
    print(json.dumps(dict(state='ROM81403_DATA_RECEIPT_FSYNCED_PENDING_REVIEW', receipt=receipt_row,
        processElapsedNs=now()-ENTRY, externalElapsedNs=now()-prestart['externalEntryBoottimeNs'],
        copyComplete=True, preparedNativeAuthority=False, terminal=0)), flush=True)
    clock(True)
    signal.setitimer(signal.ITIMER_REAL, 0)
    return 0


def process_environment():
    return dict(os.environ)


if __name__ == '__main__':
    try:
        terminal = main()
    except BaseException as error:
        traceback.print_exc()
        if AUTHORISED and not os.path.lexists(FAILURE):
            try:
                failed_usage = resource.getrusage(resource.RUSAGE_SELF)
                # Failure retention has no normal-price
                # or bounded-cleanup implication.
                failed = dict(kind='FIRST_ROM81403_DATA_PREPARATION_FAILURE', active=ACTIVE,
                    errorType=type(error).__name__, error=str(error), authority=CONTEXT,
                    processEntryBoottimeNs=ENTRY, originalDeadlineBoottimeNs=DEADLINE,
                    failureBoottimeNs=now(), copiedFiles=len(COPIED), copied=COPIED,
                    rootCreated=CREATED, receiptAlreadyExists=os.path.lexists(RECEIPT),
                    selfRawUsage=usage(failed_usage), signals=sorted(SIGNALS), retry=False,
                    normalPriceAccepted=False, rootAdmissionAccepted=False, preparedNativeAuthority=False)
                # Retain failure bytes after a late
                # ending without renewing its clock.
                failure_row = put(FAILURE, failed, failure_retention=True)
                sync_dir(FAILURE.parent, failure_retention=True)
                print(json.dumps(dict(state='ROM81403_DATA_FAILURE_RETAINED', failure=failure_row,
                    terminal=70, preparedNativeAuthority=False)), flush=True)
            except BaseException:
                traceback.print_exc()
        terminal = 70
    if terminal == 0 and (SIGNALS or now() >= DEADLINE):
        print('ROM81403 late DATA ending overrides the receipt', file=sys.stderr, flush=True)
        terminal = 70
    sys.exit(terminal)
