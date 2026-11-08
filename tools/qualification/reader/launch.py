"""Direct reader model and controls.
The outer owns every actual child.
"""
import time
BEGAN = time.monotonic_ns()
import ctypes
import hashlib
import json
import os
from pathlib import Path
import resource
import signal
import stat
import subprocess
import sys

HERE = Path(__file__).resolve().parent
LATCHED = set()
DIRECT = None
DIRECT_SIGNAL_ALLOWED = False
DIRECT_REAP_STARTED = False
WAITS = []
HELD = []
FINAL_ECHILD = False
LAUNCH_STARTED = False
OVERRUN_CONTROL = False
COMMANDS = {
    'rdhash02': 'hash', 'rddeny02': 'permit', 'rdfail02': 'nonzero',
    'rdtime02': 'overrun', 'rdctrl02': 'control', 'rdall002': 'matrix',
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def hold(reason):
    if reason not in HELD and len(HELD) < 32:
        HELD.append(reason)
        print('Reader HELD: ' + reason + '; retaining actual child ownership', file=sys.stderr, flush=True)


def digest(path):
    value = hashlib.sha256()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(131072), b''):
            value.update(block)
    return value.hexdigest()


def members(offer):
    for row in offer['members']:
        path = Path(row['path']); value = path.lstat()
        require(stat.S_ISREG(value.st_mode) and value.st_size == row['bytes'] and
                oct(stat.S_IMODE(value.st_mode)) == row['mode'] and digest(path) == row['sha256'], 'member mismatch: ' + str(path))



def verify_runtime():
    """Concrete retained host inventory, excluding site-packages under -S."""
    runtime = json.loads((HERE / 'runtime.dat').read_text())
    for link in runtime['symlinks']:
        path = Path(link['path'])
        require(path.is_symlink() and os.readlink(path) == link['target'] and str(path.resolve()) == link['realpath'], 'runtime link changed')
    for name in runtime['absentPaths']:
        path = Path(name)
        require(not path.exists() and not path.is_symlink(), 'optional runtime path appeared')
    for row in runtime['members']:
        path = Path(row['path']); value = path.lstat()
        require(stat.S_ISREG(value.st_mode) and str(path.resolve()) == row['realpath'] and value.st_size == row['bytes'] and
                oct(stat.S_IMODE(value.st_mode)) == row['mode'] and digest(path) == row['sha256'], 'runtime input changed: ' + str(path))
    for tree in runtime['closedTrees']:
        root = Path(tree['path'])
        require(stat.S_ISDIR(root.lstat().st_mode) and root.resolve() == root, 'plain canonical runtime root')
        files, dirs = set(), set()
        for current, directories, names in os.walk(root, followlinks=False):
            if Path(current) == root:
                directories[:] = [name for name in directories if name not in tree.get('excludedTopDirectories', [])]
            for name in directories + names:
                path = Path(current) / name; mode = path.lstat().st_mode
                if stat.S_ISREG(mode): files.add(path.relative_to(root).as_posix())
                elif stat.S_ISDIR(mode): dirs.add(path.relative_to(root).as_posix())
                else: raise RuntimeError('runtime tree non-regular entry')
        require(files == set(tree['files']) and dirs == set(tree['directories']), 'complete scoped runtime tree changed')
    return dict(manifestSha256=digest(HERE / 'runtime.dat'), members=len(runtime['members']),
                scopedStdlibFiles=976, sitePackagesExcluded=True, links=len(runtime['symlinks']), absences=len(runtime['absentPaths']))

def save(path, value):
    with path.open('x') as target:
        json.dump(value, target, indent=2, allow_nan=False)
        target.write('\n'); target.flush(); os.fsync(target.fileno())


def latch(number, _frame):
    LATCHED.add(number)


def subreaper():
    require(sys.platform == 'linux' and ctypes.sizeof(ctypes.c_void_p) == 8 and
            ctypes.sizeof(ctypes.c_ulong) == 8 and ctypes.sizeof(ctypes.c_int) == 4, 'Linux LP64 ABI required')
    api = ctypes.CDLL('/usr/lib/x86_64-linux-gnu/libc.so.6', use_errno=True)
    api.prctl.argtypes = [ctypes.c_int, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong, ctypes.c_ulong]
    api.prctl.restype = ctypes.c_int
    operations = []
    ctypes.set_errno(0); result = api.prctl(36, 1, 0, 0, 0)
    operations.append(dict(operation=36, argument=1, result=result, errno=ctypes.get_errno()))
    require(result == 0, 'subreaper SET refused before launch')
    value = ctypes.c_int(-1)
    ctypes.set_errno(0); result = api.prctl(37, ctypes.addressof(value), 0, 0, 0)
    operations.append(dict(operation=37, result=result, errno=ctypes.get_errno(), observedValue=value.value))
    require(result == 0 and value.value == 1, 'subreaper GET refused before launch')
    try:
        ready = os.waitid(os.P_ALL, 0, os.WEXITED | os.WNOHANG | os.WNOWAIT)
    except ChildProcessError:
        return operations
    # None also means a pre-existing live child, not an empty child set.
    raise RuntimeError('pre-existing child accounting before launch: ' + str(ready))


