"""Reject a changed checking manifest
before its rules can be used.
"""
import hashlib
import json
import os
from pathlib import Path
import stat
import sys
import types

OWNER = Path('/workspace/thorium/tools/qualification/rompeak/peak.py')
OWNER_HASH = 'dde1e2e792032e2e534a3c54a7c13919d92173dc777182e4128efd6024cefdc9'
OLD_PLAN = Path('/workspace/thorium/tdb/test/dbe53/romplan.dat')
PLAN_HASH = '3c8c065595cc04c42ee4530f954da54f7914e6c207e57b25f67da0af1cfba61b'
PLAN_BYTES = 1050391
WORK = Path('/workspace/scratch/rpkctl1.wrk')
PYTHON = '/opt/tool/runtime/dependencies/python/bin/python3.12'


def need(condition, message):
    if not condition:
        raise AssertionError(message)


# Authenticate import and fixture intake.
# The cases call the real owner reader.
def intake(path, maximum, expected_hash, mode):
    before = path.lstat()
    need(stat.S_ISREG(before.st_mode) and before.st_nlink == 1 and before.st_size <= maximum and
         stat.S_IMODE(before.st_mode) == mode and path.resolve() == path, 'bounded canonical input')
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    try:
        opened = os.fstat(fd)
        need((opened.st_dev, opened.st_ino) == (before.st_dev, before.st_ino), 'opened input identity')
        chunks = []; count = 0; h = hashlib.sha256()
        while True:
            block = os.read(fd, 65536)
            if not block: break
            count += len(block); need(count <= maximum, 'complete intake cap')
            chunks.append(block); h.update(block)
        after = os.fstat(fd); named = path.lstat()
        fields = lambda v: (v.st_dev, v.st_ino, v.st_size, v.st_mode, v.st_nlink, v.st_mtime_ns, v.st_ctime_ns)
        need(fields(before) == fields(after) == fields(named) and count == before.st_size,
             'complete stable input EOF')
        need(h.hexdigest() == expected_hash, 'authenticated input hash')
        return b''.join(chunks)
    finally:
        os.close(fd)


def put(path, raw, mode):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, mode)
    try:
        os.fchmod(fd, mode); offset = 0
        while offset < len(raw):
            n = os.write(fd, raw[offset:])
            need(0 < n <= len(raw) - offset, 'complete positive write'); offset += n
        os.fsync(fd)
    finally:
        os.close(fd)
    need(intake(path, len(raw), hashlib.sha256(raw).hexdigest(), mode) == raw, 'fixture readback')


def expected(path):
    return dict(path=str(path), realpath=str(path), bytes=PLAN_BYTES, mode='0o644', sha256=PLAN_HASH)


def main():
    need(sys.executable == PYTHON and sys.flags.isolated and sys.flags.no_site and sys.dont_write_bytecode,
         'pinned isolated interpreter with no bytecode writes')
    need(sys.argv == [str(Path(__file__).resolve())] and os.getcwd() == '/workspace/thorium', 'closed invocation')
    need(os.environ.get('NODE_OPTIONS') == '--max-old-space-size=64' and
         os.environ.get('ORIGO_GUARD', '').isdigit() and
         int(os.environ['ORIGO_GUARD']) == os.getppid(), 'actual shared guard')
    owner_raw = intake(OWNER, 49152, OWNER_HASH, 0o644)
    original = intake(OLD_PLAN, 2097152, PLAN_HASH, 0o644)
    need(len(owner_raw) == 46373 and len(original) == PLAN_BYTES, 'fixed source lengths')
    owner = types.ModuleType('rompeak_identity_control_owner')
    owner.__file__ = str(OWNER)
    exec(compile(owner_raw, str(OWNER), 'exec'), owner.__dict__)
    need(owner.PLAN is None and owner.PEAK is None and owner.DIRECT is None and
         owner.LAUNCH_STARTED is False, 'owner imported without main or launch')
    parsed = json.loads(original)
    old_hash = parsed['expected']['romSha256']
    need(isinstance(old_hash, str) and len(old_hash) == 64 and
         all(c in '0123456789abcdef' for c in old_hash), 'original ROM field')
    needle = ('"romSha256": "' + old_hash + '"').encode()
    need(original.count(needle) == 1, 'one exact mutation field')
    offset = original.index(needle) + len(b'"romSha256": "') + 63
    changed = bytearray(original); changed[offset] = ord('0' if old_hash[-1] != '0' else '1')
    mutant = bytes(changed)
    parsed['expected']['romSha256'] = old_hash[:-1] + chr(changed[offset])
    need(len(mutant) == PLAN_BYTES and json.loads(mutant) == parsed and
         sum(a != b for a, b in zip(original, mutant)) == 1, 'one valid JSON hex edit')
    need(WORK.parent.resolve() == WORK.parent and stat.S_ISDIR(WORK.parent.lstat().st_mode), 'plain work parent')
    os.umask(0o077); WORK.mkdir(mode=0o700)
    need(WORK.resolve() == WORK and stat.S_IMODE(WORK.lstat().st_mode) == 0o700, 'fresh private work directory')
    base, changed_path = WORK/'base.dat', WORK/'mutant.dat'
    put(base, original, 0o644); put(changed_path, mutant, 0o644)
    raw, frame = owner.authority_bytes(base, 2097152, expected(base))
    need(raw == original and frame['bytes'] == PLAN_BYTES and frame['sha256'] == PLAN_HASH,
         'actual helper accepts the complete baseline')
    cases = [dict(id='BASELINE_IDENTITY', passed=True, actualFrame=frame)]
    try:
        owner.authority_bytes(changed_path, 2097152, expected(changed_path))
    except ValueError as error:
        need(str(error) == 'authority binding: sha256', 'specific identity refusal, not another failure')
        cases.append(dict(id='VALID_JSON_HASH_EDIT', passed=True,
                          exceptionType=type(error).__name__, error=str(error)))
    else:
        raise AssertionError('actual helper accepted the changed manifest')
    need(owner.PLAN is None and owner.PEAK is None and owner.DIRECT is None and
         owner.LAUNCH_STARTED is False, 'no owner main or native launch')
    need(intake(OLD_PLAN, 2097152, PLAN_HASH, 0o644) == original and
         intake(OWNER, 49152, OWNER_HASH, 0o644) == owner_raw, 'original inputs unchanged')
    result = dict(kind='ROMPRICE_AUTHORITY_HELPER_CONTROL', cases=cases, ownerSha256=OWNER_HASH,
                  oldPlanSha256=PLAN_HASH, sourceImportExecuted=True, ownerMainCalled=False,
                  nativeApiCalled=False, nativeQualified=False, fullOwnerLaunchQualified=False)
    blob = (json.dumps(result, separators=(',', ':'), allow_nan=False) + '\n').encode()
    need(len(blob) <= 16384, 'complete result cap')
    put(WORK/'result.dat', blob, 0o600)
    fd = os.open(WORK, os.O_RDONLY | os.O_DIRECTORY | os.O_NOFOLLOW)
    try: os.fsync(fd)
    finally: os.close(fd)
    print(json.dumps(dict(kind=result['kind'], cases=2, passed=True, nativeQualified=False,
                         resultSha256=hashlib.sha256(blob).hexdigest())), flush=True)


if __name__ == '__main__':
    main()
