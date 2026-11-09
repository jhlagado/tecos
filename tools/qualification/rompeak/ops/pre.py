"""Check the frozen inputs before the
first diagnostic can claim its roots.
"""
import time
BEGAN = time.monotonic_ns()
import hashlib
import json
import os
from pathlib import Path
import resource
import stat
import sys

TOOL = Path('/workspace/thorium/tools/qualification/rompeak')
READY = Path('/workspace/scratch/rpkrdy1.dat')
OPERATOR = Path('/workspace/scratch/r814pk01')
PYTHON = '/opt/tool/runtime/dependencies/python/bin/python3.12'
ENV = dict(PATH='/usr/bin:/bin', LANG='C.UTF-8', LC_ALL='C.UTF-8', TMPDIR='/tmp')
SIZES = {'peak.mjs':32768, 'peak.py':49152, 'peak.dat':2097152,
         'ops/pre.py':16384, 'ops/close.py':16384, 'ops/run.js':8192, 'ops/check.py':8192}


def need(ok, message):
    if not ok: raise ValueError(message)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def file_bytes(path, maximum, expected, retain=True):
    before = path.lstat()
    need(stat.S_ISREG(before.st_mode) and before.st_size <= maximum and path.resolve() == path,
         'plain bounded source: '+str(path))
    fd = os.open(path, os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK)
    key = lambda s:(s.st_dev,s.st_ino,s.st_size,s.st_mode,s.st_nlink,s.st_mtime_ns,s.st_ctime_ns)
    h=hashlib.sha256(); count=0; chunks=[]
    try:
        need(key(os.fstat(fd)) == key(before), 'source open identity')
        while True:
            block=os.read(fd,65536)
            if not block: break
            count+=len(block); need(count<=maximum, 'source EOF cap'); h.update(block)
            if retain: chunks.append(block)
        need(count == before.st_size and key(before) == key(os.fstat(fd)) == key(path.lstat()),
             'stable complete source EOF')
    finally: os.close(fd)
    actual=dict(path=str(path),realpath=str(path),bytes=count,mode=oct(stat.S_IMODE(before.st_mode)),sha256=h.hexdigest())
    for field in ('realpath','bytes','mode','sha256'):
        if field in expected: need(actual[field] == expected[field], 'source binding '+field+': '+str(path))
    return b''.join(chunks) if retain else None, actual


def parse_file(path, maximum, expected):
    raw, row=file_bytes(path,maximum,expected)
    return json.loads(raw),row