def identity(pid):
    # Only a PID returned by this process's actual WNOWAIT may be inspected.
    try:
        with Path('/proc/' + str(pid) + '/stat').open('rb') as source:
            raw = source.read(8193)
        text = raw.decode('ascii'); end = text.rfind(')'); fields = text[end+2:].split()
        with Path('/proc/' + str(pid) + '/cmdline').open('rb') as source:
            command = source.read(8193)
        require(end >= 0 and len(raw) + len(command) <= 8192, 'bounded owned identity')
        return dict(available=True, pid=pid, state=fields[0], ppid=int(fields[1]),
                    pgid=int(fields[2]), session=int(fields[3]), birthTick=int(fields[19]),
                    cmdlineHex=command.hex(), zombieArgvUnavailable=not bool(command))
    except (OSError, ValueError, IndexError, UnicodeError):
        return dict(available=False, pid=pid)


def own_all_children():
    """Sole WNOWAIT/pending specific consuming path, including adopted orphans.

    No Popen.poll/wait competitor, group kill or PID/name census. Handlers only
    latch. Numeric signal authority is irrevocably revoked BEFORE consumption;
    ECHILD/lost ownership cannot recreate it. Unknown live children stay owned.
    """
    global DIRECT_SIGNAL_ALLOWED, DIRECT_REAP_STARTED, FINAL_ECHILD
    forwarded = False
    pending = None
    while True:
        if time.monotonic_ns() - BEGAN >= 118000000000:
            hold('LAUNCHER_DEADLINE_HELD_REAP_ONLY')
        if LATCHED:
            hold('OUTER_INTERRUPTION_OR_ALARM')
        # Overrun may reap its inert Node.
        # Keep that wait for the PID join.
        expected_adoption = OVERRUN_CONTROL and HELD == ['UNEXPECTED_ADOPTED_CHILD_WAITED']
        if ((HELD and not expected_adoption) or LATCHED) and DIRECT is not None and DIRECT_SIGNAL_ALLOWED and not DIRECT_REAP_STARTED and not forwarded:
            try:
                os.kill(DIRECT.pid, signal.SIGTERM)
            except ProcessLookupError:
                hold('ANCHORED_DIRECT_SIGNAL_NOT_DELIVERED')
            forwarded = True
        if pending is None:
            try:
                ready = os.waitid(os.P_ALL, 0, os.WEXITED | os.WNOHANG | os.WNOWAIT)
            except InterruptedError:
                continue
            except ChildProcessError:
                DIRECT_SIGNAL_ALLOWED = False; DIRECT_REAP_STARTED = True
                FINAL_ECHILD = True
                if DIRECT is not None and DIRECT.returncode is None:
                    # Internal suppression only; no fabricated observed status.
                    DIRECT.returncode = 255
                    hold('DIRECT_STATUS_LOST_ECHILD')
                return
            except OSError:
                hold('WAITID_UNKNOWN_OWNERSHIP_RETAINED')
                time.sleep(.01); continue
            if ready is None:
                FINAL_ECHILD = False
                if HELD:
                    # Retain actual subreaper ownership, without deadline/price/
                    # extinction credit, until a real child exit/ECHILD.
                    pass
                time.sleep(.01); continue
            info = identity(ready.si_pid)
            pending = dict(pid=ready.si_pid, identity=info)
            if DIRECT is not None and ready.si_pid == DIRECT.pid:
                DIRECT_SIGNAL_ALLOWED = False; DIRECT_REAP_STARTED = True
        try:
            pid, raw, usage = os.wait4(pending['pid'], 0)
        except InterruptedError:
            continue  # same pending identity; no clock reset or signal revival
        except ChildProcessError:
            if DIRECT is not None and pending['pid'] == DIRECT.pid:
                DIRECT_SIGNAL_ALLOWED = False; DIRECT_REAP_STARTED = True
                DIRECT.returncode = 255
            hold('PENDING_OWNED_STATUS_LOST_ECHILD')
            pending = None; continue
        except OSError:
            hold('PENDING_WAIT_UNKNOWN_REAP_ONLY')
            time.sleep(.01); continue
        if DIRECT is not None and pid == DIRECT.pid:
            # Authority was already revoked before the kernel consumed status.
            DIRECT.returncode = os.waitstatus_to_exitcode(raw)
        require(pid == pending['pid'], 'actual consuming child identity changed')
        row = dict(pid=pid, rawStatus=raw, terminal=os.waitstatus_to_exitcode(raw),
                   identity=pending['identity'], rusage={name: getattr(usage, name) for name in dir(usage) if name.startswith('ru_')})
        if len(WAITS) < 32:
            WAITS.append(row)
        else:
            hold('WAIT_RETENTION_OVERFLOW')
        if not pending['identity']['available'] or pending['identity'].get('ppid') != os.getpid():
            hold('OWNED_IDENTITY_UNCONFIRMED')
        if DIRECT is None or pid != DIRECT.pid:
            hold('UNEXPECTED_ADOPTED_CHILD_WAITED')
        pending = None


