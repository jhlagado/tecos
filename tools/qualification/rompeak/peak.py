"""Retain each assembler diagnostic family and its actual ending."""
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
import traceback

HERE = Path(__file__).resolve().parent
PEAK = None
OLD_PLAN_PATH = None
PLAN = None
AUTHORITY_FRAMES = {}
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


# Verify authority bytes before parsing.
# Later checks use the same file frame.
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


def members(offer):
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


ROOT = None
ACTIVE_ARM = None
CAP = 16 * 1024 * 1024
TOTAL = 128 * 1024 * 1024
GEN = ('config.asm', 'format.asm', 'font.asm', 'geom.asm')
PHASE = ('project.dat', 'generat.dat', 'native.dat', 'map.dat', 'symbols.dat', 'source.lst') + GEN
OUTPUTS = set()
RECEIPT = 'capture/receipt.dat'

def bounded(path, limit=CAP):
    value = path.lstat()
    require(stat.S_ISREG(value.st_mode) and stat.S_IMODE(value.st_mode) == 0o600
            and value.st_size <= limit, 'bounded regular0600: ' + str(path))
    return path.read_bytes()


def read_json(path, limit=CAP):
    return json.loads(bounded(path, limit), parse_constant=lambda _: reject_json())


def reject_json():
    raise ValueError('nonfinite JSON value')



def private_tree(final=False, receipt=False):
    require(final, 'diagnostic inputs are created only by the owned leaf')
    inputs = {str(Path(r['destination']).relative_to(ROOT)): r['source'] for r in ACTIVE_ARM['projection']}
    allowed = {str(Path(p).relative_to(ROOT)) for p in ACTIVE_ARM['originalContractOutputs']}
    if not receipt:
        allowed.discard(RECEIPT)
    files = set(inputs) | allowed | {'self.dat'}
    directories = {str(p) for name in files for p in Path(name).parents if str(p) != '.'}
    actual_files, actual_dirs = set(), set()
    require(ROOT.resolve() == ROOT and stat.S_ISDIR(ROOT.lstat().st_mode) and
            stat.S_IMODE(ROOT.lstat().st_mode) == 0o700, 'private diagnostic root')
    output_bytes = 0
    for current, children, names in os.walk(ROOT, followlinks=False):
        for name in children + names:
            path = Path(current) / name; rel = path.relative_to(ROOT).as_posix(); value = path.lstat()
            if stat.S_ISDIR(value.st_mode):
                require(rel in directories and stat.S_IMODE(value.st_mode) == 0o700, 'closed private directory')
                actual_dirs.add(rel)
            else:
                require(stat.S_ISREG(value.st_mode) and value.st_nlink == 1 and rel in files and
                        stat.S_IMODE(value.st_mode) == 0o600, 'closed private regular file')
                actual_files.add(rel)
                if rel in inputs:
                    expected = inputs[rel]
                    require(value.st_size == expected['bytes'] and digest(path) == expected['sha256'], 'copied input changed')
                else:
                    require(value.st_size <= (65536 if rel == 'self.dat' else CAP), 'complete artifact cap')
                    output_bytes += value.st_size
                    require(output_bytes <= TOTAL + 65536, 'complete arm output cap')
    require(actual_files == files and actual_dirs == directories, 'complete arm tree')
    return dict(inputFiles=len(inputs), outputFiles=len(allowed), outputBytes=output_bytes,
                directories=len(directories), journalFiles=1, aliases=0)


def byte_tag(value):
    require(isinstance(value, dict) and set(value) == {'$type', 'encoding', 'byteLength', 'data'}
            and value['$type'] == 'Uint8Array' and value['encoding'] == 'base64', 'tagged original bytes')
    raw = base64.b64decode(value['data'], validate=True)
    require(len(raw) == value['byteLength'] and base64.b64encode(raw).decode() == value['data'], 'exact byte tag')
    return raw


