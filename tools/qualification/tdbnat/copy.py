"""Finite TDB DATA copy. This file does not import a compiler or assemble source."""
import time
BEGAN = time.monotonic_ns()
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import resource
import stat
import sys
import traceback
from contextlib import ExitStack

HERE = Path(__file__).resolve().parent
ROOT = Path('/workspace/scratch/tdbnat01')


def need(ok, message):
    if not ok:
        raise ValueError(message)


def clock():
    need(time.monotonic_ns() - BEGAN < 105000000000, 'copy original interval exceeded105s')


def digest(path):
    value = hashlib.sha256()
    with path.open('rb') as source:
        for block in iter(lambda: source.read(131072), b''):
            value.update(block)
            clock()
    return value.hexdigest()


def plain_parents(path):
    need(path.is_absolute() and path.resolve() == path, 'canonical absolute input')
    for parent in path.parents:
        need(stat.S_ISDIR(parent.lstat().st_mode), 'plain parent directory')


def row_check(row, key='source'):
    path = Path(row[key]); plain_parents(path); info = path.lstat()
    need(stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and
         info.st_size == row['bytes'] and oct(stat.S_IMODE(info.st_mode)) == row['mode'] and
         digest(path) == row['sha256'], 'exact finite input: ' + str(path))


def tree(root, files, directories, modes=None):
    root = Path(root); plain_parents(root)
    need(stat.S_ISDIR(root.lstat().st_mode) and oct(stat.S_IMODE(root.stat().st_mode)) == (modes[''] if modes else '0o755'), 'plain tree root/mode')
    found_files, found_dirs = set(), set()
    for current, dirs, names in os.walk(root, followlinks=False):
        for name in dirs + names:
            path = Path(current) / name; info = path.lstat(); rel = path.relative_to(root).as_posix()
            if stat.S_ISREG(info.st_mode):
                found_files.add(rel)
            elif stat.S_ISDIR(info.st_mode):
                need(oct(stat.S_IMODE(info.st_mode)) == (modes.get(rel) if modes else '0o755'), 'directory mode')
                found_dirs.add(rel)
            else:
                raise ValueError('tree link or special entry: ' + str(path))
            need(len(found_files) <= len(files) and len(found_dirs) <= len(directories), 'tree count overflow')
            clock()
    need(found_files == set(files) and found_dirs == set(directories), 'exact closed tree')


def stable(info):
    return (info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns, info.st_nlink)


def copy_one(row):
    source = Path(row['source']); target = ROOT / row['destination']; plain_parents(source)
    rel = PurePosixPath(row['destination'])
    need(not rel.is_absolute() and '..' not in rel.parts and str(rel) == row['destination'], 'literal safe destination')
    plain_parents(target.parent)
    with ExitStack() as stack:
        src = os.open(source, os.O_RDONLY | os.O_NOFOLLOW); stack.callback(os.close, src)
        before = os.fstat(src)
        need(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and before.st_size == row['bytes'] and
             oct(stat.S_IMODE(before.st_mode)) == row['mode'], 'source descriptor binding')
        dst = os.open(target, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o644)
        stack.callback(os.close, dst); os.fchmod(dst, 0o644)
        value = hashlib.sha256(); total = 0
        while True:
            clock(); block = os.read(src, 131072)
            if not block:
                break
            total += len(block); need(total <= row['bytes'], 'copy byte overflow'); value.update(block)
            view = memoryview(block)
            while view:
                written = os.write(dst, view); need(written > 0, 'short destination write'); view = view[written:]
        need(total == row['bytes'] and value.hexdigest() == row['sha256'] and stable(os.fstat(src)) == stable(before), 'complete stable copy')
        os.fsync(dst)
    info = target.lstat()
    need(stat.S_ISREG(info.st_mode) and info.st_nlink == 1 and stat.S_IMODE(info.st_mode) == 0o644 and
         info.st_size == row['bytes'] and digest(target) == row['sha256'], 'complete destination readback')


def write_json(path, value, cap):
    blob = (json.dumps(value, separators=(',', ':'), allow_nan=False) + '\n').encode()
    need(len(blob) <= cap, 'bounded preparation record')
    with path.open('xb') as target:
        os.fchmod(target.fileno(), 0o644)
        target.write(blob); target.flush(); os.fsync(target.fileno())


