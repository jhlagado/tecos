"""Close each actual family before the next input."""
import time
BEGAN = time.monotonic_ns()
import ctypes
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
PLAN = None
AUTHORITY_FRAMES = {}
ROOT = Path('/workspace/scratch/r814iso1.wrk')
LATCHED = set()
HELD = []
DIRECT = None
SIGNAL_ALLOWED = False
CONSUMING = False
CLOSED = True
LEDGER = None
LEDGER_BYTES = 0
FAMILY_BYTES = 0
EXTERNAL_DEADLINE = None


def require(condition, message):
    if not condition:
        raise ValueError(message)


def hold(reason):
    if reason not in HELD and len(HELD) < 32:
        HELD.append(reason)
        print('ROMISO HELD: ' + reason, file=sys.stderr, flush=True)


def latch(number, _frame):
    LATCHED.add(number)


def tick():
    return time.clock_gettime_ns(time.CLOCK_BOOTTIME)


def deadline():
    require(not HELD and not LATCHED, 'held or interrupted')
    require(time.monotonic_ns() - BEGAN < 118000000000, 'original outer deadline')
    require(EXTERNAL_DEADLINE is not None and tick() < EXTERNAL_DEADLINE,
            'original external deadline')


def digest(path):
    value = hashlib.sha256()
    with Path(path).open('rb') as source:
        for block in iter(lambda: source.read(131072), b''):
            value.update(block)
    return value.hexdigest()


# Bind the rules before parsing them.
# Recheck the same file identity later.
def authority_bytes(path, maximum, expected=None, retain=True):
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and
            0 <= before.st_size <= maximum and path.resolve() == path, 'plain bounded authority')
    identity = lambda v: [str(getattr(v, k)) for k in
        ('st_dev', 'st_ino', 'st_size', 'st_mode', 'st_nlink', 'st_mtime_ns', 'st_ctime_ns')]
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    h = hashlib.sha256(); count = 0; chunks = []
    try:
        require(identity(os.fstat(fd)) == identity(before), 'authority open identity')
        while True:
            block = os.read(fd, 65536)
            if not block: break
            count += len(block); require(count <= maximum, 'authority EOF cap'); h.update(block)
            if retain: chunks.append(block)
        after = os.fstat(fd); named = path.lstat()
        require(count == before.st_size and identity(after) == identity(before) == identity(named) and
                path.resolve() == path, 'stable complete authority EOF')
    finally:
        os.close(fd)
    frame = dict(path=str(path), realpath=str(path), bytes=count, mode=oct(stat.S_IMODE(before.st_mode)),
                 sha256=h.hexdigest(), identity=identity(before))
    expected = expected or {}
    require(frame['mode'] == expected.get('mode', '0o600'), 'authority mode')
    for key in ('realpath', 'bytes', 'mode', 'sha256', 'identity'):
        if key in expected: require(frame[key] == expected[key], 'authority binding: ' + key)
    return (b''.join(chunks) if retain else None), frame


def recheck_authorities():
    for path, frame in AUTHORITY_FRAMES.items():
        authority_bytes(Path(path), frame['bytes'], frame, retain=False)


def authority_json(path, maximum, expected=None):
    raw, frame = authority_bytes(path, maximum, expected)
    value = json.loads(raw, parse_constant=lambda _: require(False, 'nonfinite authority'))
    AUTHORITY_FRAMES[str(path)] = frame
    return value


def write_all(fd, raw):
    offset = 0
    while offset < len(raw):
        count = os.write(fd, raw[offset:])
        require(count > 0, 'complete positive write')
        offset += count


def blob(value):
    return (json.dumps(value, separators=(',', ':'), allow_nan=False) + '\n').encode()


def create(path):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    try:
        os.fchmod(fd, 0o600)
    except BaseException:
        os.close(fd)
        raise
    return fd