def bounded_json(path, limit):
    value = path.lstat()
    require(stat.S_ISREG(value.st_mode) and value.st_nlink == 1 and value.st_size <= limit, 'bounded regular JSON')
    return json.loads(path.read_bytes())


def capture_eof(paths):
    rows = []
    for path in paths:
        value = path.lstat()
        require(stat.S_ISREG(value.st_mode) and value.st_nlink == 1 and
                stat.S_IMODE(value.st_mode) == 0o644, 'actual regular capture')
        count = 0; sha = hashlib.sha256()
        with path.open('rb') as source:
            while True:
                block = source.read(131072)
                if block == b'': break
                count += len(block); sha.update(block)
        require(count == value.st_size == path.stat().st_size, 'capture read through actual EOF')
        rows.append(dict(path=str(path), bytes=count, sha256=sha.hexdigest(), regularFileReadEOF=True))
    return rows


def durable_regular(path, maximum, mode):
    value = path.lstat()
    require(stat.S_ISREG(value.st_mode) and value.st_nlink == 1 and
            stat.S_IMODE(value.st_mode) == mode and value.st_size <= maximum and
            path.resolve() == path, 'bounded plain durable output')
    def identity(info):
        return (info.st_dev, info.st_ino, info.st_mode, info.st_nlink, info.st_size,
                info.st_mtime_ns, info.st_ctime_ns)
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        before = os.fstat(fd)
        require(identity(before) == identity(value), 'opened output identity')
        os.fsync(fd)
        count = 0; hashed = hashlib.sha256()
        while True:
            block = os.read(fd, min(131072, maximum + 1 - count))
            if block == b'': break
            count += len(block); require(count <= maximum, 'durable output cap')
            hashed.update(block)
        require(count == before.st_size and identity(os.fstat(fd)) == identity(before) ==
                identity(path.lstat()), 'durable output stable through actual EOF')
    finally:
        os.close(fd)
    return dict(bytes=count, sha256=hashed.hexdigest(), regularFileReadEOF=True, fsyncCompleted=True)


def durable_directories(root, relatives):
    ordered = sorted(relatives, key=lambda name: (len(Path(name).parts), name), reverse=True) + ['']
    for relative in ordered:
        path = root / relative; before = path.lstat()
        require(stat.S_ISDIR(before.st_mode) and stat.S_IMODE(before.st_mode) == 0o700 and
                path.resolve() == path, 'bounded plain output directory')
        fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            opened = os.fstat(fd)
            expected = (before.st_dev, before.st_ino, before.st_mode)
            require((opened.st_dev, opened.st_ino, opened.st_mode) == expected, 'opened directory identity')
            os.fsync(fd)
            after = path.lstat(); retained = os.fstat(fd)
            require((after.st_dev, after.st_ino, after.st_mode) == expected ==
                    (retained.st_dev, retained.st_ino, retained.st_mode), 'directory identity after fsync')
        finally:
            os.close(fd)
    return len(ordered)