def main():
    need(sys.flags.isolated == 1 and sys.flags.no_site == 1 and sys.flags.dont_write_bytecode == 1,
         'copy leaf requires isolated -I -S -B startup')
    need(len(sys.argv) == 3 and Path(sys.argv[1]) == HERE / 'copy.dat' and os.environ.get('ORIGO_GUARD'), 'fixed guarded DATA surface')
    need(os.environ['ORIGO_GUARD'].isdecimal() and int(os.environ['ORIGO_GUARD']) == os.getppid(), 'actual direct guard parent')
    raw = (HERE / 'copy.dat').read_bytes()
    need(len(raw) <= 524288 and hashlib.sha256(raw).hexdigest() == sys.argv[2], 'exact copy recipe')
    spec = json.loads(raw); rows = spec['copies']
    need(spec['kind'] == 'TDB_CURRENT_NATIVE01_FINITE_LITERAL_COPY' and spec['destinationRoot'] == str(ROOT) and
         spec['sourceCommit'] == '3d4930303bfa6364ee9aed90240bd8332dd6154f' and
         spec['compilerCommit'] == '505cee164816845e78f3549ad16a138eeb596f0e' and
         len(rows) == 751 and len({r['destination'] for r in rows}) == 751 and
         sum(r['bytes'] for r in rows) == spec['copiedBytes'] and
         all(0 <= r['bytes'] <= 9020119 for r in rows), 'finite751 recipe')
    need(len(spec['destinationDirectories']) == 94 and len(set(spec['destinationDirectories'])) == 94 and
         len({r['source'] for r in rows}) == 751 and
         all(not PurePosixPath(x).is_absolute() and '..' not in PurePosixPath(x).parts and str(PurePosixPath(x)) == x for x in spec['destinationDirectories']), 'closed safe94 directory map')
    need(not ROOT.exists() and not ROOT.is_symlink(), 'fresh first preparation')
    for source in spec['sourceTrees']:
        tree(source['root'], source['files'], source['directories'], source['directoryModes'])
    for row in rows + spec['nonCopiedSourceRows']:
        row_check(row)
    clock()
    copied = 0; last = None; created = False
    try:
        ROOT.mkdir(mode=0o755); created = True; os.chmod(ROOT, 0o755)
        for name in spec['destinationDirectories']:
            path = ROOT / name; path.mkdir(mode=0o755); os.chmod(path, 0o755)
        for row in rows:
            last = row['destination']; copy_one(row); copied += 1
        tree(ROOT, [r['destination'] for r in rows], spec['destinationDirectories'])
        for row in rows + spec['nonCopiedSourceRows']:
            row_check(row)
        for source in spec['sourceTrees']:
            tree(source['root'], source['files'], source['directories'], source['directoryModes'])
        for name in list(reversed(spec['destinationDirectories'])) + ['']:
            fd = os.open(ROOT / name, os.O_RDONLY | os.O_DIRECTORY)
            try: os.fsync(fd)
            finally: os.close(fd)
            clock()
        clock(); usage = resource.getrusage(resource.RUSAGE_SELF)
        receipt = dict(kind='TDB_CURRENT_NATIVE01_COPIED_DATA_PENDING_INDEPENDENT_ADMISSION',
            copySpecSha256=hashlib.sha256(raw).hexdigest(), sourceCommit=spec['sourceCommit'], compilerCommit=spec['compilerCommit'],
            leafPid=os.getpid(), leafParent=os.getppid(), guard=os.environ['ORIGO_GUARD'],
            argv=sys.argv, environment=dict(os.environ), copiedFiles=751, copiedBytes=spec['copiedBytes'], directories=spec['destinationDirectories'],
            files=[dict(path=r['destination'], bytes=r['bytes'], mode='0o644', sha256=r['sha256']) for r in rows],
            intervalThroughReadbackNs=time.monotonic_ns()-BEGAN,
            selfRawUsage={n:getattr(usage,n) for n in dir(usage) if n.startswith('ru_')},
            nativeExecuted=False, productQualified=False, admissionAccepted=False)
        write_json(ROOT / 'copied.dat', receipt, 262144)
        fd = os.open(ROOT, os.O_RDONLY | os.O_DIRECTORY)
        try: os.fsync(fd)
        finally: os.close(fd)
        after = time.monotonic_ns() - BEGAN; clock()
        print(json.dumps(dict(state='COPY_RECEIPT_FSYNCED', copiedFiles=751,
            receiptSha256=digest(ROOT / 'copied.dat'), elapsedThroughReceiptNs=after)), flush=True)
        clock(); return 0
    except BaseException as error:
        failed_usage=resource.getrusage(resource.RUSAGE_SELF)
        if created and ROOT.is_dir() and not ROOT.is_symlink() and ROOT.resolve() == ROOT and not (ROOT / 'failed.dat').exists():
            write_json(ROOT / 'failed.dat', dict(state='FIRST_DATA_PREPARATION_FAILURE', copiedFiles=copied,
                lastDestination=last, errorType=type(error).__name__, error=str(error)[:4096],
                elapsedNs=time.monotonic_ns()-BEGAN, selfRawUsage={n:getattr(failed_usage,n) for n in dir(failed_usage) if n.startswith('ru_')}, retry=False), 16384)
        raise


if __name__ == '__main__':
    try:
        sys.exit(main())
    except BaseException as error:
        if isinstance(error, SystemExit):
            raise
        traceback.print_exc(); sys.exit(70)
