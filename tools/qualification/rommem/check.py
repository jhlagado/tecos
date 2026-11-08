"""Retain finite capture controls with one known child and a complete ending."""
import time
BEGAN = time.monotonic_ns()
import ctypes
import base64
import hashlib
import json
import os
from pathlib import Path
import resource
import re
import signal
import stat
import subprocess
import sys

HERE = Path(__file__).resolve().parent
PLAN = json.loads((HERE / 'check.dat').read_text())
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
        print('ROM814 HELD: ' + reason + '; retaining actual child ownership', file=sys.stderr, flush=True)


def digest(path):
    value = hashlib.sha256()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(131072), b''):
            value.update(block)
    return value.hexdigest()


def members(offer):
    require(HERE.resolve() == HERE and stat.S_IMODE(HERE.lstat().st_mode) == 0o755,
            'canonical0755 source directory')
    require(sorted(p.name for p in HERE.iterdir()) == sorted(offer['sourceTree']),
            'exact eight-file source closure')
    for name in offer['sourceTree']:
        mode = (HERE / name).lstat().st_mode
        require(stat.S_ISREG(mode) and stat.S_IMODE(mode) == 0o644, 'regular0644 maintained source')
    for row in offer['members']:
        path = Path(row['path']); value = path.lstat()
        require(stat.S_ISREG(value.st_mode) and value.st_size == row['bytes'] and
                oct(stat.S_IMODE(value.st_mode)) == row['mode'] and str(path.resolve()) == row['realpath']
                and digest(path) == row['sha256'], 'member mismatch: ' + str(path))



def verify_runtime():
    """Check the fixed host read closure."""
    runtime = PLAN['hostRuntime']
    for key, path in PLAN['hostContextPaths'].items():
        require(Path(path).read_text().strip() == PLAN['hostContext'][key], 'host context changed: ' + key)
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
    return dict(manifestSha256=PLAN['hostRuntimeIdentity']['sha256'], members=len(runtime['members']),
                scopedStdlibFiles=976, sitePackagesExcluded=True, links=len(runtime['symlinks']), absences=len(runtime['absentPaths']))

def latch(number, _frame):
    LATCHED.add(number)