def phase_read(name):
    phase = ROOT / 'capture' / name
    project, generation, native, mapping, symbols = [read_json(phase / n) for n in PHASE[:5]]
    require(set(project) == {'parts', 'bankArray', 'state', 'retainedPathBytes'}
            and project['state'] == {'definitions': {'TMS32': 0, 'TMS80': 1}}, 'actual prepared project')
    parts = project['parts']
    require([p['logicalIdentity'] for p in parts] == PLAN['partOrder']
            and project['bankArray'] == [0] * len(parts), 'exact dependency-first parts')
    retained = 0
    for ordinal, part in enumerate(parts):
        logical = part['logicalIdentity']
        path = ROOT / 'history/src' / logical
        require(part['ordinal'] == ordinal and part['bank'] == 0 and part['physicalPath'] == str(path)
                and part['dependencyIdentity'] == str(path), 'actual source position root')
        original = byte_tag(part['originalBytes']); compiled = byte_tag(part['compilerBytes'])
        source = phase / Path(logical).name if logical.startswith('gen/') else path
        require(original == bounded(source) and len(original) == len(compiled) <= 65535, 'actual original/compiler bytes')
        require(part['provenance']['logicalIdentity'] == logical and part['provenance']['ordinal'] == ordinal
                and part['provenance']['bank'] == 0 and part['provenance']['originalByteLength'] == len(original), 'source provenance')
        retained += len(logical.encode())
    require(project['retainedPathBytes'] == retained, 'retained logical path bytes')
    require(generation['target'] == {'start': 0, 'capacity': 65535}
            and symbols == generation['symbols'] and isinstance(symbols, list), 'unchanged target and raw declarations')
    require(set(native) == {'native', 'execution', 'core', 'memoryLayout'}
            and native['native']['status'] == 0 and native['native']['carry'] == 0, 'actual native0')
    require(0 < native['execution']['instructions'] <= 200000000
            and type(native['execution']['cycles']) is int and native['execution']['cycles'] >= 0
            and native['execution']['finalSp'] == 0xfeff and native['execution']['returnPc'] == 0xfffe,
            'native return and declared execution budget')
    # The runner checks cycles before a step.
    # Retain its actual final value as well.
    require(native['core'] == PLAN['nativeCoreDimensions'] and native['memoryLayout'] == PLAN['nativeMemoryLayout'],
            'released default native context')
    require(mapping['format'] == 'd8-debug-map' and mapping['version'] == 1
            and mapping['arch'] == 'z80' and mapping['addressWidth'] == 16 and mapping['endianness'] == 'little'
            and mapping['fileList'] == PLAN['partOrder']
            and set(mapping['files']) == set(PLAN['partOrder'])
            and mapping['generator'] == {'name': 'atom', 'tool': 'atom', 'version': '0.3.7',
                                       'inputs': {'entry': 'rom.asm'}, 'entryAddress': 0}, 'actual D8 shape and entry')
    raw_rows, expected_map = [], []
    values, declaration_counts = {}, {}
    for symbol in symbols:
        require(set(symbol) in ({'name', 'value', 'source'}, {'name', 'value'})
                and type(symbol['value']) is int, 'raw declaration shape')
        values.setdefault(symbol['name'], set()).add(symbol['value'])
        declaration_counts[symbol['name']] = declaration_counts.get(symbol['name'], 0) + 1
        if 'source' not in symbol:
            raw_rows.append((symbol['name'], symbol['value'], None, None, None))
            expected_map.append((symbol['name'], 0, 0, dict(name=symbol['name'], kind='unknown', address=symbol['value'])))
            continue
        source = symbol['source']; ordinal = source['ordinal']; offset = source['offset']
        require(type(ordinal) is int and 0 <= ordinal < len(parts), 'symbol ordinal')
        p = parts[ordinal]; original = byte_tag(p['originalBytes'])
        require(source['logicalIdentity'] == p['logicalIdentity'] and type(offset) is int and 0 <= offset <= len(original), 'symbol source offset')
        prefix = original[:offset]; line = prefix.count(b'\n') + 1
        column = len(prefix.rsplit(b'\n', 1)[-1].replace(b'\r', b'')) + 1
        require(source['line'] == line and source['column'] == column, 'native declaration coordinate')
        raw_rows.append((symbol['name'], symbol['value'], source['logicalIdentity'], line,
                         source['logicalIdentity'] + '#' + str(offset) + ':' + symbol['name']))
        text = re.split(r'\r\n|\n|\r', original.decode('utf-8', errors='replace'))[line - 1]
        kind = 'constant' if re.match(r'^\s*\.?[_A-Za-z][_A-Za-z0-9]*(?:\s*:\s*|\s+)EQU\b', text, re.I) else 'label'
        private = symbol['name'].startswith('.')
        expected_map.append((symbol['name'], ordinal, offset, dict(name=symbol['name'], identity=raw_rows[-1][-1],
            kind=kind, **({'value': symbol['value']} if kind == 'constant' else {'address': symbol['value']}),
            file=source['logicalIdentity'], line=line, scope='local' if private else 'global',
            visibility='local' if private else 'source', sourceUnit=source['logicalIdentity'])))
    require(mapping['symbols'] == [r[3] for r in sorted(expected_map, key=lambda r: r[:3])]
            and len(set(raw_rows)) == len(raw_rows), 'complete sorted D8/raw declaration join')
    required = PLAN['requiredSymbols']
    require(all(k in values and len(values[k]) == 1 and declaration_counts[k] == 1 for k in required), 'unambiguous required machine/placement symbols')
    resolved = {k: next(iter(values[k])) for k in required}
    config = bounded(phase / 'config.asm').decode('ascii')
    require(config.startswith('; Generated by tools/build.mjs for profile debug80. Do not edit.\n')
            and '\nPROFILE EQU     1\n' in config and '\nNBANKS  EQU     9\n' in config
            and '\nTMSCOLS EQU     80\n' in config and '\nTMSNAME EQU     $1000\n' in config,
            'unchanged debug80 generated profile')
    require('\nWSBASE  EQU     $' + format(resolved['WSBASE'], '04X') + '\n' in config, 'actual WSBASE config/symbol')
    return dict(project=project, generation=generation, native=native, mapping=mapping, symbols=resolved)


