"""Finite TED provider copy library.

The future outer supplies the command.
Importing this module creates no tree.
"""
import time
ENTRY = time.clock_gettime_ns(time.CLOCK_BOOTTIME)
import resource
ENTRY_USAGE = resource.getrusage(resource.RUSAGE_SELF)
import base64
import hashlib
import io
import json
import os
from pathlib import Path, PurePosixPath
import signal
import stat
import sys
import tarfile
import zlib

HERE = Path(__file__).resolve().parent
ALLOCATION = Path('/workspace/scratch/tedxrp01.alc')
PRESTART = Path('/workspace/scratch/tedxrp01.hst')
RECEIPT = Path('/workspace/scratch/tedxrp01.rcp')
FAILURE = Path('/workspace/scratch/tedxrp01.fail')
LOG = Path('/workspace/scratch/tedxrp01.log')
ROOTS = (Path('/workspace/scratch/tedxr02-data01'),
         Path('/workspace/scratch/tedxr02-atom01'),
         Path('/workspace/scratch/tedxr02-base01'))
BUDGET = dict(wholeSeconds=120, outerSeconds=118, prelaunchSeconds=5,
              timeoutSeconds=112, killAfterSeconds=1, wholeMiB=600,
              sampledMiB=600, effectiveHeapMiB=64, maximumHeapMiB=450,
              actors=5, waitSeconds=0, formula='O+4*T+8MiB')
DEADLINE = ENTRY + 120000000000
SIGNALS = set()
USED = False
CLOSE_ERRORS = []


def need(value, code):
    if not value:
        raise ValueError(code)


def now():
    return time.clock_gettime_ns(time.CLOCK_BOOTTIME)


def clock(tail=False):
    need(not SIGNALS and now() < DEADLINE - (0 if tail else 2000000000),
         'XR02_PREPARATION_ORIGINAL_CLOCK')


def stable(value):
    return (value.st_dev, value.st_ino, value.st_size, value.st_mtime_ns,
            value.st_ctime_ns, value.st_nlink, value.st_mode)


def parents(path):
    need(path.is_absolute(), 'XR02_ABSOLUTE_PATH')
    for parent in path.parents:
        need(stat.S_ISDIR(parent.lstat().st_mode), 'XR02_PLAIN_PARENT')


def safe(name):
    value = PurePosixPath(name)
    need(name and str(value) == name and not value.is_absolute() and
         all(x not in ('.', '..') for x in value.parts) and '\\' not in name,
         'XR02_CONTAINED_RELATIVE')
    return name


def secondary(error, context):
    try:
        CLOSE_ERRORS.append(dict(context=context, error=repr(error)))
    except BaseException:
        pass
    try:
        print('XR02_SECONDARY_IO', context, repr(error), file=sys.stderr, flush=True)
    except BaseException:
        pass


def close_owned(fd, body_failed, context):
    try:
        os.close(fd)
    except BaseException as error:
        if not body_failed:
            raise
        secondary(error, context)


def read(path, maximum, expected=None, retain=False, tail=False):
    path = Path(path)
    parents(path)
    before = path.lstat()
    need(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and
         before.st_size <= maximum, 'XR02_BOUNDED_REGULAR')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    digest, count, blocks = hashlib.sha256(), 0, []
    body_failed = False
    try:
        need(stable(before) == stable(os.fstat(fd)), 'XR02_OPEN_IDENTITY')
        while True:
            clock(tail)
            block = os.read(fd, 131072)
            if not block:
                break
            count += len(block)
            need(count <= maximum, 'XR02_READ_CAP')
            digest.update(block)
            if retain:
                blocks.append(block)
        after = os.fstat(fd)
    except BaseException:
        body_failed = True
        raise
    finally:
        close_owned(fd, body_failed, 'input')
    need(count == before.st_size and
         stable(before) == stable(after) == stable(path.lstat()), 'XR02_STABLE_EOF')
    row = dict(path=str(path), realpath=str(path.resolve()), bytes=count,
               sha256=digest.hexdigest(), mode=oct(stat.S_IMODE(after.st_mode)))
    if expected:
        need(row['realpath'] == str(path) and
             all(row[k] == expected[k] for k in ('bytes', 'sha256', 'mode')),
             'XR02_EXACT_INPUT')
    return (row, b''.join(blocks)) if retain else row