def fsync_dir(path):
    fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def read_owned(path, cap, retain=True):
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    value = hashlib.sha256(); total = 0; raw = bytearray()
    try:
        before = os.fstat(fd)
        require(stat.S_ISREG(before.st_mode) and stat.S_IMODE(before.st_mode) == 0o600
                and before.st_size <= cap, 'bounded0600 retained file')
        while True:
            block = os.read(fd, 131072)
            if not block:
                break
            total += len(block); require(total <= cap, 'complete EOF cap')
            value.update(block)
            if retain:
                raw.extend(block)
        after = os.fstat(fd)
        require(total == before.st_size == after.st_size and
                (before.st_dev, before.st_ino) == (after.st_dev, after.st_ino), 'stable actual EOF')
        os.fsync(fd)
    finally:
        os.close(fd)
    return dict(path=str(path), bytes=total, sha256=value.hexdigest(), mode='0o600'), bytes(raw)


def read_json(path, cap):
    _, raw = read_owned(path, cap)
    return json.loads(raw, parse_constant=lambda _: require(False, 'nonfinite JSON'))


def check_row(row):
    path = Path(row['path']); value = path.lstat()
    require(stat.S_ISREG(value.st_mode) and value.st_size == row['bytes']
            and oct(stat.S_IMODE(value.st_mode)) == row['mode']
            and str(path.resolve()) == row['realpath'] and digest(path) == row['sha256'],
            'input member mismatch: ' + str(path))


def members():
    require(HERE.resolve() == HERE and stat.S_IMODE(HERE.lstat().st_mode) == 0o755,
            'canonical0755 source root')
    root_names = ['cases.dat', 'launch.py', 'offer.dat', 'ops', 'readme.md', 'tail.md', 'worker.mjs']
    require(sorted(p.name for p in HERE.iterdir()) == PLAN['sourceTree'] == root_names,
            'exact source root')
    ops = HERE / 'ops'; info = ops.lstat()
    require(ops.resolve() == ops and stat.S_ISDIR(info.st_mode) and stat.S_IMODE(info.st_mode) == 0o755,
            'plain0755 operator source')
    leaves = ['close.py', 'pref.py', 'run.js']
    require(sorted(p.name for p in ops.iterdir()) == PLAN['sourceOpsTree'] == leaves,
            'exact operator source tree')
    maintained = {str(HERE / n) for n in root_names if n not in ('ops', 'offer.dat')}
    maintained.update(str(ops / n) for n in leaves)
    require(maintained <= {r['path'] for r in PLAN['members']}, 'all eight nonrecursive source hashes')
    recheck_authorities()
    for row in PLAN['members']:
        check_row(row)
    for row in PLAN['historical18']:
        check_row(row)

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


def empty_children():
    try:
        ready = os.waitid(os.P_ALL, 0, os.WEXITED | os.WNOHANG | os.WNOWAIT)
    except ChildProcessError:
        return True
    raise RuntimeError('child set not empty: ' + str(ready))


def ledger(value):
    global LEDGER_BYTES, FAMILY_BYTES
    raw = blob(value)
    require(len(raw) + FAMILY_BYTES <= 12288 and LEDGER_BYTES + len(raw) <= 2097152,
            'intent plus ending ledger cap')
    write_all(LEDGER, raw); os.fsync(LEDGER)
    LEDGER_BYTES += len(raw); FAMILY_BYTES += len(raw)