def output_tree(offer):
    root = Path(offer['work']); bundle = bounded_json(HERE / 'bundle.dat', 65536)
    require(stat.S_ISDIR(root.lstat().st_mode) and root.resolve() == root and
            stat.S_IMODE(root.stat().st_mode) == 0o700, 'private actual output root')
    payload = {r['alias']: r for r in bundle['payload']}
    limits = {name: row['bytes'] for name, row in payload.items()}
    limits.update({'entry.dat':16384, 'input.dat':4194304, 'reads.dat':4194304,
                   'result.dat':16384, 'fail.dat':16384, 'manifest.dat':1048576,
                   'case1.dat':4194304, 'case2.dat':4194304, 'case3.dat':4194304})
    directories = set()
    for name in limits:
        directories.update(str(p) for p in Path(name).parents if str(p) != '.')
    rows = []; seen_dirs = set()
    for current, dirs, names in os.walk(root, followlinks=False):
        require(len(dirs) + len(names) <= len(limits) + len(directories), 'bounded actual directory')
        for name in dirs + names:
            path = Path(current) / name; relative = str(path.relative_to(root)); value = path.lstat()
            if stat.S_ISDIR(value.st_mode):
                require(relative in directories and stat.S_IMODE(value.st_mode) == 0o700, 'declared private directory')
                seen_dirs.add(relative)
            else:
                require(stat.S_ISREG(value.st_mode) and value.st_nlink == 1 and relative in limits and
                        stat.S_IMODE(value.st_mode) == 0o600 and value.st_size <= limits[relative], 'declared bounded output file')
                audited = durable_regular(path, limits[relative], 0o600)
                rows.append(dict(path=relative, bytes=audited['bytes'], mode='0o600', sha256=audited['sha256']))
            require(len(rows) + len(seen_dirs) <= len(limits) + len(directories), 'bounded whole tree')
    durable = dict(files=len(rows), directories=durable_directories(root, seen_dirs),
                   fileFsyncAndEOFCompleted=True, directoryFsyncCompleted=True,
                   scope='post-wait finite evidence closure before outer SELF')
    files = {r['path']: r for r in rows}
    entry = bounded_json(root / 'entry.dat', 16384)
    require(type(entry['nodePid']) is int and type(entry['nodeParent']) is int and
            entry['nodePid'] > 0 and entry['nodeParent'] > 0 and entry['nodePid'] != entry['nodeParent'] and
            entry['guard'] == str(entry['nodeParent']) and entry['job'] == offer['job'] and
            entry['argv'] == [offer['node'], str(HERE / 'driver.mjs'), offer['job']] and
            entry['execArgv'] == offer['nodeFlags'] and entry['cwd'] == offer['cwd'] and
            entry['nodeExecPath'] == offer['node'] and entry['nodeOptions'] == '--max-old-space-size=64' and
            entry['modelImportAttempted'] is False and entry['modelImportCompleted'] is False and
            type(entry['modelApiCalls']) is int and entry['modelApiCalls'] == 0, 'actual direct Node/guard/configuration')
    require(entry['childPermission'] is True if offer['job'] == 'permit' else entry['childPermission'] is False,
            'actual effective child permission discriminator')
    if offer['job'] == 'overrun':
        require(set(files) == {'entry.dat'} and not seen_dirs, 'actual inert timeout partial tree')
        return dict(entry=entry, regularFiles=1, files=rows, durableOutputAudit=durable, outcome='INERT_TIMEOUT_NO_MODEL_RESULT')
    manifest = bounded_json(root / 'manifest.dat', 1048576)
    require(manifest['kind'] == 'COMPLETE_ACTUAL_READER_OUTPUT' and manifest['excludesOnlySelf'] is True and
            sorted(manifest['files'], key=lambda r:r['path']) == sorted([r for r in rows if r['path'] != 'manifest.dat'], key=lambda r:r['path']),
            'complete actual manifest excludes only itself')
    if offer['job'] in ('hash','permit','nonzero'):
        require(set(files) == {'entry.dat','fail.dat','manifest.dat'} and not seen_dirs, 'exact no-model refusal artifacts')
        failure = bounded_json(root / 'fail.dat', 16384)
        expected = dict(state='ACTUAL_DRIVER_REFUSAL_REVIEW_REQUIRED', job=offer['job'],
                        code=offer['expected']['code'], name='Error', message=offer['expected']['code'],
                        modelImportAttempted=False, modelImportCompleted=False, modelApiCalls=0,
                        completedControlIDs=[], fullMatrixPartialRowsObserved=False, nativeIntegration=False, retry=False)
        require(json.dumps(failure,sort_keys=True,allow_nan=False) == json.dumps(expected,sort_keys=True,allow_nan=False),
                'specific no-model refusal; no generic setup credit')
        return dict(entry=entry, regularFiles=3, files=rows, durableOutputAudit=durable, outcome=offer['expected']['code'])
    expected_files = set(payload) | {'entry.dat','input.dat','reads.dat','result.dat','manifest.dat'}
    if offer['job'] == 'control': expected_files |= {'case1.dat','case2.dat','case3.dat'}
    require(set(files) == expected_files, 'exact complete normal model artifacts')
    for name,row in payload.items():
        require(files[name]['bytes'] == row['bytes'] and files[name]['sha256'] == row['sha256'], 'thirteen exact staged payloads')
    identities = bounded_json(root / 'input.dat',4194304)
    require(identities == [{k:r[k] for k in ('path','alias','bytes','sha256')} for r in bundle['payload']], 'complete staged identities')
    cases = bounded_json(HERE / 'cases.dat', 133851); case_by_id = {c['id']:c for c in cases['cases']}
    ids = bundle['controlIDs'] if offer['job'] == 'control' else bundle['orderedCaseIDs']
    reads = bounded_json(root / 'reads.dat',4194304)
    require(reads['nativeIntegration'] is False and [r['id'] for r in reads['cases']] == ids, 'complete ordered actual API outputs')
    require(set(reads) == ({'cases','nativeIntegration'} if offer['job'] == 'control' else {'status','cases','nativeIntegration'}) and
            (offer['job'] == 'control' or reads['status'] == 'prospective-execution'), 'exact API top-level output shape')
    for number,row in enumerate(reads['cases'],1):
        expect = case_by_id[row['id']]['expect']
        if offer['job'] == 'control':
            require(row == bounded_json(root / ('case'+str(number)+'.dat'),4194304), 'complete control object equality')
            actual = row['result']
            for key,want in expect.items():
                value = actual
                for part in key.split('.'):
                    require(isinstance(value,dict) and part in value, 'dotted control expectation present')
                    value = value[part]
                require(json.dumps(value,sort_keys=True,allow_nan=False) == json.dumps(want,sort_keys=True,allow_nan=False), 'exact typed control expectation')
            require(row['ok'] is actual['ok'] and row['error'] == actual.get('error') and row['errorType'] == actual.get('errorType'), 'control summary joins')
        else:
            require(set(row) == {'id','ok','error','errorType','blockRestarts'} and type(row['ok']) is bool and
                    isinstance(row['blockRestarts'],list), 'exact matrix summary shape')
            for key in ('ok','error','errorType'):
                if key in expect:
                    require(json.dumps(row[key],allow_nan=False) == json.dumps(expect[key],allow_nan=False), 'available actual summary expectation')
    result = bounded_json(root / 'result.dat',16384)
    expected = dict(state='HOST_MODEL_COLLECTED_REVIEW_REQUIRED',job=offer['job'],retry=False,
                    nodePid=entry['nodePid'],nodeParent=entry['nodeParent'],guard=entry['guard'],
                    modelImportAttempted=True,modelImportCompleted=True,modelApiCalls=3 if offer['job']=='control' else 1,
                    declaredCases=len(ids),matrixCases=115,historicalCases=64,caseIDs=ids,
                    modelSha256=bundle['modelSha256'],casesSha256=bundle['casesSha256'],nativeIntegration=False,
                    newNativeMeasurements=False,sharedWireSelected=False,productGateAcceptance=False,nextJobAllocated=False)
    require(json.dumps(result,sort_keys=True,allow_nan=False) == json.dumps(expected,sort_keys=True,allow_nan=False), 'exact model result and scope')
    return dict(entry=entry,regularFiles=len(rows),files=rows,durableOutputAudit=durable,caseIDs=ids,outcome='ACTUAL_MODEL_OUTPUT_REVIEW_REQUIRED')


