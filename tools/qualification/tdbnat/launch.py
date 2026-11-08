"""TDB four-call current native build.
The outer owns every actual child.
"""
import time
BEGAN = time.monotonic_ns()
import ctypes
import hashlib
import json
import re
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
        print('TDB native HELD: ' + reason + '; retaining actual child ownership', file=sys.stderr, flush=True)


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


def read_sym(raw):
    require(raw.endswith(b'\r\n\x1a') and raw.count(b'\x1a') == 1, 'raw SYM framing')
    rows = []
    for line in raw[:-3].split(b'\r\n'):
        match = re.fullmatch(rb'([0-9A-F]{4}) ([A-Z_][A-Z0-9_]*)', line)
        require(match is not None, 'complete raw global row')
        rows.append(dict(name=match[2].decode(), value=int(match[1],16)))
    require(len({row['name'] for row in rows}) == len(rows), 'unique raw global names')
    return rows


def output_tree(offer, allocation, guard_rows):
    prepared = prepared_tree(offer, allocation, False)
    spec = json.loads((HERE/'inputs.dat').read_text())
    root = Path(offer['work'])
    require(root.resolve() == root and stat.S_ISDIR(root.lstat().st_mode) and stat.S_IMODE(root.stat().st_mode) == 0o700, 'private native output')
    expected = {}; expected_dirs = {'b0','b1','br','load'}
    artifact_caps = {'image.bin':16384,'image.lst':2097152,'image.sym':65536,'image.d8':4194304,
                     'raw.dat':33554432,'delta.dat':8388608,'phase.dat':16384}
    for phase in ('b0','b1','br'):
        expected.update({phase+'/'+name:1048576 for name in spec['sourceNames']+['bodyorg.asm']})
    expected.update({'load/'+name:1048576 for name in ('loader.asm','sizes.asm','body.bin','bitmap.bin','patches.bin')})
    for phase in ('b0','b1','br','load'):
        expected.update({phase+'/'+name:cap for name,cap in artifact_caps.items()})
    expected.update({'entry.dat':16384,'precheck.dat':16384,'tdb.com':16384,'figures.dat':16384,'result.dat':16384,'manifest.dat':262144})
    require(len(expected) == 102, 'finite normal native file map')
    rows = []; directories = set()
    for current, dirs, names in os.walk(root, followlinks=False):
        for name in dirs+names:
            path = Path(current)/name; relative = path.relative_to(root).as_posix(); info = path.lstat()
            if stat.S_ISDIR(info.st_mode):
                require(relative in expected_dirs and stat.S_IMODE(info.st_mode) == 0o700, 'exact private native directory')
                directories.add(relative)
            else:
                require(relative in expected and stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and
                        stat.S_IMODE(info.st_mode) == 0o600 and 0 < info.st_size <= expected[relative], 'bounded native file')
                rows.append(dict(path=relative,bytes=info.st_size,mode='0o600',sha256=digest(path)))
            require(len(rows) <= 102 and len(directories) <= 4, 'bounded native output census')
    require(directories == expected_dirs and {row['path'] for row in rows} == set(expected), 'full native output set')
    rowmap = {row['path']:row for row in rows}
    def data(name, cap):
        return json.loads(bounded_regular(root/name,cap,0o600))
    manifest = data('manifest.dat',262144)
    require(manifest['kind'] == 'TDB_CURRENT_NATIVE_OUTPUT_INVENTORY' and manifest['excludesOnlySelf'] == 'manifest.dat' and
            sorted(manifest['files'],key=lambda row:row['path']) == sorted([row for row in rows if row['path']!='manifest.dat'],key=lambda row:row['path']), 'complete self-excluding manifest')
    entry = data('entry.dat',16384)
    require(entry['kind'] == 'TDB_NATIVE_ACTUAL_ENTRY' and type(entry['nodePid']) is int and type(entry['nodeParent']) is int and
            entry['nodePid'] > 1 and entry['nodeParent'] > 1 and entry['nodePid'] != entry['nodeParent'] and
            entry['argv'] == offer['leafArgv'] and entry['execArgv'] == [] and entry['cwd'] == offer['cwd'] and entry['nodeExecPath'] == offer['node'] and entry['permissionModel'] is False and
            entry['nativeCalls'] == 0 and entry['inputSha256'] == digest(HERE/'inputs.dat') and
            entry['preparationSha256'] == prepared['copyReceiptSha256'], 'actual direct native entry')
    env = dict(offer['environment'], TDB_INPUT_SHA=digest(HERE/'inputs.dat'), TDB_COPY_SHA=digest(HERE/'copy.dat'),
               TDB_PREP_SHA=prepared['copyReceiptSha256'], ORIGO_GUARD=str(entry['nodeParent']), NODE_OPTIONS='--max-old-space-size=64')
    require(entry['environment'] == env, 'actual direct guard/environment join')
    grammar = data('precheck.dat',16384)
    require(grammar['kind'] == 'COMPLETE_BEFORE_SOURCE_GRAMMAR' and grammar['compilerCalls'] == 0 and
            [row['name'] for row in grammar['phases']] == ['b0','b1','br','load'] and
            [row['globals'] for row in grammar['phases']] == [509,509,509,32] and
            all(row['complete'] is True and type(row['sourceEmissions']) is int and row['sourceEmissions'] > 0 for row in grammar['phases']), 'all old source grammar before native calls')
    base = Path(spec['root']); phase_rows = []; syms = {}; binaries = {}
    allowed_rules = {'byte-exact-unchanged-instruction-or-literal','mapped-native-relative-target','source-absolute-control-operand',
        'source-absolute-store-address','source-absolute-load-address','source-word-immediate','source-word-data-expressions',
        'separately-verified-bound-INCBIN-payload','unchanged-zero-reservation','sole-reviewed-DBE53-JR-insertion'}
    for number,(phase,origin) in enumerate((('b0',512),('b1',768),('br',37888),('load',256)),1):
        binary = bounded_regular(root/phase/'image.bin',16384,0o600); binaries[phase] = binary
        sym = read_sym(bounded_regular(root/phase/'image.sym',65536,0o600)); syms[phase] = {row['name']:row['value'] for row in sym}
        require(len(sym) == (32 if phase=='load' else 509), 'all raw current globals')
        metadata = data(phase+'/phase.dat',16384)
        require(metadata['name'] == phase and metadata['origin'] == origin and metadata['apiCall'] == number and
                metadata['bodyBytes'] == len(binary) and metadata['globalRows'] == len(sym) and metadata['nativeComplete'] is False and
                metadata['elapsedNs'].isdecimal() and 0 < int(metadata['elapsedNs']) < 105000000000 and
                metadata['native']['carry'] == 0 and type(metadata['native']['status']) is int, 'genuine retained API phase')
        phase_rows.append(metadata)
        if phase != 'load':
            for name in spec['sourceNames']:
                require(rowmap[phase+'/'+name]['sha256'] == digest(base/'src'/name), 'actual current source snapshot')
            header = ('    ORG  $%04X\n'%origin).encode()
            require(bounded_regular(root/phase/'bodyorg.asm',64,0o600) == header, 'actual body origin input')
            wanted = {name:digest(base/'src'/name) for name in spec['sourceNames'] if name not in ('loader.asm','reloc.asm')}
            wanted['bodyorg.asm'] = hashlib.sha256(header).hexdigest()
            require(len(metadata['projectParts']) == 19 and {row['name']:row['sha256'] for row in metadata['projectParts']} == wanted, 'nineteen actual body text parts')
            oldname = {'b0':'b0','b1':'b1','br':'b146'}[phase]
            old_raw = read_sym(bounded_regular(base/'old/out'/(oldname+'.sym'),65536))
            require([row['name'] for row in sym] == [row['name'] for row in old_raw], 'raw body native order retained')
            old_values = {row['name']:row['value'] for row in old_raw}
            old_binary = bounded_regular(base/'old/out'/(oldname+'.bin'),16384)
        else:
            old_values = None; old_binary = bounded_regular(base/'old/out/tdb.bin',16384)
            require(len(metadata['projectParts']) == 2 and {row['name']:row['sha256'] for row in metadata['projectParts']} ==
                    {name:rowmap['load/'+name]['sha256'] for name in ('loader.asm','sizes.asm')}, 'two actual loader text parts; INCBIN is separate')
        delta = data(phase+'/delta.dat',8388608)
        require(delta['kind'] == ('loader' if phase=='load' else 'body') and delta['complete'] is True and
                delta['nativeOwnerQualified'] is False and delta['nativeComplete'] is False and len(delta['globals']) == len(sym), 'complete bounded global/emission comparison')
        require([row['name'] for row in delta['globals']] == [row['name'] for row in sym] and
                delta['rawOrderCurrent'] == [row['name'] for row in sym], 'matrix complete current native order')
        for row in delta['globals']:
            require(type(row['current']) is int and type(row['expected']) is int and row['current'] == row['expected'] == syms[phase][row['name']] and
                    row['kind'] in ('label-at-mapped-emission-position','source-EQU-expression'), 'every expression-aware current global')
            if old_values is not None: require(row['before'] == old_values[row['name']], 'every original body global')
        old_covered, new_covered = set(), set(); additions = 0
        for row in delta['emissions']:
            require(row['rule'] in allowed_rules, 'explained emission rule')
            current = row['current']; offset = current['address']-origin
            require(0 <= offset <= len(binary) and bytes(current['bytes']) == binary[offset:offset+len(current['bytes'])], 'current actual emission bytes')
            for index in range(offset,offset+len(current['bytes'])):
                require(index not in new_covered, 'no duplicate current byte'); new_covered.add(index)
            before = row['before']
            if before is None:
                additions += 1; require(phase != 'load' and row['rule']=='sole-reviewed-DBE53-JR-insertion' and
                    current['file']=='list2.asm' and current['line']==418 and current['bytes']==[24,10], 'sole native JR insertion')
            else:
                offset = before['address']-origin
                require(0 <= offset <= len(old_binary) and bytes(before['bytes']) == old_binary[offset:offset+len(before['bytes'])], 'complete original byte join')
                for index in range(offset,offset+len(before['bytes'])):
                    require(index not in old_covered, 'no duplicate old byte'); old_covered.add(index)
        require(old_covered == set(range(len(old_binary))) and new_covered == set(range(len(binary))) and
                additions == (0 if phase=='load' else 1) and metadata['sourceEmissions'] == len(delta['emissions']), 'every old/current byte accounted')
    s0 = syms['b0']; bodylen = s0['VARBASE']-512; varlen = s0['VAREND']-s0['VARBASE']
    require(bodylen > 0 and varlen >= 0 and bodylen+varlen <= 8192 and s0['TDBONCE']-s0['TDBBODY'] >= 67, 'resident and command overlay')
    body = bounded_regular(root/'load/body.bin',16384,0o600); bitmap = bounded_regular(root/'load/bitmap.bin',2048,0o600)
    patches = bounded_regular(root/'load/patches.bin',4096,0o600)
    require(body == binaries['b0'][:bodylen] and len(bitmap) == (bodylen+7)//8, 'derived body and bitmap lengths')
    require(all(len(binaries[name]) == bodylen+varlen and not any(binaries[name][bodylen:]) for name in ('b0','b1','br')), 'three equal lengths and zero tails')
    page = ((0xb400-bodylen-varlen)>>8)&255; require(page<<8 == 0x9400, 'derived third origin')
    for index in range(bodylen):
        marked = (bitmap[index>>3]>>(7-(index&7)))&1
        require((binaries['b1'][index]-body[index])&255 == marked and binaries['br'][index] == (body[index]+(page-2)*marked)&255, 'complete real relocation equation')
    if bodylen&7: require(bitmap[-1]&((1<<(8-bodylen%8))-1) == 0, 'zero unused map bits')
    offsets = [row['value']-512 for row in read_sym(bounded_regular(root/'b0/image.sym',65536,0o600)) if re.fullmatch('VPAT[0-9]+',row['name'])]
    require(patches == b''.join(value.to_bytes(2,'little') for value in offsets) and all(0 <= value < bodylen and body[value] in (48,49,247) for value in offsets), 'native VPAT order and real patch opcodes')
    a1,a2 = s0['APAT1']-512,s0['APAT2']-512
    require(int.from_bytes(body[a2:a2+2],'little') == 4096, 'APAT2 arena word')
    text = bounded_regular(root/'b0/image.lst',2097152,0o600).decode('utf8')
    matches = re.findall(r'^ARTOP\s+=([0-9A-F]{4}) ',text,re.M); require(len(matches)==1,'real listing ARTOP')
    values = dict(BODYLEN=bodylen,VARLEN=varlen,MAPLEN=len(bitmap),ARENA=4096,NPATCH=len(offsets),APAT1=a1,APAT2=a2,CACHESZ=4096-int.from_bytes(body[a1:a1+2],'little'),ARTOP=int(matches[0],16))
    sizes = '; Written by tools/build-tdb.mjs.\n\n'+''.join(name+' EQU '+str(value)+'\n' for name,value in values.items())
    require(bounded_regular(root/'load/sizes.asm',4096,0o600) == sizes.encode(), 'literal nine-value original sizes recipe')
    prefix = bounded_regular(base/'src/loader.asm',1048576); suffix = bounded_regular(base/'src/reloc.asm',1048576)
    require(bounded_regular(root/'load/loader.asm',1048576,0o600) == prefix+b'\n'+suffix, 'actual combined source bytes and separator')
    require(bounded_regular(root/'tdb.com',16384,0o600) == binaries['load'], 'complete BIN/COM equality')
    figures = data('figures.dat',16384)
    require(all(figures[name] == value for name,value in values.items()) and figures['resident'] == bodylen+varlen and
            figures['comBytes'] == len(binaries['load']) and figures['comSha256'] == rowmap['tdb.com']['sha256'] and
            figures['patchOffsets'] == offsets and figures['relocations'] == sum(byte.bit_count() for byte in bitmap), 'all genuine builder quantities')
    require(figures['nativeRoles'] == {name:rowmap[path] for name,path in spec['nativeRoles'].items()}, 'exact thirteen current native role bindings')
    result = data('result.dat',16384)
    require(result['kind'] == 'TDB_CURRENT_NATIVE_CANDIDATE_REVIEW_REQUIRED' and result['calls'] == 4 and result['phases'] == phase_rows and
            result['sourceFiles'] == 20 and result['unchangedSources'] == 19 and result['soleSourceInsertion'] == 'list2.asm:418 JR STPAST' and
            result['globals'] == [509,509,509,32] and result['resident'] == bodylen+varlen and result['comSha256'] == figures['comSha256'] and
            all(result[name] is False for name in ('nativeComplete','nativeOwnerQualified','DBE53SessionsRun','gateAccepted','productAccepted','nextJobAllocated','retry')), 'typed final native candidate scope')
    leaf, framing = guarded_stdout(offer,guard_rows,4096)
    expected_leaf = b''.join((json.dumps(dict(kind='TDB_PHASE_RETAINED',name=name,call=index),separators=(',',':'))+'\n').encode() for index,name in enumerate(('b0','b1','br','load'),1))
    expected_leaf += (json.dumps(dict(kind='TDB_BUILD_COMPLETE',calls=4,pendingReview=True),separators=(',',':'))+'\n').encode()
    require(leaf == expected_leaf and Path(offer['stderr']).stat().st_size == 0, 'exact actual phase/complete stdout; empty normal stderr')
    return dict(prepared=prepared,regularFiles=102,manifestSha256=digest(root/'manifest.dat'),
                phases=4,bodyGlobalRows=509,loaderGlobalRows=32,resident=bodylen+varlen,comSha256=figures['comSha256'],
                stdoutFraming=framing,nativeOwnerQualified=False,nativeComplete=False,productQualified=False)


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
    offer = json.loads((HERE / 'native.dat').read_text())
    allocation_path = Path(sys.argv[1]); require(str(allocation_path) == offer['allocation'], 'exact allocation path')
    require(allocation_path.stat().st_size <= 16384, 'bounded allocation')
    allocation = json.loads(allocation_path.read_text())
    require(allocation.get('kind') == 'TDB_CURRENT_NATIVE01_NATIVE_ALLOCATION' and allocation.get('runtimeAuthority') is True and
            allocation.get('offerSha256') == digest(HERE / 'native.dat') and allocation.get('launcherSha256') == digest(Path(__file__)) and
            allocation.get('budget') == offer['budget'] and allocation.get('sourceBasisCommit') == offer['sourceBasisCommit'], 'exact root allocation')
    require(isinstance(allocation.get('packetCommit'), str) and len(allocation['packetCommit']) == 40 and
            all(ch in '0123456789abcdef' for ch in allocation['packetCommit']), 'actual published identity')
    preflight_path = Path(offer['runtimePreflight'])
    require(preflight_path.stat().st_size <= 32768 and digest(preflight_path) == allocation['runtimePreflightSha256'], 'root pre-start host observation')
    preflight = json.loads(preflight_path.read_text())
    require(preflight['kind'] == 'TDB_CURRENT_NATIVE01_NATIVE_ROOT_DATA_HOST_PREFLIGHT' and preflight['completedBeforePythonLaunch'] is True and
            preflight['originalOuterGuardEnvironmentAbsent'] is True and preflight['runtimeManifestSha256'] == digest(HERE / 'runtime.dat') and
            preflight['allMemberBytesModesRealpathsVerified'] is True and preflight['allScopedTreeSetsTypesVerified'] is True and
            preflight['allRuntimeLinksAndAbsencesVerified'] is True, 'pre-start runtime predicates')
    require(preflight.get('preparedTreeBytesModesDirectoriesVerified') is True, 'pre-start finite private/source tree observation')
    require(preflight.get('nodeBinPsAbsent') is True and preflight.get('nodeBinSysctlAbsent') is True,
            'pre-start exact PATH resolution: ps and sysctl absent in Node bin')
    runtime_before = verify_runtime(); members(offer)
    require(dict(os.environ) == offer['environment'] and 'TECOS_ABI' not in os.environ, 'exact cleared initial environment')
    prepared_before = prepared_tree(offer, allocation, False)
    paths = [Path(offer[k]) for k in ('stdout','stderr','receipt','guardLog')]
    require(len(set(paths)) == 4 and not any(p.exists() or p.is_symlink() for p in paths + [Path(offer['work'])]), 'fresh first-result namespace')
    require(all(str(p.parent.resolve()) == '/workspace/scratch' for p in paths), 'capture parent')
    subreaper_operations = subreaper()
    require(not LATCHED and time.monotonic_ns() - BEGAN < 5000000000, 'prelaunch five-second reserve or signal')
    receipt = dict(state='HELD_INCOMPLETE', allocation=dict(path=str(allocation_path), packetCommit=allocation['packetCommit'], kind=allocation['kind']),
                   allocationSha256=digest(allocation_path), offerSha256=digest(HERE / 'native.dat'),
                   rootPrestartHostPreflight=dict(path=str(preflight_path), sha256=digest(preflight_path)),
                   runtimePreflight=runtime_before, subreaperOperations=subreaper_operations,
                   argv=offer['argv'], cwd=offer['cwd'], environment=offer['environment'],
                   sampledScope='single serial four-call native Node subtree; outer/timeout/guard/prepost excluded',
                   nativeExecutionRequested=True, preparedBefore=prepared_before, nativeComplete=False, productQualified=False, wholeIntervalRequiresExternalReadback=True)
    code = 70
    try:
        with paths[0].open('xb') as out, paths[1].open('xb') as err:
            os.fchmod(out.fileno(),0o600); os.fchmod(err.fileno(),0o600)
            LAUNCH_STARTED = True
            DIRECT = subprocess.Popen(offer['argv'], cwd=offer['cwd'], env=dict(offer['environment'], TDB_INPUT_SHA=digest(HERE/'inputs.dat'), TDB_COPY_SHA=digest(HERE/'copy.dat'), TDB_PREP_SHA=prepared_before['copyReceiptSha256']),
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
            launcherSelfPeakBytes=own, outerWaitedPeakBytes=descendant, timeoutGuardNativeQueryMultiplier=4,
            finalIoReserveBytes=8*1024*1024, conservativeBytes=price, limitBytes=600*1024*1024,
            formula='O + 4*T + 8MiB', basis='Five sealed normal roles; sole exact wait, actual ECHILD, no adoption or lost status; bounded final tail')
        require(price <= 600*1024*1024 and not LATCHED and time.monotonic_ns()-BEGAN < 118000000000, 'whole price/deadline held')
        receipt['state'] = 'TDB_CURRENT_NATIVE_TERMINAL_PENDING_INDEPENDENT_REVIEW'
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