def drain():
    # A latch records signals only. Numeric
    # authority ends before any wait4.
    global SIGNAL_ALLOWED, CONSUMING, CLOSED
    waits = []; pending = None; forwarded = False
    while True:
        expired = time.monotonic_ns() - BEGAN >= 118000000000
        expired = expired or (EXTERNAL_DEADLINE is not None and tick() >= EXTERNAL_DEADLINE)
        if expired:
            hold('ORIGINAL_DEADLINE_REAP_ONLY')
        if LATCHED:
            hold('SIGNAL_REAP_ONLY')
        if (HELD or LATCHED) and SIGNAL_ALLOWED and not CONSUMING and not forwarded:
            try:
                os.kill(DIRECT.pid, signal.SIGTERM)
            except ProcessLookupError:
                hold('DIRECT_SIGNAL_NOT_DELIVERED')
            forwarded = True
        if pending is None:
            try:
                ready = os.waitid(os.P_ALL, 0, os.WEXITED | os.WNOHANG | os.WNOWAIT)
            except InterruptedError:
                continue
            except ChildProcessError:
                SIGNAL_ALLOWED = False; CONSUMING = True; CLOSED = True
                if DIRECT is not None and DIRECT.returncode is None:
                    DIRECT.returncode = 255
                    hold('DIRECT_STATUS_LOST_ECHILD')
                return waits
            except OSError:
                SIGNAL_ALLOWED = False
                hold('WAITID_UNKNOWN_ANCHOR_REAP_ONLY')
                time.sleep(.01); continue
            if ready is None:
                time.sleep(.01); continue
            pending = dict(pid=ready.si_pid, identity=identity(ready.si_pid))
            # Revoke before every consuming
            # wait, even for an extra child.
            SIGNAL_ALLOWED = False; CONSUMING = True
        try:
            pid, raw, usage = os.wait4(pending['pid'], 0)
        except InterruptedError:
            continue
        except ChildProcessError:
            if pending['pid'] == DIRECT.pid:
                DIRECT.returncode = 255
            hold('PENDING_STATUS_LOST'); pending = None; continue
        except OSError:
            hold('WAIT4_UNKNOWN_REAP_ONLY'); time.sleep(.01); continue
        row = dict(pid=pid, rawStatus=raw, terminal=os.waitstatus_to_exitcode(raw),
                   identity=pending['identity'], rusage={name: getattr(usage, name)
                   for name in dir(usage) if name.startswith('ru_')})
        if pid == DIRECT.pid:
            DIRECT.returncode = row['terminal']
        else:
            hold('UNEXPECTED_ADOPTED_CHILD_WAITED')
        if pid != pending['pid'] or not pending['identity'].get('available'):
            hold('OWNED_IDENTITY_UNCONFIRMED')
        if len(waits) < 32:
            waits.append(row)
        else:
            hold('UNEXPECTED_WAIT_OVERFLOW')
        pending = None


def normal_wait(waits):
    require(CLOSED and not HELD and not LATCHED and len(waits) == 1,
            'one normal family ending')
    row = waits[0]; who = row['identity']
    require(row['pid'] == DIRECT.pid and row['rawStatus'] == 0 and row['terminal'] == 0
            and DIRECT.returncode == 0 and who['state'] == 'Z' and who['ppid'] == os.getpid()
            and who['pgid'] == DIRECT.pid and who['session'] == DIRECT.pid
            and who['birthTick'] > 0 and who['cmdlineHex'] == '', 'owned exact raw0 zombie')
    require(type(row['rusage']['ru_maxrss']) is int and row['rusage']['ru_maxrss'] > 0,
            'specific positive wait peak')
    return row


def argv_for(entry, duration):
    node = PLAN['node']; directory = ROOT / ('l' + str(entry['ordinal']).zfill(6))
    flags = ['--permission', '--allow-fs-read=' + str(HERE),
             '--allow-fs-read=' + PLAN['canonical']['path'], '--allow-fs-read=' + node]
    flags += ['--allow-fs-read=' + row['path'] for row in PLAN['savedInputs']]
    flags += ['--allow-fs-write=' + str(directory)]
    target = [node] + flags + [str(HERE / 'worker.mjs'), str(HERE / 'cases.dat'), str(entry['ordinal'])]
    name = 'p5-romiso-' + str(entry['ordinal']).zfill(6)
    args = [PLAN['timeout'], '--signal=TERM', '--kill-after=1s', duration, node,
            PLAN['guard'], '--limit', '600', '--heap', '64', '--wait', '0',
            '--lock', PLAN['lock'], '--log', str(directory / 'guard.dat'),
            '--name', name, '--'] + target
    return args, target, flags, name


def semantic(spec, candidate, attempt):
    require(attempt['candidate'] == candidate and attempt['matched'] is True
            and attempt['initialWritten'] == spec['initialWritten']
            and attempt['written'] == spec['expectedWritten']
            and attempt['io'] == spec['expectedIo']
            and attempt['postconditions'] == spec.get('expectedPostconditions', {}),
            'complete effect predicates')
    if spec['expect'] == 'specific_assertion_refusal':
        error = attempt['error']
        require(error['assertion'] is True and error['name'] == 'AssertionError'
                and error['code'] == spec['assertionCode']
                and error['message'].startswith(spec['messageStartsWith'])
                and isinstance(error['stack'], str) and bool(error['stack']), 'specific assertion')
        for key, expected in spec.get('expectedAssertionFields', {}).items():
            require(error[key] == expected, 'selected assertion field')
        allowed = spec['allowedRefusalPhase']
        phases = (['put'] if candidate == 'old' else ['serial', 'put']) if allowed == 'old:put; proposed:serial_or_put' else [allowed]
        require(attempt['phase'] in phases, 'specific refusal phase')
        if attempt['phase'] == 'put':
            oracle = spec['attemptedEncodingOracle']
            require(attempt['buffer'] == dict(bytes=oracle['bytes'], sha256=oracle['sha256'])
                    and attempt['bytesEqualOracle'] is True, 'whole refused Buffer')
        return False
    oracle = spec['oracle']
    require('error' not in attempt and attempt['phase'] == 'put'
            and attempt['bytesEqualOracle'] is True
            and attempt['buffer'] == dict(bytes=oracle['bytes'], sha256=oracle['sha256']),
            'whole positive Buffer')
    return True