def overrun_ending(offer, retention, guard_rows):
    require(FINAL_ECHILD and not LATCHED and all(r['identity'].get('available') and
            r['identity'].get('state') == 'Z' and r['identity'].get('ppid') == os.getpid() and
            r['identity'].get('cmdlineHex') == '' for r in WAITS), 'actual complete known timeout ending')
    direct = [r for r in WAITS if r['pid'] == DIRECT.pid]
    adopted = [r for r in WAITS if r['pid'] != DIRECT.pid]
    require(len(direct) == 1 and direct[0]['terminal'] == 124 and os.WIFEXITED(direct[0]['rawStatus']) and
            os.WEXITSTATUS(direct[0]['rawStatus']) == 124, 'actual timeout124')
    require(len(adopted) <= 1 and (not adopted and not HELD or
            len(adopted) == 1 and HELD == ['UNEXPECTED_ADOPTED_CHILD_WAITED'] and
            adopted[0]['pid'] == retention['entry']['nodePid'] and adopted[0]['terminal'] == -signal.SIGKILL and
            os.WIFSIGNALED(adopted[0]['rawStatus']) and os.WTERMSIG(adopted[0]['rawStatus']) == signal.SIGKILL),
            'only the recorded inert Node may be an actually reaped adopted child')
    require(guard_rows[1]['outcome'] == 'guard stopped by SIGTERM' and guard_rows[1]['code'] is None,
            'actual guard intentional timeout ending')
    return direct[0]