def outputs(offer):
    private_tree(final=True)
    probe = phase_read('probe')
    probe_symbols = dict(probe['symbols'])
    native_records = [dict(phase='probe', instructions=probe['native']['execution']['instructions'],
                           cycles=probe['native']['execution']['cycles'])]
    del probe
    final = phase_read('final')
    native_records.append(dict(phase='final', instructions=final['native']['execution']['instructions'],
                               cycles=final['native']['execution']['cycles']))
    a = final['symbols']
    workspace = probe_symbols['BDOSRME'] - 0x8000
    require(probe_symbols['WSBASE'] == 0x8000 and workspace > 0
            and a['WSBASE'] == 0xbf00 - workspace, 'original two-call workspace placement')
    require(a['RESET'] == 0xc000 and a['INT38'] == 0xc038 and a['COLD'] < 0xc800
            and a['CODEEND'] <= a['ABITAB'] == 0xff00 and a['RAMBIOS'] == a['BDOSRME'] == 0xbf00
            and a['SDBYTE'] == 0xbf33 and a['WSEND'] <= 0xc000
            and a['BENTRY'] - a['BDOSBAS'] == 6 and a['BSTK'] <= a['CCPRAM'], 'all original placement checks')
    alv = a['WSBASE'] - 320
    entry = ((alv - 9) & 0xff00) + 6
    require(entry - 0x100 >= 45830, 'original starter TPA floor')
    for name in GEN:
        require(bounded(ROOT / 'capture/final' / name) == bounded(ROOT / 'history/src/gen' / name), 'final generated input preserved')
    rom_path = ROOT / 'history/build/debug80/tecos.rom'
    rom = bounded(rom_path, 16384)
    require(len(rom) == 16384 and digest(rom_path) == offer['expected']['romSha256'], 'required historical ROM hash')
    gen = final['generation']; materialized = bytearray([255] * 16384); initialized = set(); patched = set(); end = 0xc000
    for op in gen['images']:
        address, raw = op['address'], op['bytes']
        require(op['bank'] == 0 and type(address) is int and address >= end and address >= 0xc000
                and address + len(raw) <= 0xffff and all(type(v) is int and 0 <= v <= 255 for v in raw), 'native IMAGE placement/order')
        materialized[address - 0xc000:address - 0xc000 + len(raw)] = bytes(raw)
        initialized.update(range(address, address + len(raw))); end = address + len(raw)
    for op in gen['patches']:
        address, raw = op['address'], op['bytes']; addresses = set(range(address, address + len(raw)))
        require(op['bank'] == 0 and addresses <= initialized and not addresses & patched
                and all(type(v) is int and 0 <= v <= 255 for v in raw), 'native PATCH joins initialized bytes')
        materialized[address - 0xc000:address - 0xc000 + len(raw)] = bytes(raw); patched |= addresses
    require(bytes(materialized) == rom and max(gen['finalCursor'], gen['highWater'], end) <= 0xffff, 'complete raw generation/ROM equality')
    require(read_json(ROOT / 'history/build/debug80/tecos.d8.json') == final['mapping'], 'actual final D8 equals capture')
    census = read_json(ROOT / 'history/build/debug80/census.json')
    def region(label, start, end):
        return dict(label=label, start=start, end=end, bytes=end - start)

    def card(dsms):
        base = a['WSBASE'] - sum((v >> 3) + 1 for v in dsms)
        vector = ((base - 9) & 0xff00) + 6
        return dict(entry=vector, alvBase=base, tpa=vector - 256)

    expected_census = dict(profile='debug80', description='Debug80 TEC-1G model: nine expansion banks, PICO9918 80 columns',
        nbanks=9, sha256=offer['expected']['romSha256'],
        serial=dict(txdly=49, rxdly=50, rxhalf=74, txstop=105, rxpoll=77,
                    txBitCycles=833, rxBitCycles=838, bitCycles=4000000 / 4800),
        rom=dict(bytes=16384, used=a['CODEEND'] - 0xc000 + a['ABIEND'] - a['ABITAB'],
                 free=a['ABITAB'] - a['CODEEND'] + 65536 - a['ABIEND'],
                 regions=[region(label, a[start], a[end]) for label, start, end in (
                     ('vectors and boot', 'RESET', 'BIOSBAS'), ('BIOS', 'BIOSBAS', 'CONINIT'),
                     ('console', 'CONINIT', 'SPIW'), ('SD driver', 'SPIW', 'MOUNT'),
                     ('volume mount', 'MOUNT', 'FMTMAG'), ('format tables', 'FMTMAG', 'DIAG'),
                     ('diagnostics', 'DIAG', 'CCPBAS'), ('CCP', 'CCPBAS', 'CCPROM'),
                     ('BDOS', 'BDOSBAS', 'BDOSROM'), ('hardware services', 'HWSVC', 'CODEEND'),
                     ('ABI table', 'ABITAB', 'ABIEND'))]),
        ram=dict(tpa=dict(start=256, end=entry, bytes=entry - 256, card='starter'), bdosVector=entry,
                 cards=dict(starter=card([511, 2047]), fourG8M=card([2047] * 4)),
                 fixedBase=a['WSBASE'], ramBios=a['RAMBIOS'], regions=[
                     region('BDOS entry jump, starter card', entry, entry + 3),
                     region('unused', entry + 3, alv), region('allocation vectors, starter card', alv, a['WSBASE']),
                     region('BIOS disk state and buffers', a['WSBASE'], a['BSTKB']),
                     region('BIOS stack', a['BSTKB'], a['BSTK']),
                     region('CCP state and stack', a['CCPRAM'], a['CCPRME']),
                     region('BDOS state and stack', a['BDOSRAM'], a['BDOSRME']),
                     region('RAM BIOS table', a['RAMBIOS'], a['SDBYTE']),
                     region('SD, keyboard and GLCD state', a['SDBYTE'], a['WSEND']),
                     region('unused', a['WSEND'], 0xc000)], stacks=dict(
                     boot=dict(top=0x8000), bios=dict(base=a['BSTKB'], top=a['BSTK'], bytes=a['BSTK'] - a['BSTKB']),
                     ccp=dict(base=a['CSTKBAS'], top=a['CSTKTOP'], bytes=a['CSTKTOP'] - a['CSTKBAS']),
                     bdos=dict(base=a['STKBASE'], top=a['STKTOP'], bytes=a['STKTOP'] - a['STKBASE']))))
    require(census == expected_census, 'complete original census joins')
    records = []
    for relative in sorted(OUTPUTS):
        path = ROOT / relative
        fd = os.open(path, os.O_RDONLY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
        records.append(dict(path=relative, bytes=path.stat().st_size, sha256=digest(path), mode='0o600'))
    receipt = dict(state='ROM814_CAPTURE_COMPLETE_REVIEW_REQUIRED', nativeCalls=2,
                   profile=offer['profile'], offerSha256=digest(OLD_PLAN_PATH),
                   sourceCommit=offer['sourceCommit'], provider=offer['provider'], files=records,
                   excludesOnlySelf=True, regularOutputsIncludingSelf=28,
                   symbolsMeaning='unique first-observed declarations, not native table order',
                   requiredSymbols=a, workspaceBytes=workspace, nativeIntegration=False, tdbRepairQualified=False)
    raw = (json.dumps(receipt, indent=2, allow_nan=False) + '\n').encode()
    require(len(raw) <= CAP, 'bounded final capture receipt')
    with (ROOT / RECEIPT).open('xb') as target:
        target.write(raw); target.flush(); os.fsync(target.fileno())
    for name in ('capture/probe', 'capture/final', 'capture', 'history/src/gen', 'history/src', 'history/build/debug80', 'history/build', 'history', ''):
        fd = os.open(ROOT / name, os.O_RDONLY)
        try:
            os.fsync(fd)
        finally:
            os.close(fd)
    tree = private_tree(final=True, receipt=True)
    return dict(captureReceiptSha256=digest(ROOT / RECEIPT), captureReceiptBytes=len(raw),
                outputFiles=28, outputBytes=tree['outputBytes'], romSha256=digest(rom_path),
                nativeRecords=[dict(phase=record['phase'], sha256=digest(ROOT / 'capture' / record['phase'] / 'native.dat'),
                                    instructions=record['instructions'], cycles=record['cycles'])
                               for record in native_records],
                workspaceBytes=workspace)


def durable(path, maximum):
    before = path.lstat()
    require(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and before.st_size <= maximum and
            stat.S_IMODE(before.st_mode) == 0o600 and path.resolve() == path, 'bounded private artifact')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    value = hashlib.sha256(); count = 0
    try:
        opened = os.fstat(fd)
        require((opened.st_dev, opened.st_ino) == (before.st_dev, before.st_ino), 'artifact open identity')
        os.fsync(fd)
        while True:
            block = os.read(fd, 65536)
            if not block: break
            count += len(block); require(count <= maximum, 'complete EOF cap'); value.update(block)
        after = os.fstat(fd); named = path.lstat()
        require(count == before.st_size == after.st_size and
                (after.st_dev, after.st_ino, after.st_mtime_ns, after.st_ctime_ns) ==
                (before.st_dev, before.st_ino, before.st_mtime_ns, before.st_ctime_ns) and
                (named.st_dev, named.st_ino) == (after.st_dev, after.st_ino), 'complete stable EOF')
    finally:
        os.close(fd)
    return dict(path=str(path), bytes=count, sha256=value.hexdigest(), mode='0o600')


def write_json(path, value, maximum):
    blob = (json.dumps(value, separators=(',', ':'), allow_nan=False) + '\n').encode()
    require(len(blob) <= maximum, 'complete JSON cap')
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600)
    try:
        os.fchmod(fd, 0o600); offset = 0
        while offset < len(blob):
            count = os.write(fd, blob[offset:])
            require(0 < count <= len(blob) - offset, 'positive complete write'); offset += count
        os.fsync(fd)
    finally:
        os.close(fd)
    return durable(path, maximum)