def extract_summary(path):
    # Retain raw streams on disk. Only the
    # bounded marker is decoded here.
    found = []; current = bytearray(); total = 0
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW)
    try:
        while True:
            data = os.read(fd, 131072)
            if not data:
                break
            for byte in data:
                if byte == 10:
                    if current.startswith(b'{'):
                        require(len(current) + 1 <= 512, 'summary512')
                        found.append(json.loads(current))
                        require(len(found) == 1, 'sole marker')
                    current.clear()
                else:
                    if len(current) < 513:
                        current.append(byte)
                    elif current.startswith(b'{'):
                        raise ValueError('summary overflow')
                total += 1
                require(total <= 4194304, 'complete stdout cap')
        require(not current, 'stdout final LF')
    finally:
        os.close(fd)
    require(len(found) == 1, 'one actual summary')
    return found[0]


def phase(entry, target, flags, name, spec):
    directory = ROOT / ('l' + str(entry['ordinal']).zfill(6))
    require(sorted(p.name for p in directory.iterdir()) == ['err.dat', 'guard.dat', 'out.dat', 'phase.dat'],
            'exact four phase files')
    report = read_json(directory / 'phase.dat', 262144)
    require(report['state'] == 'ONE_ATTEMPT_OBSERVED_INCOMPLETE_CONTROL'
            and report['complete'] is False and report['runtimeAuthority'] is False
            and report['nativeIntegration'] is False and report['nativeApiCalls'] == 0
            and report['compilerImported'] is False and report['childDenied'] is True
            and report['workerDenied'] is True and 'failure' not in report, 'incomplete individual leaf')
    require(report['ordinal'] == entry['ordinal'] and report['id'] == entry['id']
            and report['candidate'] == entry['candidate'] and report['argv'] == target
            and report['execArgv'] == flags and report['cwd'] == PLAN['cwd']
            and report['nodeOptions'] == '--max-old-space-size=64'
            and report['environment'] == dict(PLAN['environment'], ORIGO_GUARD=str(report['ppid']),
                                               NODE_OPTIONS='--max-old-space-size=64')
            and report['mapSha256'] == digest(HERE / 'cases.dat')
            and report['canonicalSha256'] == PLAN['canonical']['sha256'], 'leaf source/command joins')
    require(type(report['pid']) is int and type(report['ppid']) is int
            and report['pid'] > 0 and report['ppid'] > 0
            and re.fullmatch('[1-9][0-9]*', report['guard'])
            and int(report['guard']) == report['ppid']
            and len({os.getpid(), DIRECT.pid, report['pid'], report['ppid']}) == 4,
            'actual distinct role identities')
    summary = extract_summary(directory / 'out.dat')
    row, _ = read_owned(directory / 'phase.dat', 262144, False)
    require(summary == dict(kind='ROMISO_ATTEMPT', ordinal=entry['ordinal'], pid=report['pid'],
            ppid=report['ppid'], guard=report['guard'], resultBytes=row['bytes'],
            resultSha256=row['sha256'], matched=True, nativeApiCalls=0, compilerImported=False),
            'actual marker/full report join')
    _, raw = read_owned(directory / 'guard.dat', 65536)
    guards = [json.loads(line) for line in raw.splitlines()]
    normal = ' '.join(re.sub(r'[^\s=:]*/', '', arg) for arg in target)
    require(len(guards) == 2 and [r['event'] for r in guards] == ['start', 'end']
            and all(r['name'] == name and r['limitMB'] == 600 and r['heapMB'] == 64
                    and r['command'] == normal for r in guards)
            and guards[0]['waitedSeconds'] == 0 and guards[1]['code'] == 0
            and guards[1]['outcome'] == 'exit 0', 'normal guard ending')
    positive = semantic(spec, entry['candidate'], report['observation'])
    for name, cap in [('out.dat', 4194304), ('err.dat', 4194304), ('guard.dat', 65536), ('phase.dat', 262144)]:
        read_owned(directory / name, cap, False)
    fsync_dir(directory)
    return report['observation'], positive