def data(path, maximum=4000000):
    row, raw = read(path, maximum, retain=True)
    return json.loads(raw), row


def fullwrite(fd, raw, tail=False, failed=False):
    pending = memoryview(raw)
    while pending:
        if not failed:
            clock(tail)
        written = os.write(fd, pending)
        need(written > 0, 'XR02_POSITIVE_WRITE')
        pending = pending[written:]


def syncdir(path, tail=False, failed=False):
    if not failed:
        clock(tail)
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    body_failed = False
    try:
        os.fsync(fd)
    except BaseException:
        body_failed = True
        raise
    finally:
        close_owned(fd, body_failed, 'directory')


def record(path, value, cap, failed=False):
    raw = (json.dumps(value, separators=(',', ':'), allow_nan=False) + '\n').encode()
    need(len(raw) <= cap, 'XR02_RECORD_CAP')
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    body_failed = False
    try:
        os.fchmod(fd, 0o600)
        fullwrite(fd, raw, tail=True, failed=failed)
        os.fsync(fd)
        stored = os.fstat(fd)
    except BaseException:
        body_failed = True
        raise
    finally:
        close_owned(fd, body_failed, 'receipt')
    if failed:
        need(stable(stored) == stable(Path(path).lstat()), 'XR02_FAILURE_RECORD_IDENTITY')
        return dict(path=str(path), bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest(), mode='0o600')
    row = read(path, cap, dict(bytes=len(raw), sha256=hashlib.sha256(raw).hexdigest(),
                             mode='0o600'), tail=True)
    need(stable(stored) == stable(Path(path).lstat()), 'XR02_RECEIPT_IDENTITY')
    return row


def validate_archive(file, spec):
    expected = {row['path']: row for row in spec['rows']}
    need(len(expected) == 924, 'XR02_ARCHIVE_UNIQUE924')
    directories = set()
    all_names = set()
    for name in expected:
        safe(name)
        all_names.add(name)
        directories.update(str(p) for p in PurePosixPath(name).parents if str(p) != '.')
    all_names.update(directories)
    need(not (set(expected) & directories) and len(directories) == 115 and
         directories == set(spec['directories']) and
         len({name.casefold() for name in all_names}) == len(all_names),
         'XR02_ARCHIVE_DIRECTORIES_CASEFOLD')
    file.seek(0)
    decoder = zlib.decompressobj(16 + zlib.MAX_WBITS)
    pending, total, tail, input_ended = b'', 0, b'', False
    while True:
        clock()
        if not pending and not input_ended:
            pending = file.read(131072)
            input_ended = not pending
        block = decoder.decompress(pending, 131072)
        pending = decoder.unconsumed_tail
        total += len(block)
        need(total <= 53708800, 'XR02_TAR_FRAMED_CAP')
        tail = (tail + block)[-10752:]
        if decoder.eof:
            need(not decoder.unused_data and not pending and file.read(1) == b'',
                 'XR02_GZIP_EXACT_SINGLE_EOF')
            break
        need(not (input_ended and not pending and not block), 'XR02_GZIP_TRUNCATED')
    need(total == 53708800 and tail == bytes(10752), 'XR02_TAR_ZERO_TAIL')
    file.seek(0)
    seen, payload = set(), 0
    with tarfile.open(fileobj=file, mode='r|gz') as archive:
        for member in archive:
            clock()
            name = safe(member.name)
            need(member.isfile() and name in expected and name not in seen and
                 member.mode == 0o644, 'XR02_ARCHIVE_REGULAR_ALLOWLIST')
            row = expected[name]
            need(member.size == row['bytes'], 'XR02_ARCHIVE_LENGTH')
            digest, count = hashlib.sha256(), 0
            stream = archive.extractfile(member)
            need(stream is not None, 'XR02_ARCHIVE_PAYLOAD')
            with stream:
                while True:
                    clock()
                    block = stream.read(131072)
                    if not block:
                        break
                    digest.update(block)
                    count += len(block)
                    need(count <= row['bytes'], 'XR02_ARCHIVE_MEMBER_CAP')
            need(count == row['bytes'] and digest.hexdigest() == row['sha256'],
                 'XR02_ARCHIVE_MEMBER_DIGEST')
            seen.add(name)
            payload += count
    need(seen == set(expected) and payload == 52981257, 'XR02_ARCHIVE_FULL924')
    return expected