def sources():
    recheck_authorities()
    members(PLAN)
    for row in PEAK['sourceRows'] + PEAK['design']['protected18']:
        path = Path(row['path']); value = path.lstat()
        require(stat.S_ISREG(value.st_mode) and value.st_size == row['bytes'] and
                str(path.resolve()) == str(path) and stat.S_IMODE(value.st_mode) == int(row['mode'][2:], 8) and
                digest(path) == row['sha256'], 'diagnostic source changed')
    return verify_runtime()


def observation(arm, out):
    raw = bounded(out, 4194304).decode('utf-8')
    markers = [json.loads(line) for line in raw.splitlines() if line.startswith('{')]
    captures = [m for m in markers if m.get('kind') == 'ROM814_CAPTURE']
    final = [m for m in markers if m.get('kind') == 'ROMPRICE_LEAF_FINAL']
    require(len(final) == 1 and len(captures) == (2 if arm['captureEnabled'] else 0), 'exact arm marker set')
    require(len(markers) == len(captures) + 1 and final[0]['interpreterShutdownPending'] is True and
            final[0]['nativeQualification'] is False, 'honest last marker')
    journal = read_json_lines(Path(arm['journal']), 65536)
    rows = journal + [final[0]['actual']]
    require(len(journal) == 17 and len(rows) == 18, 'complete eighteen SELF points')
    previous, previous_time = 0, 0
    for index, row in enumerate(rows):
        expected = PEAK['design']['phaseMarks'][index]
        require(row['kind'] == 'ROMPRICE_SELF' and row['arm'] == arm['arm'] and row['ordinal'] == index and
                row['id'] == expected['id'] and row['label'] == expected['label'], 'ordered actual SELF')
        current = row['maxRSSBytes']; stamp = int(row['atNs'])
        require(type(current) is int and current > 0 and current >= previous and stamp >= previous_time and
                current == row['maxRSSKiB'] * 1024 == row['resourceUsage']['maxRSS'] * 1024,
                'cumulative public KiB conversion')
        require(type(row['pid']) is int and type(row['ppid']) is int and row['pid'] > 0 and row['ppid'] > 0 and
                re.fullmatch('[1-9][0-9]*', row['guard']) and int(row['guard']) == row['ppid'] and
                row['pid'] != row['ppid'], 'actual leaf/guard identity')
        require((row['pid'], row['ppid']) == (rows[0]['pid'], rows[0]['ppid']) and
                row['captureEnabled'] == arm['captureEnabled'], 'same actual leaf')
        returned = 0 if index < 7 else 1 if index < 13 else 2
        completed = 0 if not arm['captureEnabled'] or index < 9 else 1 if index < 15 else 2
        require(row['nativeCallsReturned'] == returned and row['captureCallsCompleted'] == completed,
                'actual source phase call counters')
        previous, previous_time = current, stamp
    if captures:
        require([r['phase'] for r in captures] == ['probe', 'final'] and [r['calls'] for r in captures] == [1, 2] and
                all(r['pid'] == rows[0]['pid'] and r['ppid'] == rows[0]['ppid'] and
                    r['nativeStatus'] == 0 and r['nativeCarry'] == 0 for r in captures), 'actual capture markers')
    return rows