def expected_map():
    map_path = HERE / 'cases.dat'
    declared = [r for r in PLAN['members'] if r['path'] == str(map_path)]
    require(len(declared) == 1, 'sole canonical map source row')
    source = authority_json(map_path, 65536, declared[0])
    require(source['canonical'] == PLAN['canonical'], 'canonical checking authority')
    cases = authority_json(Path(source['canonical']['path']), 65536, source['canonical'])
    specs = cases['savedCases'] + cases['syntheticCases']
    require(len(specs) == 78 and [r['id'] for r in specs] == cases['caseOrder']
            and cases['candidateOrder'] == ['old', 'proposed'], 'canonical order')
    expected = []
    for k, spec in enumerate(specs):
        for candidate in ['old', 'proposed']:
            expected.append(dict(ordinal=len(expected) + 1, caseIndex=k, id=spec['id'], candidate=candidate,
                collection='savedCases' if k < 10 else 'syntheticCases', index=k if k < 10 else k - 10))
    require(source['phases'] == expected and source['canonical'] == PLAN['canonical'], 'all156 exact map')
    return expected, specs


def final_audit():
    # audit.dat excludes its own hash. Its
    # final identity is in the receipt.
    expected_dirs = ['l' + str(n).zfill(6) for n in range(1, 157)]
    require(sorted(p.name for p in ROOT.iterdir()) == sorted(expected_dirs + ['result.dat', 'wait.dat']),
            'complete worker tree before audit')
    fd = create(ROOT / 'audit.dat'); length = 0; count = 0
    try:
        for name in expected_dirs:
            directory = ROOT / name
            require(stat.S_ISDIR(directory.lstat().st_mode) and directory.resolve() == directory
                    and stat.S_IMODE(directory.lstat().st_mode) == 0o700, 'plain0700 phase directory')
            require(sorted(p.name for p in directory.iterdir()) == ['err.dat', 'guard.dat', 'out.dat', 'phase.dat'],
                    'four retained files')
            for leaf, cap in [('out.dat', 4194304), ('err.dat', 4194304), ('guard.dat', 65536), ('phase.dat', 262144)]:
                row, _ = read_owned(directory / leaf, cap, False); raw = blob(row)
                length += len(raw); require(length <= 2097152, 'full audit bound')
                write_all(fd, raw); count += 1
            fsync_dir(directory); deadline()
        for leaf, cap in [('wait.dat', 2097152), ('result.dat', 262144)]:
            row, _ = read_owned(ROOT / leaf, cap, False); raw = blob(row)
            length += len(raw); require(length <= 2097152, 'full audit bound')
            write_all(fd, raw); count += 1
        os.fsync(fd)
    finally:
        os.close(fd)
    fsync_dir(ROOT)
    audit, _ = read_owned(ROOT / 'audit.dat', 2097152, False)
    require(count == 626, '626 nonrecursive audit rows plus audit itself')
    return dict(audit=audit, auditedFiles=count, regularFiles=627, directories=157,
                auditSelfExcluded=True)

