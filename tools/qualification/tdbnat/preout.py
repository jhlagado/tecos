"""TDB finite private DATA preparation.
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


def require(condition, message):
    if not condition:
        raise ValueError(message)


def hold(reason):
    if reason not in HELD and len(HELD) < 32:
        HELD.append(reason)
        print('TDB prep HELD: ' + reason + '; retaining actual child ownership', file=sys.stderr, flush=True)


def digest(path):
    value = hashlib.sha256()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(131072), b''):
            value.update(block)
    return value.hexdigest()


def members(offer):
    for row in offer['members']:
        path = Path(row['path']); value = path.lstat()
        require(stat.S_ISREG(value.st_mode) and value.st_nlink == 1 and str(path.resolve()) == row['realpath'] and value.st_size == row['bytes'] and
                oct(stat.S_IMODE(value.st_mode)) == row['mode'] and digest(path) == row['sha256'], 'member mismatch: ' + str(path))
    for name in offer['searchAbsences']:
        path=Path(name); require(not path.exists() and not path.is_symlink(), 'unbound earlier PATH command appeared')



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
        if (HELD or LATCHED) and DIRECT is not None and DIRECT_SIGNAL_ALLOWED and not DIRECT_REAP_STARTED and not forwarded:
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


def bounded_regular(path, maximum, mode=0o644):
    value = path.lstat()
    require(stat.S_ISREG(value.st_mode) and value.st_nlink == 1 and
            stat.S_IMODE(value.st_mode) == mode and value.st_size <= maximum and
            path.resolve() == path, 'bounded plain single-link file: ' + str(path))
    fd = os.open(path,os.O_RDONLY|os.O_NOFOLLOW)
    try:
        before=os.fstat(fd); chunks=[]; total=0
        while True:
            block=os.read(fd,min(131072,maximum+1-total))
            if not block:
                break
            chunks.append(block); total+=len(block); require(total <= maximum,'bounded descriptor bytes')
        raw=b''.join(chunks); after=os.fstat(fd)
    finally:
        os.close(fd)
    require(len(raw) == value.st_size and len(raw) <= maximum and
            (before.st_dev,before.st_ino,before.st_size,before.st_mtime_ns,before.st_ctime_ns) ==
            (after.st_dev,after.st_ino,after.st_size,after.st_mtime_ns,after.st_ctime_ns) and
            before.st_ino == value.st_ino and before.st_dev == value.st_dev and before.st_nlink == 1 and after.st_nlink == 1 and
            stat.S_IMODE(before.st_mode) == mode and stat.S_IMODE(after.st_mode) == mode, 'stable bounded bytes')
    return raw


def prepared_tree(offer, allocation, after_native=False):
    spec = json.loads((HERE / 'copy.dat').read_text())
    root = Path(spec['destinationRoot']); require(root.resolve() == root, 'canonical prepared root')
    require(stat.S_ISDIR(root.lstat().st_mode) and stat.S_IMODE(root.stat().st_mode) == 0o755, 'plain prepared root')
    receipt_path = root / 'copied.dat'; raw = bounded_regular(receipt_path, 262144)
    receipt_hash = hashlib.sha256(raw).hexdigest(); receipt = json.loads(raw)
    expected_rows = [dict(path=r['destination'], bytes=r['bytes'], mode='0o644', sha256=r['sha256']) for r in spec['copies']]
    require(receipt['kind'] == 'TDB_CURRENT_NATIVE01_COPIED_DATA_PENDING_INDEPENDENT_ADMISSION' and
            receipt['copySpecSha256'] == digest(HERE / 'copy.dat') and
            receipt['sourceCommit'] == spec['sourceCommit'] and receipt['compilerCommit'] == spec['compilerCommit'] and
            receipt['copiedFiles'] == 751 and receipt['copiedBytes'] == spec['copiedBytes'] and
            receipt['files'] == expected_rows and receipt['directories'] == spec['destinationDirectories'] and
            receipt['nativeExecuted'] is False and receipt['productQualified'] is False and receipt['admissionAccepted'] is False and
            isinstance(receipt['intervalThroughReadbackNs'],int) and 0 < receipt['intervalThroughReadbackNs'] < 105000000000,
            'exact complete DATA preparation receipt')
    require(0 < receipt['selfRawUsage']['ru_maxrss'] * 1024 <= 600*1024*1024, 'retained preparation SELF')
    if offer['phase'] == 'native':
        commit = allocation.get('preparationAcceptanceCommit')
        require(allocation.get('preparationAccepted') is True and
                allocation.get('preparationReceiptSha256') == receipt_hash and
                isinstance(commit,str) and len(commit) == 40 and all(ch in '0123456789abcdef' for ch in commit),
                'separate root accepted actual preparation binding')
    expected_files = {r['path'] for r in expected_rows} | {'copied.dat'}
    expected_dirs = set(spec['destinationDirectories'])
    files, directories = set(), set()
    for current, dirs, names in os.walk(root, followlinks=False):
        for name in dirs + names:
            path = Path(current) / name; info = path.lstat(); rel = path.relative_to(root).as_posix()
            if stat.S_ISREG(info.st_mode):
                require(info.st_nlink == 1 and stat.S_IMODE(info.st_mode) == 0o644, 'prepared regular mode/link')
                files.add(rel)
            elif stat.S_ISDIR(info.st_mode):
                require(stat.S_IMODE(info.st_mode) == 0o755, 'prepared directory mode'); directories.add(rel)
            else:
                raise RuntimeError('prepared tree link/special entry')
            require(len(files) <= len(expected_files) and len(directories) <= len(expected_dirs), 'prepared entry overflow')
    require(files == expected_files and directories == expected_dirs, 'complete prepared tree; no ambient or extra input')
    for row in expected_rows:
        path = root / row['path']; info = path.lstat()
        require(info.st_size == row['bytes'] and digest(path) == row['sha256'], 'prepared byte binding: ' + row['path'])
    return dict(copyReceiptSha256=receipt_hash, copySpecSha256=receipt['copySpecSha256'], files=751,
                sourceFiles=40, compilerFiles=690, beforeArtifacts=18, helperFiles=3, bytes=spec['copiedBytes'], directories=len(spec['destinationDirectories']))


def output_tree(offer, allocation, guard_rows):
    retained = prepared_tree(offer, allocation, False)
    receipt = json.loads(bounded_regular(Path(offer['work'])/'copied.dat',262144))
    require(type(receipt['leafPid']) is int and type(receipt['leafParent']) is int and receipt['leafPid'] > 1 and
            receipt['leafParent'] > 1 and receipt['guard'] == str(receipt['leafParent']) and
            receipt['argv'] == offer['leafArgv'][4:], 'actual direct copy Python configuration')
    expected_env = dict(offer['environment'], ORIGO_GUARD=receipt['guard'], NODE_OPTIONS='--max-old-space-size=64')
    require(receipt['environment'] == expected_env and receipt['leafPid'] != receipt['leafParent'], 'actual copy environment and guard parent')
    raw, framing = guarded_stdout(offer, guard_rows, 512)
    require(len(raw.splitlines()) == 1 and raw.endswith(b'\n'), 'one complete copy JSON line')
    result = json.loads(raw)
    require(set(result) == {'state','copiedFiles','receiptSha256','elapsedThroughReceiptNs'} and
            result['state'] == 'COPY_RECEIPT_FSYNCED' and result['copiedFiles'] == 751 and
            result['receiptSha256'] == retained['copyReceiptSha256'] and
            type(result['elapsedThroughReceiptNs']) is int and 0 < result['elapsedThroughReceiptNs'] < 105000000000,
            'actual complete copy terminal sample')
    require(type(result['copiedFiles']) is int and raw == (json.dumps(dict(
        state='COPY_RECEIPT_FSYNCED', copiedFiles=751, receiptSha256=retained['copyReceiptSha256'],
        elapsedThroughReceiptNs=result['elapsedThroughReceiptNs'])) + '\n').encode(),
        'exact pinned copy leaf JSON serialization and field order')
    require(Path(offer['stderr']).stat().st_size == 0, 'normal copy stderr empty')
    return dict(prepared=retained, stdoutFraming=framing, nativeExecuted=False, admissionAccepted=False, productQualified=False)


def guarded_stdout(offer, guard_rows, leaf_cap):
    """Validate the complete shared stream without claiming guard-start scheduling."""
    start, end = guard_rows
    common = {'name','command','limitMB','heapMB','event','at'}
    require(set(start) == common | {'freePercent','load','waitedSeconds'} and
            set(end) == common | {'outcome','code','peakMB','processes','seconds','freePercentAtEnd'},
            'complete normal guard row shapes')
    require(all(r['name'] == offer['normalStdout']['guardName'] and
                r['command'] == offer['normalStdout']['guardCommand'] for r in guard_rows),
            'exact guard name and displayed leaf command')
    require(start['freePercent'] is None and end['freePercentAtEnd'] is None and
            type(start['waitedSeconds']) is int and start['waitedSeconds'] == 0 and
            type(end['code']) is int and end['code'] == 0 and end['outcome'] == 'exit 0',
            'closed Linux sysctl absences and normal guard outcome')
    for key in ('peakMB','processes'):
        require(type(end[key]) is int and end[key] >= 0, 'guard sampled integer field')

    def decimal(value, places):
        require(type(value) in (int,float) and 0 <= value < 1e21, 'finite normal guard decimal')
        text = format(value, '.' + str(places) + 'f').rstrip('0').rstrip('.')
        require(text and float(text) == value, 'guard rounded decimal joins log')
        return text

    expected = [
        (start['name'] + ': started, limit 600 MB, heap 64 MB, memory free null percent, load ' +
         decimal(start['load'],2) + ', waited 0 s').encode('ascii'),
        (end['name'] + ': exit 0, peak ' + str(end['peakMB']) + ' MB, ' + str(end['processes']) +
         ' processes at most, ' + decimal(end['seconds'],1) + ' s').encode('ascii'),
    ]
    raw = bounded_regular(Path(offer['stdout']), leaf_cap + 4096, 0o600)
    lines = raw.splitlines(keepends=True)
    require(lines and all(line.endswith(b'\n') and b'\r' not in line for line in lines),
            'complete LF shared stdout framing')
    leaf, clocks, indices = [], [], []
    for index, line in enumerate(lines):
        if line.startswith(b'mem-guard '):
            frame = line[:-1].split(b' ',2)
            require(len(frame) == 3 and len(clocks) < 2, 'exact two guard stdout frames')
            clock = frame[1].decode('ascii')
            require(len(clock) == 8 and clock[2] == clock[5] == ':' and
                    all(clock[i] in '0123456789' for i in (0,1,3,4,6,7)) and
                    int(clock[:2]) < 24 and int(clock[3:5]) < 60 and int(clock[6:]) < 60,
                    'actual guard local clock syntax')
            require(frame[2] == expected[len(clocks)], 'guard stdout body joins complete log')
            clocks.append(clock); indices.append(index)
        else:
            leaf.append(line)
    require(len(clocks) == 2 and indices[0] < indices[1] == len(lines)-1,
            'complete start/end frames; end follows all leaf writes')
    require(sum(len(lines[i]) for i in indices) <= 4096, 'combined exact guard frame cap')
    value = b''.join(leaf)
    require(0 < len(value) <= leaf_cap, 'bounded complete leaf portion')
    return value, dict(sharedBytes=len(raw), sharedSha256=hashlib.sha256(raw).hexdigest(),
                       leafBytes=len(value), leafSha256=hashlib.sha256(value).hexdigest(),
                       guardFrameLineIndices=indices, guardLocalClocks=clocks,
                       startBeforeLeafRequired=False, localClockEqualsUtcLogClaimed=False)


def main():
    global DIRECT, DIRECT_SIGNAL_ALLOWED, LAUNCH_STARTED
    require(len(sys.argv) == 2 and 'ORIGO_GUARD' not in os.environ and sys.platform == 'linux', 'Linux allocation outside guard')
    os.umask(0o077)
    signal.signal(signal.SIGCHLD, signal.SIG_DFL)
    for number in (signal.SIGALRM, signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
        signal.signal(number, latch)
    remaining = 118 - (time.monotonic_ns() - BEGAN) / 1e9
    require(remaining > 0, 'deadline before setup')
    signal.setitimer(signal.ITIMER_REAL, remaining)
    offer = json.loads((HERE / 'prep.dat').read_text())
    allocation_path = Path(sys.argv[1]); require(str(allocation_path) == offer['allocation'], 'exact allocation path')
    require(allocation_path.stat().st_size <= 16384, 'bounded allocation')
    allocation = json.loads(allocation_path.read_text())
    require(allocation.get('kind') == 'TDB_CURRENT_NATIVE01_PREPARATION_ALLOCATION' and allocation.get('runtimeAuthority') is True and
            allocation.get('offerSha256') == digest(HERE / 'prep.dat') and allocation.get('launcherSha256') == digest(Path(__file__)) and
            allocation.get('budget') == offer['budget'] and allocation.get('sourceBasisCommit') == offer['sourceBasisCommit'], 'exact root allocation')
    require(isinstance(allocation.get('packetCommit'), str) and len(allocation['packetCommit']) == 40 and
            all(ch in '0123456789abcdef' for ch in allocation['packetCommit']), 'actual published identity')
    preflight_path = Path(offer['runtimePreflight'])
    require(preflight_path.stat().st_size <= 32768 and digest(preflight_path) == allocation['runtimePreflightSha256'], 'root pre-start host observation')
    preflight = json.loads(preflight_path.read_text())
    require(preflight['kind'] == 'TDB_CURRENT_NATIVE01_PREP_ROOT_DATA_HOST_PREFLIGHT' and preflight['completedBeforePythonLaunch'] is True and
            preflight['originalOuterGuardEnvironmentAbsent'] is True and preflight['runtimeManifestSha256'] == digest(HERE / 'runtime.dat') and
            preflight['allMemberBytesModesRealpathsVerified'] is True and preflight['allScopedTreeSetsTypesVerified'] is True and
            preflight['allRuntimeLinksAndAbsencesVerified'] is True, 'pre-start runtime predicates')
    require(preflight.get('copySourcesBytesModesDirectoriesVerified') is True, 'pre-start finite private/source tree observation')
    require(preflight.get('nodeBinPsAbsent') is True and preflight.get('nodeBinSysctlAbsent') is True,
            'pre-start exact PATH resolution: ps and sysctl absent in Node bin')
    runtime_before = verify_runtime(); members(offer)
    require(dict(os.environ) == offer['environment'] and 'TECOS_ABI' not in os.environ, 'exact cleared initial environment')
    paths = [Path(offer[k]) for k in ('stdout','stderr','receipt','guardLog')]
    require(len(set(paths)) == 4 and not any(p.exists() or p.is_symlink() for p in paths + [Path(offer['work'])]), 'fresh first-result namespace')
    require(all(str(p.parent.resolve()) == '/workspace/scratch' for p in paths), 'capture parent')
    subreaper_operations = subreaper()
    require(not LATCHED and time.monotonic_ns() - BEGAN < 5000000000, 'prelaunch five-second reserve or signal')
    receipt = dict(state='HELD_INCOMPLETE', allocation=dict(path=str(allocation_path), packetCommit=allocation['packetCommit'], kind=allocation['kind']),
                   allocationSha256=digest(allocation_path), offerSha256=digest(HERE / 'prep.dat'),
                   rootPrestartHostPreflight=dict(path=str(preflight_path), sha256=digest(preflight_path)),
                   runtimePreflight=runtime_before, subreaperOperations=subreaper_operations,
                   argv=offer['argv'], cwd=offer['cwd'], environment=offer['environment'],
                   sampledScope='single finite copy Python subtree; outer/timeout/guard/prepost excluded',
                   nativeExecution=False, wholeIntervalRequiresExternalReadback=True)
    code = 70
    try:
        with paths[0].open('xb') as out, paths[1].open('xb') as err:
            os.fchmod(out.fileno(),0o600); os.fchmod(err.fileno(),0o600)
            LAUNCH_STARTED = True
            DIRECT = subprocess.Popen(offer['argv'], cwd=offer['cwd'], env=offer['environment'],
                                      stdin=subprocess.DEVNULL, stdout=out, stderr=err, start_new_session=True, umask=0o022)
            DIRECT_SIGNAL_ALLOWED = True; receipt['outerChildPid'] = DIRECT.pid
            own_all_children()
            out.flush(); err.flush(); os.fsync(out.fileno()); os.fsync(err.fileno())
        receipt['launchThroughCaptureCloseNs'] = time.monotonic_ns() - BEGAN
        require(FINAL_ECHILD and not HELD and not LATCHED, 'ending held')
        require(len(WAITS) == 1 and WAITS[0]['pid'] == DIRECT.pid, 'normal sole direct wait topology')
        waited = WAITS[0]; code = waited['terminal']; receipt['terminal'] = code
        members(offer); receipt['runtimePostflight'] = verify_runtime()
        receipt['captures'] = [dict(path=str(p), bytes=p.stat().st_size, sha256=digest(p)) for p in paths[:2]]
        require(all(p.stat().st_size <= 64000000 for p in paths[:2]), 'raw stream cap exceeded; retain first whole streams')
        require(code == 0 and os.WIFEXITED(waited['rawStatus']) and os.WEXITSTATUS(waited['rawStatus']) == 0 and
                waited['identity']['state'] == 'Z' and waited['identity']['cmdlineHex'] == '', 'normal exact raw terminal')
        require(paths[3].stat().st_size <= 65536, 'bounded complete guard log')
        guard_rows = [json.loads(line) for line in paths[3].read_text().splitlines()]
        require(len(guard_rows) == 2 and [r['event'] for r in guard_rows] == ['start','end'] and
                all(r['limitMB'] == 600 and r['heapMB'] == 64 for r in guard_rows) and
                all(isinstance(r['at'],str) and len(r['at']) == 24 for r in guard_rows) and
                guard_rows[0]['waitedSeconds'] == 0 and guard_rows[1]['code'] == 0 and guard_rows[1]['outcome'] == 'exit 0', 'normal guard joins')
        receipt['guardRows'] = [{k:r[k] for k in ('event','at','limitMB','heapMB')} for r in guard_rows]
        receipt['guardCapture'] = dict(path=str(paths[3]), bytes=paths[3].stat().st_size, sha256=digest(paths[3]))
        receipt['outputRetention'] = output_tree(offer, allocation, guard_rows)
        descendant = waited['rusage']['ru_maxrss'] * 1024
        require(descendant > 0, 'specific waited descendant maximum')
        # All source/runtime/output/capture parsing and streaming hashes precede O.
        own_usage = resource.getrusage(resource.RUSAGE_SELF); own = own_usage.ru_maxrss * 1024
        price = own + 4 * descendant + 8 * 1024 * 1024
        receipt['normalWholeActorPrice'] = dict(actorBound=5, launcherSelfRawKiB=own_usage.ru_maxrss,
            launcherSelfRawUsage={n:getattr(own_usage,n) for n in dir(own_usage) if n.startswith('ru_')},
            launcherSelfPeakBytes=own, outerWaitedPeakBytes=descendant, timeoutGuardCopyQueryMultiplier=4,
            finalIoReserveBytes=8*1024*1024, conservativeBytes=price, limitBytes=600*1024*1024,
            formula='O + 4*T + 8MiB', basis='Five sealed normal roles; sole exact wait, actual ECHILD, no adoption or lost status; bounded final tail')
        require(price <= 600*1024*1024 and not LATCHED and time.monotonic_ns()-BEGAN < 118000000000, 'whole price/deadline held')
        receipt['state'] = 'TDB_DATA_PREPARATION_TERMINAL_PENDING_INDEPENDENT_ADMISSION'
    except BaseException as error:
        hold(type(error).__name__ + ': ' + str(error)); code = 70
        print('HELD: ' + str(error), file=sys.stderr, flush=True)
    finally:
        if LAUNCH_STARTED and not FINAL_ECHILD:
            hold('EXCEPTIONAL_OWNERSHIP_DRAIN'); own_all_children()
        receipt.update(waits=WAITS, finalECHILD=FINAL_ECHILD, signals=sorted(LATCHED), held=HELD,
                       processExtinctionClaimed=False, resourceReleaseAccepted=False,
                       elapsedBeforeReceiptWriteNs=time.monotonic_ns()-BEGAN)
        if HELD or LATCHED:
            receipt['state'] = 'HELD_ACTUAL_WAITED_ENDING_PENDING_REVIEW'; code = 70
        if code != 0 or HELD or LATCHED:
            failure_usage = resource.getrusage(resource.RUSAGE_SELF)
            receipt['failedOuterSelfRawUsage'] = {n:getattr(failure_usage,n) for n in dir(failure_usage) if n.startswith('ru_')}
            receipt['failedOriginalElapsedNs'] = time.monotonic_ns()-BEGAN
        receipt['terminalReturned'] = code
        final_blob = (json.dumps(receipt,separators=(',', ':'),allow_nan=False)+'\n').encode('utf8')
        require(len(final_blob) <= 65536, '64 KiB final outer cap')
        with paths[2].open('xb') as target:
            os.fchmod(target.fileno(),0o600)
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