def read_json_lines(path, maximum):
    raw = bounded(path, maximum)
    require(raw.endswith(b'\n'), 'complete JSON line ending')
    return [json.loads(line) for line in raw.decode('utf-8').splitlines()]


def main():
    global DIRECT, DIRECT_SIGNAL_ALLOWED, DIRECT_REAP_STARTED, FINAL_ECHILD, LAUNCH_STARTED
    global ROOT, ACTIVE_ARM, WAITS, OUTPUTS, PEAK, PLAN, OLD_PLAN_PATH
    require(len(sys.argv) == 2 and 'ORIGO_GUARD' not in os.environ and sys.platform == 'linux', 'outside Linux owner')
    raw_descriptor, descriptor_frame = authority_bytes(HERE / 'peak.dat', 2097152, {'mode': '0o644'})
    PEAK = json.loads(raw_descriptor, parse_constant=reject_json)
    require(PEAK['completeImplementation'] is True, 'ROMPRICE_INCOMPLETE_SOURCE')
    require(sys.executable == PEAK['python'] and sys.flags.isolated and sys.flags.no_site and sys.dont_write_bytecode,
            'pinned isolated interpreter')
    require(os.environ == dict(PATH='/usr/bin:/bin', LANG='C.UTF-8', LC_ALL='C.UTF-8', TMPDIR='/tmp'), 'cleared environment')
    os.umask(0o077); signal.signal(signal.SIGCHLD, signal.SIG_DFL)
    for number in (signal.SIGALRM, signal.SIGTERM, signal.SIGHUP, signal.SIGINT): signal.signal(number, latch)
    signal.setitimer(signal.ITIMER_REAL, max(.000001, 118 - (time.monotonic_ns() - BEGAN) / 1e9))
    path = Path(sys.argv[1]); require(str(path) == PEAK['design']['rootOutputPaths']['allocation']['path'], 'exact grant')
    raw_grant, grant_frame = authority_bytes(path, 16384)
    grant = json.loads(raw_grant, parse_constant=reject_json)
    require(grant['kind'] == 'ROMPRICE_EXECUTION_ALLOCATION' and grant['state'] == 'ISSUED_BY_ROOT' and
            grant['actualAuthority'] is True and grant['sourceAdmission'] is True and
            grant['originalPreflightPassed'] is True and grant['descriptorSha256'] == descriptor_frame['sha256'] and
            grant['descriptorBytes'] == descriptor_frame['bytes'] and
            grant['outerSha256'] == digest(Path(__file__)) and grant['workerSha256'] == digest(HERE / 'peak.mjs') and
            re.fullmatch('[0-9a-f]{40}', grant['publicationCommit']), 'exact external source allocation')
    OLD_PLAN_PATH = Path(PEAK['design']['originalNativePlan']['path'])
    raw_plan, plan_frame = authority_bytes(OLD_PLAN_PATH, 2097152, PEAK['design']['originalNativePlan'])
    PLAN = json.loads(raw_plan, parse_constant=reject_json)
    for frame in (descriptor_frame, grant_frame, plan_frame):
        AUTHORITY_FRAMES[frame['path']] = frame
    external = int(grant['originalExternalEntryNs'])
    require(0 < external <= BEGAN and BEGAN - external < 5000000000, 'same original clock')
    pre = PEAK['design']['rootOutputPaths']['preflight']
    raw_preflight, preflight_frame = authority_bytes(Path(pre['path']), pre['maximumBytes'],
        dict(sha256=grant['originalPreflightSha256'], bytes=grant['originalPreflightBytes'], mode='0o600'))
    preflight = json.loads(raw_preflight, parse_constant=reject_json)
    AUTHORITY_FRAMES[preflight_frame['path']] = preflight_frame
    del raw_descriptor, raw_grant, raw_plan, raw_preflight
    require(preflight['completedBeforePythonLaunch'] is True and preflight['descriptorSha256'] == grant['descriptorSha256'] and
            preflight['allMemberBytesModesRealpathsVerified'] is True and
            preflight['allRuntimeLinksTreesAndAbsencesVerified'] is True and preflight['freshNamesVerified'] is True,
            'original complete preflight')
    sources(); operations = subreaper()
    require(not LATCHED and time.monotonic_ns() - BEGAN < 5000000000, 'original five-second prelaunch')
    report = dict(state='INCOMPLETE_NO_ACCEPTANCE', arms=[], waits=[], held=HELD,
                  allocationSha256=digest(path), subreaperOperations=operations, nativeQualification=False)
    code, largest = 70, 0
    try:
        for arm in PEAK['design']['arms']:
            ACTIVE_ARM = arm; ROOT = Path(arm['root'])
            require(not ROOT.exists() and not ROOT.is_symlink() and not HELD and not LATCHED, 'fresh admitted next arm')
            now = time.monotonic_ns()
            micros = min(112000000, (118000000000 - (now - BEGAN) - 3000000000) // 1000,
                         (120000000000 - (now - external) - 3000000000) // 1000)
            require(micros > 0, 'original remaining launch interval')
            raw = arm['raw']; out, err, guard = [Path(raw[k]) for k in ('stdout', 'stderr', 'guard')]
            require(not any(p.exists() or p.is_symlink() for p in (out, err, guard)), 'fresh complete captures')
            name = 'p5-rompeak-' + arm['arm'] + '01'
            target = [PEAK['node'], str(HERE / 'peak.mjs'), str(HERE / 'peak.dat'), str(arm['ordinal'])]
            argv = ['/usr/bin/timeout', '--signal=TERM', '--kill-after=1s', f'{micros / 1000000:.6f}s',
                    PEAK['node'], '/workspace/origo/tools/mem-guard.mjs', '--limit', '600', '--heap', '64',
                    '--wait', '0', '--lock', '/workspace/.origo/heavy.lock', '--log', str(guard), '--name', name, '--'] + target
            DIRECT = None; DIRECT_SIGNAL_ALLOWED = False; DIRECT_REAP_STARTED = False; FINAL_ECHILD = False; WAITS = []
            with out.open('xb') as stdout, err.open('xb') as stderr:
                os.fchmod(stdout.fileno(), 0o600); os.fchmod(stderr.fileno(), 0o600); LAUNCH_STARTED = True
                DIRECT = subprocess.Popen(argv, cwd='/workspace/thorium', env=dict(os.environ), stdin=subprocess.DEVNULL,
                                          stdout=stdout, stderr=stderr, start_new_session=True, umask=0o077)
                DIRECT_SIGNAL_ALLOWED = True; own_all_children()
                stdout.flush(); stderr.flush(); os.fsync(stdout.fileno()); os.fsync(stderr.fileno())
            report['waits'].extend(WAITS)
            require(FINAL_ECHILD and not HELD and not LATCHED and len(WAITS) == 1 and
                    WAITS[0]['pid'] == DIRECT.pid and WAITS[0]['rawStatus'] == 0 and
                    WAITS[0]['identity']['state'] == 'Z' and WAITS[0]['identity']['cmdlineHex'] == '', 'normal sole consuming wait')
            observations = observation(arm, out)
            guard_rows = read_json_lines(guard, 65536)
            command = ' '.join(re.sub(r'[^\s=:]*/', '', arg) for arg in target)
            require(len(guard_rows) == 2 and [r['event'] for r in guard_rows] == ['start', 'end'] and
                    all(r['name'] == name and r['command'] == command and r['limitMB'] == 600 and r['heapMB'] == 64
                        for r in guard_rows) and guard_rows[0]['waitedSeconds'] == 0 and
                    guard_rows[1]['code'] == 0 and guard_rows[1]['outcome'] == 'exit 0', 'exact actual guard')
            require(observations[0]['pid'] not in (os.getpid(), DIRECT.pid) and
                    observations[0]['ppid'] not in (os.getpid(), DIRECT.pid), 'distinct normal roles')
            OUTPUTS = {str(Path(p).relative_to(ROOT)) for p in arm['originalContractOutputs']} - {RECEIPT}
            output = outputs(PLAN) if arm['captureEnabled'] else dict(tree=private_tree(final=True),
                romSha256=digest(ROOT / 'history/build/debug80/tecos.rom'), nativeQualification=False)
            require(output['romSha256'] == PEAK['design']['ROMOracle'], 'historical ROM identity')
            captures = [durable(p, 65536 if p == guard else 4194304) for p in (out, err, guard)]
            for p in arm['originalContractOutputs']: durable(Path(p), CAP)
            durable(Path(arm['journal']), 65536); sources()
            peak = WAITS[0]['rusage']['ru_maxrss'] * 1024; require(peak > 0, 'specific waited peak')
            require(observations[-1]['maxRSSBytes'] <= peak, 'leaf/wait units and provenance')
            largest = max(largest, peak)
            own = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss * 1024
            price = own + 4 * largest + 8388608
            report['arms'].append(dict(arm=arm['arm'], argv=argv, observations=observations, captures=captures,
                guard=guard_rows, output=output, specificWait=WAITS[0], interArmPriceBytes=price,
                leafAttainedPropagatedPeak=observations[-1]['maxRSSBytes'] == peak))
            if price > 629145600:
                report['state'] = 'FAILED_PARTIAL_ATTRIBUTION'; raise ValueError('unchanged whole price exceeded; no next arm')
        report['state'] = 'PAIR_OBSERVATIONS_RETAINED_PENDING_FINALISATION'; code = 0
    except BaseException as error:
        hold(type(error).__name__ + ': ' + str(error)); report['primaryError'] = traceback.format_exc(); code = 70
    finally:
        if LAUNCH_STARTED and not FINAL_ECHILD: hold('EXCEPTIONAL_OWNERSHIP_DRAIN'); own_all_children()
        report.update(waitsAllConsumed=FINAL_ECHILD, held=list(HELD), signals=sorted(LATCHED),
                      originalPartialArtifactsRetained=True, resourceReleaseAccepted=False)
        paths = PEAK['design']['rootOutputPaths']; result = None; waits = None
        failures = []
        def failed(phase, error):
            failures.append(dict(phase=phase, error=str(error), stack=traceback.format_exc()))
            print('ROMPRICE_FINALISATION_FAILURE', phase, traceback.format_exc(), file=sys.stderr, flush=True)
        try: sources()
        except BaseException as error: failed('postflight', error); code = 70
        try: waits = write_json(Path(paths['waits']['path']), report['waits'], 131072)
        except BaseException as error: failed('waits-publication', error); code = 70
        if failures: report['state'] = 'FAILED_FINALISATION'
        report['finalisationFailuresAtWrite'] = list(failures)
        report['finalPriceAndTerminalStillPending'] = True
        state_at_write = report['state']
        try: result = write_json(Path(paths['report']['path']), report, 262144)
        except BaseException as error: failed('report-publication', error); code = 70
        try: sources()
        except BaseException as error: failed('final-postflight', error); code = 70
        own = resource.getrusage(resource.RUSAGE_SELF).ru_maxrss * 1024
        price = own + 4 * largest + 8388608
        def tail_failures():
            now = time.monotonic_ns()
            return (['SIGNAL_LATCHED'] if LATCHED else []) + \
                   (['OUTER_118_EXCEEDED'] if now - BEGAN >= 118000000000 else []) + \
                   (['EXTERNAL_120_EXCEEDED'] if now - external >= 120000000000 else [])
        reasons = (['WHOLE_PRICE_EXCEEDED'] if price > 629145600 else []) + tail_failures()
        if reasons or failures: code = 70
        state = 'FAILED_FINALISATION' if reasons or failures else (
            'PAIR_DATA_RETAINED_PENDING_OUTSIDE_JUDGEMENT' if code == 0 else report['state'])
        receipt = dict(state=state, terminalCandidate=code, terminalIsProvisional=True,
            report=result, reportStateAtWrite=state_at_write, waits=waits,
            finalisationFailures=failures, failureReasons=reasons,
            launcherSelfPeakBytes=own, descendantPeakBytes=largest, conservativeBytes=price,
            formula='O+4*max(T_off,T_on)+8388608', limitBytes=629145600,
            priceScope='COMPLETED_NORMAL_ARMS_ONLY',
            exceptionalWholePriceUnproven=bool(HELD or len(report['arms']) != 2),
            completedArms=len(report['arms']), resourceReleaseAccepted=False, nativeQualification=False,
            actualToolReturnStillRequired=True)
        saved_receipt = write_json(Path(paths['outerReceipt']['path']), receipt, 65536)
        late = tail_failures()
        if late: code = 70
        marker = dict(kind='ROMPRICE_OUTER_FINAL_TAIL', state='FAILED_AFTER_RECEIPT' if late else state,
            receipt=saved_receipt, receiptState=state, failureReasons=late,
            terminalCandidate=code, terminalIsProvisional=True, actualToolReturnStillRequired=True,
            elapsedThroughReceiptNs=time.monotonic_ns() - BEGAN, nativeQualification=False)
        encoded = json.dumps(marker, separators=(',', ':'), allow_nan=False)
        require(len((encoded + '\n').encode()) <= 4096, 'bounded separate final-tail marker')
        print(encoded, flush=True)
        post_marker = tail_failures()
        if post_marker:
            code = 70
            failure_marker = dict(kind='ROMPRICE_OUTER_POST_MARKER_FAILURE',
                state='FAILED_AFTER_FINAL_TAIL_MARKER', failureReasons=post_marker,
                terminalCandidate=code, terminalIsProvisional=True, actualToolReturnStillRequired=True,
                receipt=saved_receipt, elapsedNs=time.monotonic_ns() - BEGAN, nativeQualification=False)
            failure_encoded = json.dumps(failure_marker, separators=(',', ':'), allow_nan=False)
            require(len((failure_encoded + '\n').encode()) <= 4096, 'bounded post-marker failure record')
            print(failure_encoded, flush=True)
        signal.setitimer(signal.ITIMER_REAL, 0)
    return code


if __name__ == '__main__':
    try:
        status = main()
    except BaseException:
        if LAUNCH_STARTED and not FINAL_ECHILD: hold('TOPLEVEL_EXCEPTION_OWNERSHIP_DRAIN'); own_all_children()
        raise
    else:
        sys.exit(status)