def main():
    global DIRECT, SIGNAL_ALLOWED, CONSUMING, CLOSED, LEDGER, FAMILY_BYTES, EXTERNAL_DEADLINE, PLAN
    require(len(sys.argv) == 2 and sys.argv[1] == '/workspace/scratch/r814iso1.alc'
            and 'ORIGO_GUARD' not in os.environ, 'exact external surface')
    allocation = authority_json(Path(sys.argv[1]), 16384)
    PLAN = authority_json(HERE / 'offer.dat', 2097152,
        dict(sha256=allocation['offerSha256'], mode='0o644'))
    require(sys.argv[1] == PLAN['names']['alc'], 'fixed allocation path')
    os.umask(0o077)
    signal.signal(signal.SIGCHLD, signal.SIG_DFL)
    for number in (signal.SIGALRM, signal.SIGTERM, signal.SIGHUP, signal.SIGINT):
        signal.signal(number, latch)
    require(PLAN['runtimeAuthority'] is False and PLAN['commandReady'] is True,
            'reviewed source readiness without runtime authority')
    require(allocation['runtimeAuthority'] is True and allocation['offerSha256'] == digest(HERE / 'offer.dat')
            and allocation['launcherSha256'] == digest(Path(__file__))
            and allocation['budget'] == PLAN['budget']
            and re.fullmatch('[0-9a-f]{40}', allocation['packetCommit'])
            and allocation['sourceAdmissionAccepted'] is True
            and allocation['combinedCommandAccepted'] is True, 'separate exact root authority')
    require(allocation['externalRecipes'] == PLAN['externalRecipes']
            and all(row is not None for row in PLAN['externalRecipes'].values()), 'sealed root recipes')
    for row in PLAN['externalRecipes'].values():
        check_row(row)
    require(digest(PLAN['names']['pre']) == allocation['preflightSha256'], 'original preflight hash')
    pre = authority_json(Path(PLAN['names']['pre']), 32768,
                         dict(sha256=allocation['preflightSha256']))
    require(pre['kind'] == 'ROMISO_ORIGINAL_PREFLIGHT_COMPLETE' and pre['complete'] is True
            and pre['offerSha256'] == digest(HERE / 'offer.dat')
            and pre['hostContext'] == PLAN['hostContext']
            and pre['membersVerified'] == len(PLAN['members'])
            and pre['freshNames'] == PLAN['allNames']
            and pre['runtimeTreeSetsVerified'] is True
            and pre['allocationProjectionSha256'] == allocation['rootProjectionSha256'], 'complete original preflight')
    obs_path = Path(PLAN['names']['obs'])
    _, obs_frame = authority_bytes(obs_path, 2097152, dict(sha256=pre['observationSha256']), retain=False)
    AUTHORITY_FRAMES[str(obs_path)] = obs_frame
    require(type(pre['externalDeadlineBootNs']) is int and type(pre['selfPeakBytes']) is int
            and 0 < pre['selfPeakBytes'] <= 629145600, 'original clock/price samples')
    EXTERNAL_DEADLINE = pre['externalDeadlineBootNs']
    remaining = min(118 - (time.monotonic_ns() - BEGAN) / 1e9, (EXTERNAL_DEADLINE - tick()) / 1e9)
    require(remaining > 0, 'original deadline before arming')
    signal.setitimer(signal.ITIMER_REAL, remaining)
    deadline(); members(); runtime_before = verify_runtime()
    entries, specs = expected_map()
    require(not ROOT.exists() and not ROOT.is_symlink(), 'fresh worker root')
    for key in ('met', 'cls', 'hst', 'tgz', 'idx'):
        require(not Path(PLAN['names'][key]).exists() and not Path(PLAN['names'][key]).is_symlink(), 'fresh external ending')
    operations = subreaper()
    require(time.monotonic_ns() - BEGAN < 5000000000, 'original five-second setup')
    receipt = dict(state='HELD_INCOMPLETE', runtimeAuthority=False, acceptance=False,
                   allocationSha256=digest(sys.argv[1]), packetCommit=allocation['packetCommit'],
                   offerSha256=digest(HERE / 'offer.dat'), subreaperOperations=operations,
                   externalStartEpochNs=pre['externalStartEpochNs'], externalDeadlineBootNs=EXTERNAL_DEADLINE,
                   originalPreflightSha256=digest(PLAN['names']['pre']), runtimeBefore=runtime_before,
                   nativeApiCalls=0, compilerImported=False, crossCaseSameProcess=False)
    code = 70; count = 0; positive = 0; refused = 0; maximum = 0; max_ordinal = None
    pair = []; aggregate = None; aggregate_bytes = 0; waits = []
    try:
        ROOT.mkdir(mode=0o700)
        LEDGER = create(ROOT / 'wait.dat'); aggregate = create(ROOT / 'result.dat')
        prefix = b'{"rows":['; write_all(aggregate, prefix); aggregate_bytes += len(prefix)
        for entry in entries:
            deadline(); recheck_authorities(); empty_children(); require(CLOSED, 'closed predecessor')
            directory = ROOT / ('l' + str(entry['ordinal']).zfill(6))
            require(not directory.exists() and not directory.is_symlink(), 'fresh leaf directory')
            directory.mkdir(mode=0o700)
            FAMILY_BYTES = 0
            outer_left = 118000000000 - (time.monotonic_ns() - BEGAN)
            external_left = EXTERNAL_DEADLINE - tick()
            micros = min(112000000, (min(outer_left, external_left) - 3000000000) // 1000)
            require(micros >= 1, 'positive shortened timeout')
            duration = str(micros // 1000000) + '.' + str(micros % 1000000).zfill(6) + 's'
            args, target, flags, name = argv_for(entry, duration)
            intent = dict(event='intent', ordinal=entry['ordinal'], id=entry['id'], candidate=entry['candidate'],
                          argv=args, environment=PLAN['environment'], cwd=PLAN['cwd'],
                          monotonicNs=time.monotonic_ns(), bootNs=tick(), timeoutMicroseconds=micros)
            ledger(intent); deadline(); empty_children()
            out_fd = err_fd = None
            try:
                out_fd = create(directory / 'out.dat'); err_fd = create(directory / 'err.dat')
                # No child exists until Popen succeeds.
                DIRECT = None; SIGNAL_ALLOWED = False; CONSUMING = False
                deadline()
                DIRECT = subprocess.Popen(args, cwd=PLAN['cwd'], env=PLAN['environment'],
                    stdin=subprocess.DEVNULL, stdout=out_fd, stderr=err_fd,
                    start_new_session=True, umask=0o077)
                CLOSED = False; SIGNAL_ALLOWED = True
                waits = drain()
                ledger(dict(event='ending', ordinal=entry['ordinal'], directPid=DIRECT.pid,
                    waits=waits, finalECHILD=CLOSED, held=HELD, signals=sorted(LATCHED),
                    bootNs=tick(), monotonicNs=time.monotonic_ns()))
                row = normal_wait(waits)
            finally:
                if DIRECT is not None and not CLOSED:
                    hold('EXCEPTIONAL_DRAIN'); waits = drain()
                original_error = sys.exc_info()[1]; close_errors = []
                for fd in (out_fd, err_fd):
                    if fd is None: continue
                    try: os.fsync(fd)
                    except BaseException as error: close_errors.append(type(error).__name__ + ': ' + str(error))
                    try: os.close(fd)
                    except BaseException as error: close_errors.append(type(error).__name__ + ': ' + str(error))
                if close_errors:
                    hold('CAPTURE_DESCRIPTOR_DURABILITY ' + repr(close_errors))
                    if original_error is None: raise OSError(repr(close_errors))
            deadline()
            observation, was_positive = phase(entry, target, flags, name, specs[entry['caseIndex']])
            for source in PLAN['members']:
                if str(HERE) + '/' in source['path']:
                    check_row(source)
            recheck_authorities(); empty_children(); deadline()
            positive += int(was_positive); refused += int(not was_positive); count += 1
            pair.append(observation)
            if entry['candidate'] == 'proposed':
                require(len(pair) == 2, 'one current candidate pair')
                row_blob = json.dumps(dict(id=entry['id'], attempts=pair), separators=(',', ':'), allow_nan=False).encode()
                raw = (b',' if entry['caseIndex'] else b'') + row_blob
                require(aggregate_bytes + len(raw) <= 262144, 'complete aggregate running cap')
                write_all(aggregate, raw); aggregate_bytes += len(raw); pair = []
            peak = row['rusage']['ru_maxrss'] * 1024
            if peak > maximum:
                maximum = peak; max_ordinal = entry['ordinal']
            own = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss * 1024
            require(own + 4 * maximum + 8388608 <= 629145600, 'running whole-price excess')
            fsync_dir(directory); deadline()
        require(count == 156 and positive == 106 and refused == 50 and not pair, 'all156 outcomes')
        suffix = b'],' + blob(dict(state='ROMISO_ALL_COMPARISONS_PENDING_REVIEW', complete=True,
            runtimeAuthority=False, acceptance=False, cases=78, attempts=count,
            completeBufferPut=positive, specificRefusals=refused, crossCaseSameProcess=False))[1:]
        require(aggregate_bytes + len(suffix) <= 262144, 'complete aggregate final cap')
        write_all(aggregate, suffix); os.fsync(aggregate); os.close(aggregate); aggregate = None
        os.fsync(LEDGER); os.close(LEDGER); LEDGER = None
        value = read_json(ROOT / 'result.dat', 262144)
        require(value['complete'] is True and len(value['rows']) == 78, 'full aggregate readback')
        for spec, row in zip(specs, value['rows']):
            require(row['id'] == spec['id'] and len(row['attempts']) == 2, 'all aggregate cases')
            for candidate, attempt in zip(['old', 'proposed'], row['attempts']):
                semantic(spec, candidate, attempt)
        del value
        receipt['retention'] = final_audit()
        members(); receipt['runtimePostflight'] = verify_runtime(); empty_children(); deadline()
        for key in ('out', 'err'):
            read_owned(Path(PLAN['names'][key]), 4194304, False)
        fsync_dir(ROOT); fsync_dir(ROOT.parent)
        own = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss * 1024
        price = own + 4 * maximum + 8388608
        receipt['price'] = dict(formula='O+4*max(T_i)+8MiB', outerSelfBytes=own,
            maximumSpecificWaitBytes=maximum, maximumOrdinal=max_ordinal,
            conservativeBytes=price, finalReserveBytes=8388608, limitBytes=629145600,
            actorBound=5, normalFamilies=156, originalPreflightSelfBytes=pre['selfPeakBytes'],
            sequentialBoundBytes=max(price, pre['selfPeakBytes']))
        require(max(price, pre['selfPeakBytes']) <= 629145600, 'final whole-price excess')
        deadline(); code = 0; receipt['state'] = 'ROMISO_COMPLETE_PENDING_INDEPENDENT_REVIEW'
    except BaseException as error:
        hold(type(error).__name__ + ': ' + str(error)); code = 70
    finally:
        if DIRECT is not None and not CLOSED:
            hold('FINAL_DRAIN'); waits = drain()
        for name, fd in (('aggregate', aggregate), ('ledger', LEDGER)):
            if fd is None: continue
            try: os.fsync(fd)
            except BaseException as error:
                hold(name + ' FSYNC ' + type(error).__name__ + ': ' + str(error))
            try: os.close(fd)
            except BaseException as error:
                hold(name + ' CLOSE ' + type(error).__name__ + ': ' + str(error))
        receipt.update(completedAttempts=count, completeBufferPut=positive, specificRefusals=refused,
            held=HELD, signals=sorted(LATCHED), finalECHILD=CLOSED,
            lastActualWaits=waits if HELD else [], originalPartialsRetained=True,
            resourceReleaseAccepted=False, processExtinctionClaimed=False,
            elapsedBeforeReceiptNs=time.monotonic_ns() - BEGAN, bootBeforeReceiptNs=tick())
        if HELD or LATCHED:
            code = 70
        receipt['terminalReturned'] = code
        raw = blob(receipt); require(len(raw) <= 65536, 'bounded final receipt')
        fd = create(PLAN['names']['met'])
        try:
            write_all(fd, raw); os.fsync(fd)
        finally:
            os.close(fd)
        fsync_dir(ROOT.parent)
        elapsed = time.monotonic_ns() - BEGAN
        if LATCHED or elapsed >= 118000000000 or tick() >= EXTERNAL_DEADLINE:
            code = 70
        print(json.dumps(dict(state='ROMISO_RECEIPT_FSYNCED', terminal=code,
            elapsedThroughReceiptFsyncNs=elapsed, bootThroughReceiptFsyncNs=tick())), flush=True)
        if LATCHED or time.monotonic_ns() - BEGAN >= 118000000000 or tick() >= EXTERNAL_DEADLINE:
            code = 70
        signal.setitimer(signal.ITIMER_REAL, 0)
    return code


if __name__ == '__main__':
    try:
        status = main()
    except BaseException:
        if DIRECT is not None and not CLOSED:
            hold('TOPLEVEL_DRAIN'); drain()
        raise
    sys.exit(status)
