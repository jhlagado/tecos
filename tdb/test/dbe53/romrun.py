"""Recover ROM814 with one known child and a complete retained ending."""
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
PLAN = json.loads((HERE / 'romplan.dat').read_text())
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


ROOT = Path('/workspace/scratch/p5-dbe53-rom81403')
CAP = 16 * 1024 * 1024
TOTAL = 128 * 1024 * 1024
GEN = ('config.asm', 'format.asm', 'font.asm', 'geom.asm')
PHASE = ('project.dat', 'generat.dat', 'native.dat', 'map.dat', 'symbols.dat', 'source.lst') + GEN
OUTPUTS = {'capture/' + phase + '/' + name for phase in ('probe', 'final') for name in PHASE}
OUTPUTS |= {'history/src/gen/' + name for name in GEN}
OUTPUTS |= {'history/build/debug80/' + name for name in ('tecos.rom', 'tecos.d8.json', 'census.json')}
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


# Inventory inputs and permitted outputs
# without following the package alias.
def private_tree(final=False, receipt=False):
    inputs = {r['relative']: r for r in PLAN['privateInputs']}
    allowed = OUTPUTS | ({RECEIPT} if receipt else set()) if final else set()
    expected_files = set(inputs) | allowed
    dirs = set(PLAN['privateDirectories'])
    if final:
        for name in allowed:
            dirs.update(str(p) for p in Path(name).parents if str(p) != '.')
    require(ROOT.resolve() == ROOT and stat.S_ISDIR(ROOT.lstat().st_mode) and stat.S_IMODE(ROOT.stat().st_mode) == 0o700,
            'private0700 root')
    actual_files, actual_dirs, links = set(), set(), set()
    total = 0
    for current, children, names in os.walk(ROOT, followlinks=False):
        require(len(children) + len(names) <= len(expected_files) + len(dirs) + 1, 'finite directory count')
        for name in children + names:
            path = Path(current) / name
            relative = path.relative_to(ROOT).as_posix()
            value = path.lstat()
            if stat.S_ISLNK(value.st_mode):
                require(relative == PLAN['alias']['relative'] and os.readlink(path) == PLAN['alias']['target']
                        and str(path.resolve()) == PLAN['alias']['canonicalTarget'], 'sole package alias')
                links.add(relative)
            elif stat.S_ISDIR(value.st_mode):
                require(relative in dirs and stat.S_IMODE(value.st_mode) == 0o700, 'declared0700 directory')
                actual_dirs.add(relative)
            else:
                require(stat.S_ISREG(value.st_mode) and relative in expected_files
                        and stat.S_IMODE(value.st_mode) == 0o600, 'closed regular0600 private member')
                actual_files.add(relative)
                if relative in inputs:
                    row = inputs[relative]
                    require(value.st_size == row['bytes'] and digest(path) == row['sha256'], 'private input changed')
                else:
                    require(value.st_size <= (16384 if relative.endswith('/tecos.rom') else CAP), 'artifact cap')
                    total += value.st_size
                    require(total <= TOTAL, 'whole output cap')
        children[:] = [n for n in children if not (Path(current) / n).is_symlink()]
    require(actual_files == expected_files and actual_dirs == dirs
            and links == {PLAN['alias']['relative']}, 'exact private tree closure')
    return dict(inputFiles=len(inputs), outputFiles=len(allowed), outputBytes=total,
                directories=len(dirs), alias=PLAN['alias'])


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
                   profile=offer['profile'], offerSha256=digest(HERE / 'romplan.dat'),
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
    require(allocation.get('kind') == 'P5_DBE53_ROM81403_ALLOCATION' and allocation.get('runtimeAuthority') is True
            and allocation.get('offerSha256') == digest(HERE / 'romplan.dat')
            and allocation.get('launcherSha256') == digest(Path(__file__))
            and allocation.get('budget') == offer['budget']
            and allocation.get('sourceCommit') == offer['sourceCommit']
            and allocation.get('preparationSha256') == offer['preparationIdentity']['sha256'], 'exact root allocation')
    require(isinstance(allocation.get('packetCommit'), str) and re.fullmatch('[0-9a-f]{40}', allocation['packetCommit']), 'real published source identity')
    preflight_path = Path(offer['namespaces']['preflight'])
    require(digest(preflight_path) == allocation['runtimePreflightSha256'], 'original startup observation binding')
    preflight = read_json(preflight_path, 32768)
    require(preflight['kind'] == 'P5_ROM81403_ROOT_DATA_HOST_PREFLIGHT'
            and preflight['completedBeforePythonLaunch'] is True
            and preflight['originalOuterGuardEnvironmentAbsent'] is True
            and preflight['offerSha256'] == digest(HERE / 'romplan.dat')
            and preflight['runtimeManifestSha256'] == offer['hostRuntimeIdentity']['sha256']
            and preflight['allMemberBytesModesRealpathsVerified'] is True
            and preflight['allScopedTreeSetsTypesVerified'] is True
            and preflight['allRuntimeLinksAndAbsencesVerified'] is True
            and preflight['privateTreeAndFreshOutputsVerified'] is True
            and preflight['hostContext'] == offer['hostContext'], 'pre-start runtime/private predicates')
    runtime_before = verify_runtime(); members(offer)
    preparation_hash = offer['preparationIdentity']['sha256']
    require(offer['preparation']['completedAsData'] is True and isinstance(preparation_hash, str)
            and re.fullmatch('[0-9a-f]{64}', preparation_hash), 'separately retained actual DATA preparation')
    require(digest(Path(offer['preparationIdentity']['path'])) == preparation_hash, 'frozen DATA preparation')
    input_tree = private_tree()
    paths = [Path(offer['namespaces'][k]) for k in ('stdout', 'stderr', 'receipt', 'guardLog')]
    require(len(set(paths)) == 4 and not any(p.exists() or p.is_symlink() for p in paths), 'fresh first-result namespace')
    require(all(str(p.parent.resolve()) == '/workspace/scratch' for p in paths), 'capture parents')
    operations = subreaper()
    require(not LATCHED and time.monotonic_ns() - BEGAN < 5000000000, 'prelaunch five-second reserve or signal')
    receipt = dict(state='HELD_INCOMPLETE', allocationSha256=digest(allocation_path),
                   packetCommit=allocation['packetCommit'], offerSha256=digest(HERE / 'romplan.dat'),
                   preparation=offer['preparationIdentity'], rootPrestartHostSha256=digest(preflight_path),
                   runtimePreflight=runtime_before, inputTree=input_tree, subreaperOperations=operations,
                   argv=offer['innerArgv'], cwd=offer['cwd'], environment=offer['environment'],
                   sampledScope='assembler subtree only, not the whole actor price', nativeIntegration=False,
                   tdbRepairQualified=False, wholeIntervalRequiresExternalReadback=True)
    code = 70
    try:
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
        require(len(markers) == 2 and [m['phase'] for m in markers] == ['probe', 'final']
                and [m['calls'] for m in markers] == [1, 2], 'exact capture marker order')
        require(all(set(m) == {'kind', 'phase', 'calls', 'pid', 'ppid', 'guard', 'nativeStatus', 'nativeCarry', 'nativeIntegration'}
                    and m['kind'] == 'ROM814_CAPTURE' and m['nativeStatus'] == 0 and m['nativeCarry'] == 0
                    and m['nativeIntegration'] is False and type(m['pid']) is int and m['pid'] > 0
                    and type(m['ppid']) is int and m['ppid'] > 0 and re.fullmatch('[1-9][0-9]*', m['guard'])
                    and int(m['guard']) == m['ppid'] and m['pid'] != m['ppid'] for m in markers)
                and len({m['pid'] for m in markers}) == len({m['ppid'] for m in markers}) == 1, 'actual assembler/guard capture identities')
        guard = bounded(paths[3], 65536)
        guard_rows = [json.loads(line) for line in guard.decode().splitlines()]
        require(len(guard_rows) == 2 and [r['event'] for r in guard_rows] == ['start', 'end']
                and all(r['name'] == 'p5-dbe53-rom81403' and r['limitMB'] == 600 and r['heapMB'] == 64
                        and r['command'] == offer['guardNormalizedCommand'] for r in guard_rows)
                and guard_rows[0]['waitedSeconds'] == 0 and guard_rows[1]['code'] == 0
                and guard_rows[1]['outcome'] == 'exit 0', 'normal guard joins')
        require(markers[0]['pid'] not in (os.getpid(), DIRECT.pid)
                and markers[0]['ppid'] not in (os.getpid(), DIRECT.pid), 'distinct complete normal roles')
        receipt['actualAssemblerPid'] = markers[0]['pid']; receipt['actualGuardPid'] = markers[0]['ppid']
        receipt['captures'] = [dict(path=str(p), bytes=p.stat().st_size, sha256=digest(p)) for p in (paths[0], paths[1], paths[3])]
        receipt['outputRetention'] = outputs(offer)
        require(sum(line.startswith('debug80: ROM ') for line in stdout.splitlines()) == 1
                and 'sha256 ' + offer['expected']['romSha256'][:16] in stdout, 'original builder terminal summary')
        receipt['stderrPresent'] = bool(stderr)
        # All large reads and fsyncs precede O.
        descendant = waited['rusage']['ru_maxrss'] * 1024
        own_usage = resource.getrusage(resource.RUSAGE_SELF); own = own_usage.ru_maxrss * 1024
        price = own + 4 * descendant + 8388608
        require(descendant > 0, 'specific waited descendant maximum')
        receipt['normalWholeActorPrice'] = dict(actorBound=5, launcherSelfRawKiB=own_usage.ru_maxrss,
            launcherSelfPeakBytes=own, outerWaitedPeakBytes=descendant, finalIoReserveBytes=8388608,
            conservativeBytes=price, limitBytes=629145600, formula='O+4*T+8MiB',
            aggregateChildrenIgnored=True, scope='exact normal chain, not simultaneous RSS')
        require(price <= 629145600 and not LATCHED and time.monotonic_ns() - BEGAN < 118000000000, 'whole price/deadline held')
        receipt['state'] = 'ROM814_RECOVERED_PENDING_INDEPENDENT_REVIEW'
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