def write_owned(path, stream, expected):
    parents(path)
    digest, count = hashlib.sha256(), 0
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    body_failed = False
    try:
        os.fchmod(fd, 0o600)
        while True:
            clock()
            block = stream.read(131072)
            if not block:
                break
            count += len(block)
            need(count <= expected['bytes'], 'XR02_COPY_CAP')
            digest.update(block)
            fullwrite(fd, block)
        need(count == expected['bytes'] and digest.hexdigest() == expected['sha256'],
             'XR02_COPY_LENGTH_DIGEST')
        os.fsync(fd)
        stored = os.fstat(fd)
        need(stat.S_ISREG(stored.st_mode) and stored.st_nlink == 1 and
             stored.st_size == count and stat.S_IMODE(stored.st_mode) == 0o600,
             'XR02_COPY_DESCRIPTOR')
    except BaseException:
        body_failed = True
        raise
    finally:
        close_owned(fd, body_failed, 'destination')
    row = read(path, expected['bytes'], dict(bytes=expected['bytes'],
               sha256=expected['sha256'], mode='0o600'))
    need(stable(stored) == stable(path.lstat()), 'XR02_CREATED_DESTINATION')
    return row


def copy_regular(source, target, expected, source_mode):
    before = Path(source).lstat()
    want = dict(expected, mode=source_mode)
    read(source, expected['bytes'], want)
    fd = os.open(source, os.O_RDONLY | os.O_NOFOLLOW)
    body_failed = False
    try:
        need(stable(before) == stable(os.fstat(fd)), 'XR02_COPY_SOURCE_IDENTITY')
        with os.fdopen(fd, 'rb', closefd=False) as stream:
            result = write_owned(target, stream, expected)
        need(stable(before) == stable(os.fstat(fd)) == stable(Path(source).lstat()),
             'XR02_COPY_SOURCE_STABLE')
    except BaseException:
        body_failed = True
        raise
    finally:
        close_owned(fd, body_failed, 'source')
    return result


def census(root, rows, directories):
    need(root.resolve() == root and stat.S_ISDIR(root.lstat().st_mode) and
         stat.S_IMODE(root.stat().st_mode) == 0o700, 'XR02_CENSUS_ROOT')
    files, dirs = set(), set()
    expected = {row['relative']: row for row in rows}
    for current, names, leaves in os.walk(root, followlinks=False):
        for name in names + leaves:
            clock()
            path = Path(current) / name
            relative = path.relative_to(root).as_posix()
            value = path.lstat()
            if stat.S_ISDIR(value.st_mode):
                need(stat.S_IMODE(value.st_mode) == 0o700, 'XR02_CENSUS_DIRECTORY_MODE')
                dirs.add(relative)
            else:
                need(stat.S_ISREG(value.st_mode) and value.st_nlink == 1,
                     'XR02_CENSUS_REGULAR')
                files.add(relative)
            need(len(files) <= len(rows) and len(dirs) <= len(directories), 'XR02_CENSUS_CAP')
    need(files == set(expected) and dirs == set(directories), 'XR02_CENSUS_EXACT')
    for name, row in expected.items():
        read(root / name, row['bytes'], dict(row, mode='0o600'))