def subreaper():
    require(sys.platform == 'linux' and sys.byteorder == 'little' and ctypes.sizeof(ctypes.c_void_p) == 8 and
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
    # None can indicate a live child.
    # Only ECHILD establishes an empty set.
    raise RuntimeError('pre-existing child accounting before launch: ' + str(ready))


def identity(pid):
    # Inspect only this process's actual
    # WNOWAIT child before consumption.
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
    """Wait once for each actual child.

    Signal authority ends before status
    consumption. Unknown children remain
    held until their actual ending.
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
                    # Suppress Popen finaliser waiting.
                    # No observed status is invented.
                    DIRECT.returncode = 255
                    hold('DIRECT_STATUS_LOST_ECHILD')
                return
            except OSError:
                hold('WAITID_UNKNOWN_OWNERSHIP_RETAINED')
                time.sleep(.01); continue
            if ready is None:
                FINAL_ECHILD = False
                if HELD:
                    # Keep the actual wait obligation.
                    # This ending has no normal price.
                    pass
                time.sleep(.01); continue
            info = identity(ready.si_pid)
            pending = dict(pid=ready.si_pid, identity=info)
            if DIRECT is not None and ready.si_pid == DIRECT.pid:
                DIRECT_SIGNAL_ALLOWED = False; DIRECT_REAP_STARTED = True
        try:
            pid, raw, usage = os.wait4(pending['pid'], 0)
        except InterruptedError:
            continue  # same pending child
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
            # Signal authority was revoked
            # before kernel consumption.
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


CAP = 16 * 1024 * 1024


def bounded(path, limit=CAP):
    value = path.lstat()
    require(stat.S_ISREG(value.st_mode) and stat.S_IMODE(value.st_mode) == 0o600
            and value.st_size <= limit, 'bounded regular0600: ' + str(path))
    return path.read_bytes()


def read_json(path, limit=CAP):
    return json.loads(bounded(path, limit), parse_constant=lambda _: reject_json())


def reject_json():
    raise ValueError('nonfinite JSON value')


ROOT = Path('/workspace/scratch/r814ctl1.wrk')


def outputs(offer):
    """Join every finite observation before SELF."""
    worker = Path(offer['namespaces']['root'])
    require(worker.resolve() == worker and stat.S_IMODE(worker.lstat().st_mode) == 0o700,
            'closed0700 control root')
    require(sorted(p.name for p in worker.iterdir()) == ['result.dat'], 'sole control result')
    path = worker / 'result.dat'
    raw = bounded(path, 262144)
    value = json.loads(raw, parse_constant=lambda _: reject_json())
    require(value['state'] == 'FINITE_SERIALIZER_CONTROL_COMPLETE_REVIEW_REQUIRED'
            and value['complete'] is True and value['runtimeAuthority'] is False
            and value['nativeIntegration'] is False and value['nativeApiCalls'] == 0
            and value['compilerImported'] is False and value['childDenied'] is True
            and value['workerDenied'] is True and 'failure' not in value, 'complete finite non-native report')
    require(value['argv'] == offer['targetArgv'] and value['execArgv'] == offer['targetExecArgv']
            and value['nodeOptions'] == '--max-old-space-size=64', 'exact permission argv and heap')
    require(type(value['pid']) is int and value['pid'] > 0 and type(value['ppid']) is int
            and value['ppid'] > 0 and re.fullmatch('[1-9][0-9]*', value['guard'])
            and int(value['guard']) == value['ppid'], 'actual target and guard identities')
    cases = json.loads((HERE / 'cases.dat').read_bytes())
    specs = cases['savedCases'] + cases['syntheticCases']
    require(len(value['rows']) == 78 and [r['id'] for r in value['rows']] == cases['caseOrder'],
            'all78 ordered rows')
    positives = refusals = 0
    io = dict(open=0, write=0, fsync=0, close=0)
    for spec, row in zip(specs, value['rows']):
        require([r['candidate'] for r in row['attempts']] == ['old', 'proposed'], 'both fresh candidates')
        for attempt in row['attempts']:
            require(attempt['matched'] is True and attempt['initialWritten'] == spec['initialWritten']
                    and attempt['written'] == spec['expectedWritten'] and attempt['io'] == spec['expectedIo']
                    and attempt['postconditions'] == spec.get('expectedPostconditions', {}), 'full predicate and effect joins')
            if spec['expect'] == 'specific_assertion_refusal':
                error = attempt['error']
                require(error['assertion'] is True and error['name'] == 'AssertionError'
                        and error['code'] == 'ERR_ASSERTION' and error['message'].startswith(spec['messageStartsWith'])
                        and isinstance(error['stack'], str) and bool(error['stack']), 'specific actual assertion')
                for key, expected in spec.get('expectedAssertionFields', {}).items():
                    require(error[key] == expected, 'exact assertion fields')
                allowed = spec['allowedRefusalPhase']
                phases = (['put'] if attempt['candidate'] == 'old' else ['serial', 'put']) if allowed == 'old:put; proposed:serial_or_put' else [allowed]
                require(attempt['phase'] in phases, 'exact refusal phase')
                if attempt['phase'] == 'put':
                    oracle = spec['attemptedEncodingOracle']
                    require(attempt['buffer'] == dict(bytes=oracle['bytes'], sha256=oracle['sha256'])
                            and attempt['bytesEqualOracle'] is True, 'complete invalid Buffer before put refusal')
                refusals += 1
            else:
                oracle = spec['oracle']
                require('error' not in attempt and attempt['phase'] == 'put'
                        and attempt['bytesEqualOracle'] is True
                        and attempt['buffer'] == dict(bytes=oracle['bytes'], sha256=oracle['sha256']),
                        'complete positive Buffer oracle')
                positives += 1
            for key in io:
                io[key] += attempt['io'][key]
    expected = dict(cases=78, attempts=156, completeBufferPut=106, specificRefusals=50,
                    io=dict(open=106, write=106, fsync=106, close=106))
    require(positives == 106 and refusals == 50 and io == expected['io']
            and value['counts'] == expected, 'complete finite totals')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        require(os.fstat(fd).st_size == len(raw), 'same complete result size')
        actual = bytearray()
        while True:
            block = os.read(fd, 131072)
            if not block:
                break
            actual.extend(block)
            require(len(actual) <= 262144, 'bounded actual EOF')
        require(bytes(actual) == raw, 'full result EOF and byte identity')
        os.fsync(fd)
    finally:
        os.close(fd)
    fd = os.open(worker, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)
    return dict(resultSha256=hashlib.sha256(raw).hexdigest(), resultBytes=len(raw),
                counts=expected, targetPid=value['pid'], guardPid=value['ppid'])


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
    offer = PLAN
    require(offer['state'] == 'SOURCE_ONLY_UNRUN_NOT_ALLOCATED' and offer['runtimeAuthority'] is False,
            'published inactive source offer')
    allocation_path = Path(sys.argv[1])
    require(str(allocation_path) == offer['namespaces']['allocation'], 'exact allocation path')
    allocation = read_json(allocation_path, 16384)
    require(allocation.get('kind') == 'P5_ROMMEM_CTRL01_ALLOCATION' and allocation.get('runtimeAuthority') is True
            and allocation.get('offerSha256') == digest(HERE / 'check.dat')
            and allocation.get('launcherSha256') == digest(Path(__file__))
            and allocation.get('budget') == offer['budget']
            and allocation.get('sourceCommit') == offer['sourceCommit']
            and allocation.get('casesSha256') == digest(HERE / 'cases.dat'), 'exact root allocation')
    require(isinstance(allocation.get('packetCommit'), str) and re.fullmatch('[0-9a-f]{40}', allocation['packetCommit']), 'real published source identity')
    preflight_path = Path(offer['namespaces']['preflight'])
    require(digest(preflight_path) == allocation['runtimePreflightSha256'], 'original startup observation binding')
    preflight = read_json(preflight_path, 32768)
    require(preflight['kind'] == 'P5_ROMMEM_CTRL01_ROOT_DATA_HOST_PREFLIGHT'
            and preflight['completedBeforePythonLaunch'] is True
            and preflight['originalOuterGuardEnvironmentAbsent'] is True
            and preflight['offerSha256'] == digest(HERE / 'check.dat')
            and preflight['runtimeManifestSha256'] == offer['hostRuntimeIdentity']['sha256']
            and preflight['allMemberBytesModesRealpathsVerified'] is True
            and preflight['allScopedTreeSetsTypesVerified'] is True
            and preflight['allRuntimeLinksAndAbsencesVerified'] is True
            and preflight['savedInputsAndFreshOutputsVerified'] is True
            and preflight['allThirteenNamesInitiallyAbsent'] is True
            and preflight['externalIntervalOriginalEntryRetained'] is True
            and preflight['hostContext'] == offer['hostContext'], 'pre-start runtime/private predicates')
    runtime_before = verify_runtime(); members(offer)
    require(not Path(offer['namespaces']['root']).exists() and not Path(offer['namespaces']['root']).is_symlink(),
            'fresh fixed worker root')
    require(type(preflight['selfPeakBytes']) is int and 0 < preflight['selfPeakBytes'] <= 629145600,
            'sequential original preflight peak')
    input_tree = dict(cases=78, attempts=156, savedRecords=10, compilerImported=False)
    paths = [Path(offer['namespaces'][k]) for k in ('stdout', 'stderr', 'receipt', 'guardLog')]
    require(len(set(paths)) == 4 and not any(p.exists() or p.is_symlink() for p in paths), 'fresh first-result namespace')
    require(all(str(p.parent.resolve()) == '/workspace/scratch' for p in paths), 'capture parents')
    operations = subreaper()
    require(not LATCHED and time.monotonic_ns() - BEGAN < 5000000000, 'prelaunch five-second reserve or signal')
    receipt = dict(state='HELD_INCOMPLETE', allocationSha256=digest(allocation_path),
                   packetCommit=allocation['packetCommit'], offerSha256=digest(HERE / 'check.dat'),
                   casesSha256=digest(HERE / 'cases.dat'), rootPrestartHostSha256=digest(preflight_path),
                   runtimePreflight=runtime_before, inputTree=input_tree, subreaperOperations=operations,
                   argv=offer['innerArgv'], cwd=offer['cwd'], environment=offer['environment'],
                   sampledScope='control subtree only, not the whole actor price', nativeIntegration=False,
                   tdbRepairQualified=False, wholeIntervalRequiresExternalReadback=True)
    code = 70
    try:
        ROOT.mkdir(mode=0o700)
        with paths[0].open('xb') as out, paths[1].open('xb') as err:
            os.fchmod(out.fileno(), 0o600); os.fchmod(err.fileno(), 0o600)
            LAUNCH_STARTED = True
            DIRECT = subprocess.Popen(offer['innerArgv'], cwd=offer['cwd'], env=offer['environment'],
                                      stdin=subprocess.DEVNULL, stdout=out, stderr=err, start_new_session=True, umask=0o077)
            DIRECT_SIGNAL_ALLOWED = True; receipt['outerChildPid'] = DIRECT.pid
            own_all_children()
            out.flush(); err.flush(); os.fsync(out.fileno()); os.fsync(err.fileno())
        receipt['launchThroughCaptureCloseNs'] = time.monotonic_ns() - BEGAN
        require(FINAL_ECHILD and not HELD and not LATCHED and len(WAITS) == 1
                and WAITS[0]['pid'] == DIRECT.pid, 'normal sole waited ending')
        waited = WAITS[0]; code = waited['terminal']; receipt['terminal'] = code
        require(code == 0 and waited['rawStatus'] == 0 and waited['identity']['state'] == 'Z'
                and waited['identity']['cmdlineHex'] == '', 'normal exact raw terminal')
        members(offer); receipt['runtimePostflight'] = verify_runtime()
        require(paths[0].stat().st_size <= 4194304 and paths[1].stat().st_size <= 4194304, 'complete raw stream bounds')
        stdout = paths[0].read_bytes().decode('utf-8'); stderr = paths[1].read_bytes().decode('utf-8')
        markers = [json.loads(line) for line in stdout.splitlines() if line.startswith('{')]
        require(len(markers) == 1, 'sole control summary')
        marker = markers[0]
        require(set(marker) == {'kind', 'pid', 'ppid', 'guard', 'complete', 'cases', 'resultBytes',
                                'resultSha256', 'nativeApiCalls', 'compilerImported'}
                and marker['kind'] == 'ROMMEM_CONTROL' and marker['complete'] is True
                and marker['cases'] == 78 and marker['nativeApiCalls'] == 0
                and marker['compilerImported'] is False and type(marker['pid']) is int and marker['pid'] > 0
                and type(marker['ppid']) is int and marker['ppid'] > 0
                and re.fullmatch('[1-9][0-9]*', marker['guard'])
                and int(marker['guard']) == marker['ppid'] and marker['pid'] != marker['ppid']
                and sum(len(line.encode()) + 1 for line in stdout.splitlines() if line.startswith('{')) <= 512,
                'actual control and guard summary identities')
        guard = bounded(paths[3], 65536)
        guard_rows = [json.loads(line) for line in guard.decode().splitlines()]
        require(len(guard_rows) == 2 and [r['event'] for r in guard_rows] == ['start', 'end']
                and all(r['name'] == 'p5-rommem-ctrl01' and r['limitMB'] == 600 and r['heapMB'] == 64
                        and r['command'] == offer['guardNormalizedCommand'] for r in guard_rows)
                and guard_rows[0]['waitedSeconds'] == 0 and guard_rows[1]['code'] == 0
                and guard_rows[1]['outcome'] == 'exit 0', 'normal guard joins')
        require(marker['pid'] not in (os.getpid(), DIRECT.pid)
                and marker['ppid'] not in (os.getpid(), DIRECT.pid), 'distinct complete normal roles')
        receipt['actualControlPid'] = marker['pid']; receipt['actualGuardPid'] = marker['ppid']
        receipt['captures'] = [dict(path=str(p), bytes=p.stat().st_size, sha256=digest(p)) for p in (paths[0], paths[1], paths[3])]
        receipt['outputRetention'] = outputs(offer)
        observed = receipt['outputRetention']
        require(observed['targetPid'] == marker['pid'] and observed['guardPid'] == marker['ppid']
                and observed['resultBytes'] == marker['resultBytes']
                and observed['resultSha256'] == marker['resultSha256'], 'complete result and actual summary join')
        receipt['stderrPresent'] = bool(stderr)
        for path in (paths[0], paths[1], paths[3], ROOT.parent):
            fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
            try:
                os.fsync(fd)
            finally:
                os.close(fd)
        # All large reads and fsyncs precede O.
        descendant = waited['rusage']['ru_maxrss'] * 1024
        own_usage = resource.getrusage(resource.RUSAGE_SELF); own = own_usage.ru_maxrss * 1024
        price = own + 4 * descendant + 8388608
        require(descendant > 0, 'specific waited descendant maximum')
        receipt['normalWholeActorPrice'] = dict(actorBound=5, launcherSelfRawKiB=own_usage.ru_maxrss,
            launcherSelfPeakBytes=own, outerWaitedPeakBytes=descendant, finalIoReserveBytes=8388608,
            conservativeBytes=price, limitBytes=629145600, formula='O+4*T+8MiB',
            aggregateChildrenIgnored=True, scope='exact normal chain, not simultaneous RSS',
            originalPreflightPeakBytes=preflight['selfPeakBytes'],
            sequentialWholePeakBoundBytes=max(price, preflight['selfPeakBytes']))
        require(price <= 629145600 and not LATCHED and time.monotonic_ns() - BEGAN < 118000000000, 'whole price/deadline held')
        receipt['state'] = 'ROMMEM_CONTROLS_COMPLETE_PENDING_INDEPENDENT_REVIEW'
    except BaseException as error:
        hold(type(error).__name__ + ': ' + str(error)); code = 70
        print('HELD: ' + str(error), file=sys.stderr, flush=True)
    finally:
        if LAUNCH_STARTED and not FINAL_ECHILD:
            hold('EXCEPTIONAL_OWNERSHIP_DRAIN'); own_all_children()
        receipt.update(waits=WAITS, finalECHILD=FINAL_ECHILD, signals=sorted(LATCHED), held=HELD,
                       originalPartialArtifactsRetainedAt=str(ROOT), processExtinctionClaimed=False,
                       resourceReleaseAccepted=False, elapsedBeforeReceiptWriteNs=time.monotonic_ns() - BEGAN)
        if HELD or LATCHED:
            receipt['state'] = 'HELD_ACTUAL_WAITED_ENDING_PENDING_REVIEW'; code = 70
        receipt['terminalReturned'] = code
        blob = (json.dumps(receipt, separators=(',', ':'), allow_nan=False) + '\n').encode()
        require(len(blob) <= 65536, '64KiB final outer record')
        fd = os.open(paths[2], os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, 'wb') as target:
            os.fchmod(target.fileno(), 0o600)
            target.write(blob); target.flush(); os.fsync(target.fileno())
        fd = os.open(paths[2].parent, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
        after = time.monotonic_ns() - BEGAN
        if LATCHED or after >= 118000000000:
            hold('FINALISATION_DEADLINE_OR_INTERRUPTION'); code = 70
        print(json.dumps(dict(state='OUTER_RECEIPT_FSYNCED', terminal=code,
                              elapsedThroughReceiptFsyncNs=after, under120Seconds=after < 120000000000)), flush=True)
        if LATCHED or time.monotonic_ns() - BEGAN >= 118000000000:
            code = 70
        signal.setitimer(signal.ITIMER_REAL, 0)
    return code if code >= 0 else 128 - code


if __name__ == '__main__':
    try:
        result = main()
    except BaseException:
        if LAUNCH_STARTED and not FINAL_ECHILD:
            hold('TOPLEVEL_EXCEPTION_OWNERSHIP_DRAIN'); own_all_children()
        raise
    else:
        sys.exit(result)