def sync_dir(path):
    fd=os.open(path,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
    try: os.fsync(fd)
    finally: os.close(fd)


def exclusive_json(path, value, maximum):
    raw=(json.dumps(value,separators=(',',':'),allow_nan=False)+'\n').encode()
    need(len(raw)<=maximum,'complete record cap')
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
    try:
        rest=memoryview(raw)
        while rest:
            n=os.write(fd,rest); need(0<n<=len(rest),'positive complete record write'); rest=rest[n:]
        os.fsync(fd)
    finally: os.close(fd)
    _,row=file_bytes(path,maximum,dict(bytes=len(raw),sha256=sha(raw),mode='0o600'),False)
    return row


def runtime_sets(runtime):
    for link in runtime['symlinks']:
        p=Path(link['path'])
        need(p.is_symlink() and os.readlink(p)==link['target'] and str(p.resolve())==link['realpath'], 'runtime link')
    for name in runtime['absentPaths']: need(not os.path.lexists(name),'runtime absence: '+name)
    for tree in runtime['closedTrees']:
        root=Path(tree['path']); need(root.resolve()==root and stat.S_ISDIR(root.lstat().st_mode),'runtime root')
        files=set(); directories=set(); links=set()
        for current,dirs,names in os.walk(root,followlinks=False):
            if Path(current)==root: dirs[:]=[n for n in dirs if n not in tree.get('excludedTopDirectories',[])]
            for name in dirs+names:
                p=Path(current)/name; mode=p.lstat().st_mode; rel=p.relative_to(root).as_posix()
                if stat.S_ISREG(mode): files.add(rel)
                elif stat.S_ISDIR(mode): directories.add(rel)
                elif stat.S_ISLNK(mode): links.add(rel)
                else: raise ValueError('special runtime entry')
        need(files==set(tree['files']) and directories==set(tree['directories']) and
             links==set(tree.get('symlinks',[])), 'complete scoped runtime census')


def main():
    need(sys.executable==PYTHON and sys.flags.isolated and sys.flags.no_site and sys.dont_write_bytecode,
         'pinned isolated DATA interpreter')
    need(dict(os.environ)==ENV and os.getcwd()=='/workspace/thorium','cleared root operator context')
    need(len(sys.argv)==2 and len(sys.argv[1].encode())<=16384,'one bounded outside root frame')
    context=json.loads(sys.argv[1])
    need(set(context)=={'kind','issuedByRoot','runtimeAuthority','allocationCommit','packetCommit','readySha256'},
         'closed root context')
    need(context['kind']=='ROMPRICE_ROOT_OPERATOR_ALLOCATION' and context['issuedByRoot'] is True and
         context['runtimeAuthority'] is True,'separate root-issued authority required')
    for field,length in [('allocationCommit',40),('packetCommit',40),('readySha256',64)]:
        value=context[field]; need(isinstance(value,str) and len(value)==length and
            all(c in '0123456789abcdef' for c in value),'root identity '+field)
    ready,ready_row=parse_file(READY,16384,dict(sha256=context['readySha256'],mode='0o600'))
    need(ready['kind']=='ROMPRICE_OPERATOR_READINESS' and ready['ready'] is True and
         ready['sourceAdmitted'] is True and ready['runtimeAuthority'] is False and
         ready['packetCommit']==context['packetCommit'],'published readiness is not runtime authority')
    expected_paths={str(TOOL/name) for name in SIZES}
    need(len(ready['sources'])==7 and {r['path'] for r in ready['sources']}==expected_paths,'exact seven maintained files')
    rows={}; observed=[]
    def add(row):
        p=row['path']; normalized={k:row.get(k,p if k=='realpath' else None) for k in ('path','realpath','bytes','mode','sha256')}
        if p in rows: need(rows[p]==normalized,'conflicting source row')
        else: rows[p]=normalized
    for row in ready['sources']:
        name=str(Path(row['path']).relative_to(TOOL)); need(row['bytes']<=SIZES[name],'source envelope')
        add(row)
    bypath={r['path']:r for r in ready['sources']}
    descriptor,descriptor_row=parse_file(TOOL/'peak.dat',2097152,bypath[str(TOOL/'peak.dat')])
    need(descriptor['completeImplementation'] is True and descriptor['runtimeAuthority'] is False,
         'exact reviewed readiness projection required')
    native_row=descriptor['design']['originalNativePlan']
    need(native_row==ready['oldNativePlan'],'old manifest declared identity')
    native,native_observed=parse_file(Path(native_row['path']),2097152,native_row); add(native_row)
    runtime_ref=native['hostRuntimeIdentity']
    runtime,runtime_row=parse_file(Path(runtime_ref['path']),2097152,runtime_ref); add(runtime_ref)
    need(runtime==native['hostRuntime'],'same embedded and external runtime authority')
    for row in native['members']+runtime['members']+descriptor['sourceRows']+descriptor['design']['protected18']:
        add(row)
    for row in descriptor['design']['sourceReferences']: add(row)
    for row in descriptor['design']['projection']['copySources']: add(row['source'])
    add(ready_row)
    need(len(native['members'])==1307 and len(rows)==ready['distinctInputCount'],'complete frozen input count')
    for row in rows.values():
        _,actual=file_bytes(Path(row['path']),row['bytes'],row,False); observed.append(actual)
    runtime_sets(runtime)
    for name,p in native['hostContextPaths'].items():
        need(Path(p).read_text().strip()==native['hostContext'][name],'host context '+name)
    need(native['hostContext']==ready['hostContext'],'original host clock context')
    operator_names={Path(v['path']) for v in descriptor['design']['rootOutputPaths'].values()}
    for arm in descriptor['design']['arms']:
        need(not os.path.lexists(arm['root']),'fresh arm root')
        operator_names.update(Path(p) for p in arm['raw'].values())
    operator_names.update(Path(p) for p in ready['operatorCaptures'])
    need(ready['operatorCaptures']==['/workspace/scratch/rpktool1.out','/workspace/scratch/rpktool1.err'],
         'exact full operator captures')
    need(not os.path.lexists(OPERATOR) and all(not os.path.lexists(p) for p in operator_names),'fresh original names')
    need(OPERATOR.parent.resolve()==OPERATOR.parent and stat.S_ISDIR(OPERATOR.parent.lstat().st_mode),'plain operator parent')
    os.umask(0o077); OPERATOR.mkdir(mode=0o700); sync_dir(OPERATOR.parent)
    need(stat.S_IMODE(OPERATOR.lstat().st_mode)==0o700,'private operator root')
    own=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    need(0<own+8388608<=629145600,'sequential DATA SELF plus tail')
    pre=dict(kind='ROMPRICE_ROOT_DATA_HOST_PREFLIGHT',runtimeAuthority=False,
        completedBeforePythonLaunch=True,descriptorSha256=descriptor_row['sha256'],descriptorBytes=descriptor_row['bytes'],
        allMemberBytesModesRealpathsVerified=True,allRuntimeLinksTreesAndAbsencesVerified=True,freshNamesVerified=True,
        hostContext=native['hostContext'],externalEntryMonotonicNs=BEGAN,dataSelfPeakBytes=own,
        dataSelfPlusTailBytes=own+8388608,packetCommit=context['packetCommit'],rootAllocationCommit=context['allocationCommit'],
        readyFrameSha256=context['readySha256'],members=observed,laterAllocationHashExcluded=True)
    pre_path=Path(descriptor['design']['rootOutputPaths']['preflight']['path'])
    pre_row=exclusive_json(pre_path,pre,2097152)
    grant=dict(kind='ROMPRICE_EXECUTION_ALLOCATION',state='ISSUED_BY_ROOT',actualAuthority=True,sourceAdmission=True,
        originalPreflightPassed=True,publicationCommit=context['packetCommit'],rootAllocationCommit=context['allocationCommit'],
        descriptorSha256=descriptor_row['sha256'],descriptorBytes=descriptor_row['bytes'],
        workerSha256=bypath[str(TOOL/'peak.mjs')]['sha256'],outerSha256=bypath[str(TOOL/'peak.py')]['sha256'],
        originalPreflightSha256=pre_row['sha256'],originalPreflightBytes=pre_row['bytes'],
        originalExternalEntryNs=str(BEGAN),arms=[a['root'] for a in descriptor['design']['arms']],
        readyFrameSha256=context['readySha256'])
    grant_row=exclusive_json(Path(descriptor['design']['rootOutputPaths']['allocation']['path']),grant,16384)
    sync_dir(OPERATOR)
    end_own=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    need(0<end_own+8388608<=629145600 and time.monotonic_ns()-BEGAN<120000000000,'complete DATA endpoint')
    summary=dict(kind='ROMPRICE_ORIGINAL_PREFLIGHT_COMPLETE',subjectExecuted=False,members=len(rows),
        preflight=pre_row,grant=grant_row,originalEntryMonotonicNs=str(BEGAN),finalDataSelfPeakBytes=end_own,
        finalDataSelfPlusTailBytes=end_own+8388608,readyFrameSha256=context['readySha256'],nativeQualification=False)
    encoded=json.dumps(summary,separators=(',',':'),allow_nan=False)
    need(len((encoded+'\n').encode())<=4096,'bounded complete DATA summary')
    print(encoded,flush=True)


if __name__=='__main__':
    main()