# The actual grant and pre-start record
# are created only by the root owner.
def prepare():
    global USED, DEADLINE
    need(not USED, 'XR02_ONE_PREPARATION')
    USED = True
    need(sys.platform == 'linux' and sys.flags.isolated and sys.flags.no_site and
         sys.dont_write_bytecode, 'XR02_ISOLATED_PYTHON')
    os.umask(0o077)
    for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGALRM):
        signal.signal(number, lambda n, _f: SIGNALS.add(n))
    signal.setitimer(signal.ITIMER_REAL, max(0.001, (DEADLINE - 2000000000 - now()) / 1e9))
    allocation, allocation_row = data(ALLOCATION, 2097152)
    prestart, prestart_row = data(PRESTART, 32768)
    need(allocation['kind'] == 'TED_XR02_DATA_PREPARATION_ACTUAL' and
         allocation['sourceAllocation'] == '34958905' and
         allocation['runtimeAuthority'] is True and allocation['rootLogicalSlotAssigned'] is True and
         allocation['budget'] == BUDGET and allocation['prestartSha256'] == prestart_row['sha256'] and
         allocation['copySha256'] == read(Path(__file__), 65536)['sha256'], 'XR02_SEPARATE_ACTUAL_GRANT')
    need(allocation_row['mode'] == prestart_row['mode'] == '0o600' and
         prestart['kind'] == 'TED_XR02_DATA_ORIGINAL_PRESTART' and
         prestart['completedBeforePythonStartup'] is True and
         prestart['clockDomain'] == 'CLOCK_BOOTTIME' and
         type(prestart['externalEntryBoottimeNs']) is int and
         0 < prestart['externalEntryBoottimeNs'] <= ENTRY and
         prestart['packetCommit'] == allocation['packetCommit'] and
         len(allocation['packetCommit']) == 40 and
         all(c in '0123456789abcdef' for c in allocation['packetCommit']) and
         prestart['allSourcesRuntimeArchiveFreshnessVerified'] is True and
         prestart['originalGuardEnvironmentAbsent'] is True and
         prestart['originalEnvironmentVerified'] is True,
         'XR02_ORIGINAL_PRESTART')
    DEADLINE = prestart['externalEntryBoottimeNs'] + 120000000000
    clock()
    signal.setitimer(signal.ITIMER_REAL, max(0.001, (DEADLINE - 2000000000 - now()) / 1e9))
    need(Path('/proc/sys/kernel/random/boot_id').read_text().strip() == prestart['bootId'] and
         Path('/proc/sys/kernel/osrelease').read_text().strip() == prestart['kernelRelease'],
         'XR02_SAME_BOOT_CLOCK')
    need(sys.executable == '/opt/tool/runtime/dependencies/python/bin/python3.12' and
         sys.orig_argv == allocation['subjectArgv'] and sys.argv == allocation['subjectArgv'][4:] and
         os.getcwd() == '/workspace/thorium' and
         dict(os.environ) == dict(PATH='/usr/bin:/bin', LANG='C.UTF-8', LC_ALL='C.UTF-8',
             TMPDIR='/tmp', ORIGO_GUARD=str(os.getppid()), NODE_OPTIONS='--max-old-space-size=64'),
         'XR02_EXACT_GUARDED_PYTHON_CONTEXT')
    recipe, recipe_row = data(HERE / 'recipe.dat')
    spec, spec_row = data(HERE / 'files.dat')
    sources, source_row = data(HERE / 'source.dat')
    need(recipe['runtimeAuthority'] is False and recipe['prepared'] is False and
         recipe['root'] == str(ROOTS[0]) and recipe['receipt'] == str(RECEIPT) and
         len(spec['rows']) == 924 and len(sources['sourceFiles']) == 27, 'XR02_FIXED_RECIPE')
    compiler, baseline = recipe['phases'][1:]
    need(compiler['root'] == str(ROOTS[1]) and compiler['files'] == 692 and
         baseline['root'] == str(ROOTS[2]) and baseline['files'] == 27 and
         compiler['phase'] == 'compiler692' and baseline['phase'] == 'baseline27',
         'XR02_FIXED_PHASE_ROOTS')
    for phase, count, size, directory_count in ((compiler, 692, 51355696, 89),
                                                (baseline, 27, 208382, 0)):
        rows, directories = phase['rows'], phase['directories']
        names = [safe(row['relative']) for row in rows]
        wanted = {str(parent) for name in names for parent in PurePosixPath(name).parents
                  if str(parent) != '.'}
        need(len(rows) == len(set(names)) == count and
             isinstance(directories, list) and len(directories) == directory_count and
             set(directories) == wanted and not (set(names) & wanted) and
             len({name.casefold() for name in set(names) | wanted}) == len(set(names) | wanted) and
             sum(row['bytes'] for row in rows) == size and
             all(type(row['bytes']) is int and 0 <= row['bytes'] <= 9020119 and
                 row['mode'] == '0o600' for row in rows), 'XR02_COMPLETE_PRIVATE_PHASE_MAP')
    members = allocation['members']
    need(0 < len(members) <= 4096 and len({row['path'] for row in members}) == len(members),
         'XR02_EXACT_SOURCE_MEMBER_SET')
    def preflight():
        for row in members:
            read(row['path'], row['bytes'], row)
        need(read(ALLOCATION, 2097152)['sha256'] == allocation_row['sha256'] and
             read(PRESTART, 32768)['sha256'] == prestart_row['sha256'], 'XR02_AUTHORITY_UNCHANGED')
    preflight()
    output_paths = ROOTS + (RECEIPT, FAILURE, LOG)
    need(not any(os.path.lexists(path) for path in output_paths), 'XR02_FRESH_FIRST_PREPARATION')
    for path in output_paths:
        parents(path)
        need(path.parent.resolve() == path.parent, 'XR02_CANONICAL_CREATION_PARENT')
    archive_path = Path(spec['archive']['path'])
    read(archive_path, 7792488, spec['archive'])
    archive_before = archive_path.lstat()
    archive_fd = os.open(archive_path, os.O_RDONLY | os.O_NOFOLLOW)
    log_fd = None
    created, counts, log_bytes, active = [], {}, 0, 'archive-preflight'
    original_error = None
    try:
        need(stable(archive_before) == stable(os.fstat(archive_fd)), 'XR02_ARCHIVE_DESCRIPTOR')
        with os.fdopen(archive_fd, 'rb', closefd=False) as archive_file:
            expected = validate_archive(archive_file, spec)
            preflight()
            need(not any(os.path.lexists(path) for path in output_paths), 'XR02_CREATION_STILL_FRESH')
            log_fd = os.open(LOG, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
            os.fchmod(log_fd, 0o600)
            def logged(phase, relative, row):
                nonlocal log_bytes
                raw = (json.dumps(dict(phase=phase, relative=relative, **row),
                                  separators=(',', ':')) + '\n').encode()
                need(log_bytes + len(raw) <= 2097152, 'XR02_COMPLETE_COPY_LOG_CAP')
                log_bytes += len(raw)
                fullwrite(log_fd, raw)
                os.fsync(log_fd)
                counts[phase] = counts.get(phase, 0) + 1
            phases = [dict(phase='base924', root=str(ROOTS[0]), directories=spec['directories'],
                           rows=[dict(relative=r['path'], bytes=r['bytes'], sha256=r['sha256'])
                                 for r in spec['rows']]), compiler, baseline]
            for phase in phases:
                root = Path(phase['root'])
                root.mkdir(mode=0o700)
                created.append(str(root))
                os.chmod(root, 0o700)
                for name in sorted(phase['directories'], key=lambda n: (len(PurePosixPath(n).parts), n)):
                    clock()
                    directory = root / safe(name)
                    directory.mkdir(mode=0o700)
                    os.chmod(directory, 0o700)
                if phase['phase'] == 'base924':
                    archive_file.seek(0)
                    with tarfile.open(fileobj=archive_file, mode='r|gz') as archive:
                        for member in archive:
                            active = member.name
                            need(member.isfile() and member.name in expected, 'XR02_SECOND_ARCHIVE_ALLOWLIST')
                            row = expected[member.name]
                            stream = archive.extractfile(member)
                            need(stream is not None, 'XR02_SECOND_ARCHIVE_PAYLOAD')
                            with stream:
                                copied = write_owned(root / member.name, stream, row)
                            logged(phase['phase'], member.name, copied)
                elif phase['phase'] == 'compiler692':
                    for row in phase['rows']:
                        name = safe(row['relative'])
                        active = name
                        if name == 'atom/src/host/harness/native-atom-runner.mjs':
                            source, mode = HERE / 'runner.dat', '0o644'
                        elif name == 'atom/src/host/harness/native-atom-runner.original.mjs':
                            source, mode = ROOTS[0] / 'compiler/atom/src/host/harness/native-atom-runner.mjs', '0o600'
                        elif name == 'atom/src/host/harness/compact-native-observer.mjs':
                            source, mode = HERE / 'observe.mjs', '0o644'
                        else:
                            source, mode = ROOTS[0] / 'compiler' / name, '0o600'
                        copied = copy_regular(source, root / name, row, mode)
                        logged(phase['phase'], name, copied)
                else:
                    by_name = {row['relative']: row for row in sources['sourceFiles']}
                    need(len(by_name) == 27, 'XR02_BASELINE27_SOURCE_MAP')
                    for row in phase['rows']:
                        name = safe(row['relative'])
                        active = name
                        source = by_name[name]
                        raw = base64.b64decode(source['sourceBytes'], validate=True)
                        with io.BytesIO(raw) as stream:
                            copied = write_owned(root / name, stream, row)
                        logged(phase['phase'], name, copied)
                need(counts[phase['phase']] == len(phase['rows']), 'XR02_COMPLETE_PHASE_COUNT')
                census(root, phase['rows'], phase['directories'])
                for name in sorted(phase['directories'], key=lambda n: (-len(PurePosixPath(n).parts), n)):
                    syncdir(root / name)
                syncdir(root)
                syncdir(root.parent)
                census(root, phase['rows'], phase['directories'])
            need(stable(archive_before) == stable(os.fstat(archive_fd)) == stable(archive_path.lstat()),
                 'XR02_ARCHIVE_UNCHANGED')
        closing_fd = archive_fd
        archive_fd = None
        os.close(closing_fd)
        read(archive_path, 7792488, spec['archive'])
        preflight()
        for phase in phases:
            census(Path(phase['root']), phase['rows'], phase['directories'])
        os.fsync(log_fd)
        closing_log = log_fd
        log_fd = None
        os.close(closing_log)
        log_row = read(LOG, 2097152)
        need(log_row['bytes'] == log_bytes and log_row['mode'] == '0o600', 'XR02_COPY_LOG_EOF')
        syncdir(LOG.parent)
        clock()
        final_usage = resource.getrusage(resource.RUSAGE_SELF)
        need(final_usage.ru_maxrss >= ENTRY_USAGE.ru_maxrss > 0, 'XR02_LEAF_SELF_RECORD')
        receipt = dict(kind='TED_XR02_DATA_PREPARATION_PENDING_REVIEW', preparationPerformed=True,
                       nativeAuthority=False, runtimeAuthority=False, rootAdmissionAccepted=False,
                       allocation=allocation_row, originalPrestart=prestart_row,
                       recipe=recipe_row, archiveManifest=spec_row, source=source_row,
                       completeCopyLog=log_row, roots=created, counts=counts,
                       files=1643, regularPayloadBytes=104545335, archiveBytes=52981257,
                       directoryModes='0o700', fileModes='0o600',
                       originalArchiveMode='0o644', pid=os.getpid(), parentPid=os.getppid(),
                       entrySelfRawKiB=ENTRY_USAGE.ru_maxrss, finalSelfRawKiB=final_usage.ru_maxrss,
                       leafSelfIsNotWholeFiveRolePrice=True, budget=BUDGET,
                       externalEntryBoottimeNs=prestart['externalEntryBoottimeNs'],
                       processEntryBoottimeNs=ENTRY, beforeReceiptBoottimeNs=now(),
                       originalDeadlineBoottimeNs=DEADLINE, compilerOrGuestExecuted=False)
        actual = record(RECEIPT, receipt, 65536)
        syncdir(RECEIPT.parent, tail=True)
        clock(tail=True)
        signal.setitimer(signal.ITIMER_REAL, 0)
        return dict(state='DATA_PREPARATION_PENDING_REVIEW', receipt=actual,
                    nativeAuthority=False, externalElapsedNs=now()-prestart['externalEntryBoottimeNs'])
    except BaseException as error:
        original_error = error
        if log_fd is not None:
            try:
                os.fsync(log_fd)
            except BaseException as closing:
                secondary(closing, 'copy-log-fsync')
            try:
                closing_log = log_fd
                log_fd = None
                os.close(closing_log)
            except BaseException as closing:
                secondary(closing, 'copy-log-close')
        if not os.path.lexists(FAILURE):
            try:
                record(FAILURE, dict(kind='FIRST_TED_XR02_PREPARATION_FAILURE', error=repr(error),
                       active=active, counts=counts, rootsCreated=created,
                       completeLogPath=str(LOG), logBytesReserved=log_bytes,
                       originalDeadlineBoottimeNs=DEADLINE, failureBoottimeNs=now(),
                       normalPriceAccepted=False, secondaryCloseErrors=CLOSE_ERRORS, retry=False), 16384, failed=True)
                syncdir(FAILURE.parent, failed=True)
            except BaseException as retention:
                secondary(retention, 'failure-retention')
        raise
    finally:
        if archive_fd is not None:
            try:
                os.close(archive_fd)
            except BaseException as closing:
                if original_error is None:
                    raise
                secondary(closing, 'archive-close')