def main():
    global DIRECT, DIRECT_SIGNAL_ALLOWED, LAUNCH_STARTED, OVERRUN_CONTROL
    require(len(sys.argv) == 2 and 'ORIGO_GUARD' not in os.environ and sys.platform == 'linux', 'Linux allocation outside guard')
    signal.signal(signal.SIGCHLD, signal.SIG_DFL)
    for number in (signal.SIGALRM, signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
        signal.signal(number, latch)
    remaining = 118 - (time.monotonic_ns() - BEGAN) / 1e9
    require(remaining > 0, 'deadline before setup')
    signal.setitimer(signal.ITIMER_REAL, remaining)
    namespace = Path(sys.argv[1]).stem
    require(namespace in COMMANDS and sys.argv[1] == '/workspace/scratch/'+namespace+'.alc', 'closed allocation selector')
    offer_path = HERE / (COMMANDS[namespace]+'.dat')
    offer = bounded_json(offer_path,65536)
    require(offer['job'] == COMMANDS[namespace], 'closed offer job')
    OVERRUN_CONTROL = offer['job'] == 'overrun'
    expected_ending_validated = False
    allocation_path = Path(sys.argv[1]); require(str(allocation_path) == offer['allocation'], 'exact allocation path')
    require(allocation_path.stat().st_size <= 16384, 'bounded allocation')
    allocation = json.loads(allocation_path.read_text())
    require(allocation.get('kind') == 'P5_DIRECT_READER_SOURCE_ROUTE_ALLOCATION' and allocation.get('runtimeAuthority') is True and
            allocation.get('offerSha256') == digest(offer_path) and allocation.get('launcherSha256') == digest(Path(__file__)) and
            allocation.get('budget') == offer['budget'] and allocation.get('sourceBasisCommit') == offer['sourceBasisCommit'], 'exact root allocation')
    require(isinstance(allocation.get('packetCommit'), str) and len(allocation['packetCommit']) == 40 and
            all(ch in '0123456789abcdef' for ch in allocation['packetCommit']), 'actual published identity')
    preflight_path = Path(offer['runtimePreflight'])
    require(preflight_path.stat().st_size <= 32768 and digest(preflight_path) == allocation['runtimePreflightSha256'], 'root pre-start host observation')
    preflight = json.loads(preflight_path.read_text())
    require(preflight['kind'] == 'P5_DIRECT_READER_ROOT_DATA_HOST_PREFLIGHT' and preflight['completedBeforePythonLaunch'] is True and
            preflight['originalOuterGuardEnvironmentAbsent'] is True and preflight['runtimeManifestSha256'] == digest(HERE / 'runtime.dat') and
            preflight['allMemberBytesModesRealpathsVerified'] is True and preflight['allScopedTreeSetsTypesVerified'] is True and
            preflight['allRuntimeLinksAndAbsencesVerified'] is True, 'pre-start runtime predicates')
    require(time.CLOCK_BOOTTIME == 7 and preflight['bootId'] == Path('/proc/sys/kernel/random/boot_id').read_text().strip(), 'actual Linux BOOTTIME boot identity')
    runtime_before = verify_runtime(); members(offer)
    controls = offer['requiredAcceptedControls']
    if controls:
        actual_controls = allocation.get('acceptedControls')
        require(isinstance(actual_controls,list) and len(actual_controls) == 4 and
                [r.get('job') for r in actual_controls] == ['hash','permit','nonzero','overrun'], 'four separate actual wrapper controls')
        for row in actual_controls:
            require(row.get('rootAccepted') is True and isinstance(row.get('path'),str) and
                    isinstance(row.get('acceptanceCommit'),str) and len(row['acceptanceCommit']) == 40 and
                    all(c in '0123456789abcdef' for c in row['acceptanceCommit']) and
                    digest(Path(row['path'])) == row.get('sha256'), 'actual accepted wrapper evidence binding')
    predecessor = offer['requiredAcceptedPredecessor']
    if predecessor is not None:
        actual = allocation.get('acceptedPredecessor')
        require(isinstance(actual,dict) and actual.get('rootAccepted') is True and actual.get('job') == 'control' and
                isinstance(actual.get('path'),str) and isinstance(actual.get('acceptanceCommit'),str) and
                len(actual['acceptanceCommit']) == 40 and all(c in '0123456789abcdef' for c in actual['acceptanceCommit']) and
                digest(Path(actual['path'])) == actual.get('sha256'), 'actual separately accepted three-case predecessor')
    paths = [Path(offer[k]) for k in ('stdout','stderr','receipt','guardLog')]
    require(len(set(paths)) == 4 and not any(p.exists() or p.is_symlink() for p in paths + [Path(offer['work'])]), 'fresh first-result namespace')
    require(all(str(p.parent.resolve()) == '/workspace/scratch' for p in paths), 'capture parent')
    subreaper_operations = subreaper()
    require(not LATCHED and time.monotonic_ns() - BEGAN < 5000000000, 'prelaunch five-second reserve or signal')
    receipt = dict(state='HELD_INCOMPLETE', allocation=dict(path=str(allocation_path), packetCommit=allocation['packetCommit'], kind=allocation['kind']),
                   allocationSha256=digest(allocation_path), offerSha256=digest(offer_path),
                   rootPrestartHostPreflight=dict(path=str(preflight_path), sha256=digest(preflight_path)),
                   runtimePreflight=runtime_before, subreaperOperations=subreaper_operations,
                   argv=offer['argv'], cwd=offer['cwd'], environment=offer['environment'],
                   sampledScope='single direct model/control Node subtree; outer/timeout/guard/prepost excluded',
                   nativeExecution=False, wholeIntervalRequiresExternalReadback=True)
    code = 70
    try:
        with paths[0].open('xb') as out, paths[1].open('xb') as err:
            os.fchmod(out.fileno(), 0o644); os.fchmod(err.fileno(), 0o644)
            LAUNCH_STARTED = True
            phase_start = time.clock_gettime_ns(time.CLOCK_BOOTTIME)
            DIRECT = subprocess.Popen(offer['argv'], cwd=offer['cwd'], env=offer['environment'],
                                      stdin=subprocess.DEVNULL, stdout=out, stderr=err, start_new_session=True, umask=0o022)
            DIRECT_SIGNAL_ALLOWED = True; receipt['outerChildPid'] = DIRECT.pid
            own_all_children()
            out.flush(); err.flush(); os.fsync(out.fileno()); os.fsync(err.fileno())
        receipt['captures'] = capture_eof(paths[:2])
        phase_end = time.clock_gettime_ns(time.CLOCK_BOOTTIME)
        phase_ns = phase_end - phase_start
        receipt['activePhase'] = dict(api='CLOCK_BOOTTIME',clockId=7,unit='ns',bootId=preflight['bootId'],
                                      startNs=phase_start,endNs=phase_end,elapsedNs=phase_ns,
                                      strictlyUnder25Seconds=0 < phase_ns < 25000000000)
        receipt['launchThroughCaptureCloseNs'] = time.monotonic_ns() - BEGAN
        require(FINAL_ECHILD and not LATCHED, 'actual ending or outer interruption')
        members(offer); receipt['runtimePostflight'] = verify_runtime()
        require(digest(offer_path) == allocation['offerSha256'] and digest(Path(__file__)) == allocation['launcherSha256'], 'post-target command and launcher identity')
        require(paths[3].stat().st_size <= 65536, 'bounded complete guard log')
        guard_audit = durable_regular(paths[3], 65536, 0o644)
        guard_rows = [json.loads(line) for line in paths[3].read_text().splitlines()]
        require(len(guard_rows) == 2 and [r['event'] for r in guard_rows] == ['start','end'] and
                all(r['limitMB'] == 600 and r['heapMB'] == 64 for r in guard_rows) and
                all(isinstance(r['at'],str) and len(r['at']) == 24 for r in guard_rows) and
                guard_rows[0]['waitedSeconds'] == 0, 'actual guard envelope')
        receipt['guardRows'] = [{k:r[k] for k in ('event','at','limitMB','heapMB')} for r in guard_rows]
        receipt['guardCapture'] = dict(path=str(paths[3]), **guard_audit)
        retention = output_tree(offer)
        receipt['outputRetention'] = retention
        if OVERRUN_CONTROL:
            waited = overrun_ending(offer,retention,guard_rows)
            require(25000000000 <= phase_ns < 118000000000, 'actual BOOTTIME overrun discriminator')
            descendant = max(r['rusage']['ru_maxrss'] for r in WAITS) * 1024
            receipt['expectedNegativeEnding'] = dict(kind='INERT_TIMEOUT_AND_BOOTTIME_REFUSAL',
                specificWaitCount=len(WAITS),adoptedInertNodeActuallyWaited=len(WAITS)==2,
                pricePeak='maximum of every specific actual wait; no CHILDREN subtraction',normalModelAccepted=False)
            expected_ending_validated = True
        else:
            require(not HELD and len(WAITS) == 1 and WAITS[0]['pid'] == DIRECT.pid, 'normal sole direct wait topology')
            waited = WAITS[0]
            require(waited['terminal'] == offer['expected']['terminal'] and os.WIFEXITED(waited['rawStatus']) and
                    os.WEXITSTATUS(waited['rawStatus']) == offer['expected']['terminal'] and
                    waited['identity']['state'] == 'Z' and waited['identity']['cmdlineHex'] == '', 'exact raw target terminal')
            require(guard_rows[1]['code'] == offer['expected']['terminal'] and
                    guard_rows[1]['outcome'] == 'exit '+str(offer['expected']['terminal']), 'exact guard target terminal')
            require(0 < phase_ns < 25000000000, 'single containing BOOTTIME interval strictly below25 seconds')
            descendant = waited['rusage']['ru_maxrss'] * 1024
        receipt['targetTerminal'] = waited['terminal']
        code = 0
        require(descendant > 0, 'actual specific wait peak')
        # All source/runtime/output/capture parsing and streaming hashes precede O.
        own_usage = resource.getrusage(resource.RUSAGE_SELF); own = own_usage.ru_maxrss * 1024
        price = own + 4 * descendant + 8 * 1024 * 1024
        receipt['expectedNegativeWholeActorPrice' if OVERRUN_CONTROL else 'normalWholeActorPrice'] = dict(actorBound=5, launcherSelfRawKiB=own_usage.ru_maxrss,
            launcherSelfRawUsage={n:getattr(own_usage,n) for n in dir(own_usage) if n.startswith('ru_')},
            launcherSelfPeakBytes=own, outerWaitedPeakBytes=descendant, timeoutGuardModelQueryMultiplier=4,
            finalIoReserveBytes=8*1024*1024, conservativeBytes=price, limitBytes=600*1024*1024,
            formula='O + 4*T + 8MiB', basis='Five sealed roles; normal sole wait or explicitly scoped inert-timeout specific waits, actual ECHILD; bounded final tail')
        require(price <= 600*1024*1024 and not LATCHED and time.monotonic_ns()-BEGAN < 118000000000, 'whole price/deadline held')
        receipt['state'] = 'DIRECT_MODEL_TERMINAL_PENDING_INDEPENDENT_REVIEW' if offer['job'] in ('control','matrix') else 'WRAPPER_EXPECTED_NEGATIVE_PENDING_INDEPENDENT_REVIEW'
    except BaseException as error:
        hold(type(error).__name__ + ': ' + str(error)); code = 70
        print('HELD: ' + str(error), file=sys.stderr, flush=True)
    finally:
        if LAUNCH_STARTED and not FINAL_ECHILD:
            hold('EXCEPTIONAL_OWNERSHIP_DRAIN'); own_all_children()
        receipt.update(waits=WAITS, finalECHILD=FINAL_ECHILD, signals=sorted(LATCHED), held=HELD,
                       processExtinctionClaimed=False, resourceReleaseAccepted=False,
                       elapsedBeforeReceiptWriteNs=time.monotonic_ns()-BEGAN)
        if (HELD and not (OVERRUN_CONTROL and expected_ending_validated and code == 0)) or LATCHED:
            receipt['state'] = 'HELD_ACTUAL_WAITED_ENDING_PENDING_REVIEW'; code = 70
        receipt['terminalReturned'] = code
        final_blob = (json.dumps(receipt,separators=(',', ':'),allow_nan=False)+'\n').encode('utf8')
        require(len(final_blob) <= 65536, '64 KiB final outer cap')
        with paths[2].open('xb') as target:
            target.write(final_blob); target.flush(); os.fsync(target.fileno())
        after = time.monotonic_ns()-BEGAN
        if LATCHED or after >= 118000000000:
            hold('FINALISATION_DEADLINE_OR_INTERRUPTION'); code = 70
        print(json.dumps(dict(state='OUTER_RECEIPT_FSYNCED',terminal=code,
                              elapsedThroughReceiptFsyncNs=after,under120Seconds=after < 120000000000)),flush=True)
        if LATCHED or time.monotonic_ns()-BEGAN >= 118000000000: code = 70
        signal.setitimer(signal.ITIMER_REAL,0)
    return code if code >= 0 else 128-code


if __name__ == '__main__':
    try:
        result = main()
    except BaseException:
        if LAUNCH_STARTED and not FINAL_ECHILD:
            hold('TOPLEVEL_EXCEPTION_OWNERSHIP_DRAIN'); own_all_children()
        raise
    else:
        sys.exit(result)
