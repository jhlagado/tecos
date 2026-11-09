"""Check inputs before any control family.
Only a separate root allocation can run it.
"""
import time
ENTRY_MONO = time.monotonic_ns()
ENTRY_BOOT = time.clock_gettime_ns(time.CLOCK_BOOTTIME)
ENTRY_WALL = time.time_ns()
import hashlib
import json
import os
from pathlib import Path
import resource
import stat
import sys

SOURCE = Path('/workspace/thorium/tools/qualification/romiso')
PYTHON = '/opt/tool/runtime/dependencies/python/bin/python3.12'
ENV = dict(PATH='/usr/bin:/bin', LANG='C.UTF-8', LC_ALL='C.UTF-8', TMPDIR='/tmp')
CAPS = {'worker.mjs':32768, 'launch.py':49152, 'offer.dat':2097152,
        'cases.dat':65536, 'readme.md':8192, 'tail.md':8192,
        'ops/pref.py':24576, 'ops/close.py':16384, 'ops/run.js':8192}
NAMES = {key:'/workspace/scratch/r814iso1.'+key for key in
         ('alc','pre','obs','out','err','met','wrk','hst','cls','tgz','idx')}
LIMIT = 629145600
TAIL = 8388608
DEADLINE = None


def need(ok, message):
    if not ok: raise ValueError(message)


def deadline():
    need(DEADLINE is not None and time.clock_gettime_ns(time.CLOCK_BOOTTIME)<DEADLINE,
         'original external interval')


def encoded(value):
    return (json.dumps(value,separators=(',',':'),allow_nan=False)+'\n').encode()


def file_bytes(path, maximum, expected=None, retain=True):
    before=path.lstat()
    identity=lambda s:(s.st_dev,s.st_ino,s.st_size,s.st_mode,s.st_nlink,s.st_mtime_ns,s.st_ctime_ns)
    need(stat.S_ISREG(before.st_mode) and 0<=before.st_size<=maximum and path.resolve()==path,
         'bounded plain input: '+str(path))
    fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    h=hashlib.sha256(); count=0; chunks=[]
    try:
        need(identity(before)==identity(os.fstat(fd)),'opened input identity')
        while True:
            block=os.read(fd,65536)
            if not block: break
            count+=len(block); need(count<=maximum,'full input EOF cap'); h.update(block)
            if retain: chunks.append(block)
        os.fsync(fd)
        need(count==before.st_size and identity(before)==identity(os.fstat(fd))==identity(path.lstat()) and
             path.resolve()==path,'stable full input EOF')
    finally: os.close(fd)
    row=dict(path=str(path),realpath=str(path),bytes=count,mode=oct(stat.S_IMODE(before.st_mode)),sha256=h.hexdigest())
    for key in ('realpath','bytes','mode','sha256'):
        if key in (expected or {}): need(row[key]==expected[key],'input binding '+key+': '+str(path))
    return b''.join(chunks) if retain else None,row


def sync_dir(path):
    fd=os.open(path,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
    try: os.fsync(fd)
    finally: os.close(fd)


def write(path, value, maximum):
    raw=encoded(value); need(len(raw)<=maximum,'complete record cap')
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
    try:
        rest=memoryview(raw)
        while rest:
            count=os.write(fd,rest); need(0<count<=len(rest),'positive complete record write'); rest=rest[count:]
        os.fsync(fd)
    finally: os.close(fd)
    _,row=file_bytes(path,maximum,dict(bytes=len(raw),mode='0o600',sha256=hashlib.sha256(raw).hexdigest()),False)
    sync_dir(path.parent)
    return row


def runtime_sets(runtime):
    for row in runtime['symlinks']:
        path=Path(row['path'])
        need(path.is_symlink() and os.readlink(path)==row['target'] and str(path.resolve())==row['realpath'],
             'runtime symlink')
    for name in runtime['absentPaths']: need(not os.path.lexists(name),'runtime absence')
    for tree in runtime['closedTrees']:
        root=Path(tree['path']); need(root.resolve()==root and stat.S_ISDIR(root.lstat().st_mode),'runtime root')
        files=set(); dirs_seen=set()
        for current,dirs,names in os.walk(root,followlinks=False):
            if Path(current)==root: dirs[:]=[n for n in dirs if n not in tree.get('excludedTopDirectories',[])]
            for name in dirs+names:
                path=Path(current)/name; mode=path.lstat().st_mode; relative=path.relative_to(root).as_posix()
                if stat.S_ISREG(mode): files.add(relative)
                elif stat.S_ISDIR(mode): dirs_seen.add(relative)
                else: raise ValueError('special runtime entry')
        need(files==set(tree['files']) and dirs_seen==set(tree['directories']),'complete scoped runtime census')


def main():
    global DEADLINE
    need(sys.executable==PYTHON and sys.flags.isolated and sys.flags.no_site and sys.dont_write_bytecode and
         dict(os.environ)==ENV and os.getcwd()=='/workspace/thorium','isolated cleared root operator')
    need(len(sys.argv)==2 and len(sys.argv[1].encode())<=16384,'bounded outside root context')
    context=json.loads(sys.argv[1])
    need(set(context)=={'kind','runtimeAuthority','rootAllocationCommit','packetCommit','offerSha256',
         'sourceAdmissionAccepted','combinedCommandAccepted','externalRootStartUtcMs'},'closed root context')
    need(context['kind']=='ROMISO_ROOT_OPERATOR_CONTEXT' and context['runtimeAuthority'] is True and
         context['sourceAdmissionAccepted'] is True and context['combinedCommandAccepted'] is True,
         'separate reviewed root authority required')
    for key,length in [('rootAllocationCommit',40),('packetCommit',40),('offerSha256',64)]:
        value=context[key]; need(isinstance(value,str) and len(value)==length and
             all(c in '0123456789abcdef' for c in value),'root identity '+key)
    utc=context['externalRootStartUtcMs']; need(type(utc) is int and utc>0,'original root UTC')
    prior=ENTRY_WALL-utc*1000000
    need(0<=prior<120000000000,'original entry correlation')
    root_boot=ENTRY_BOOT-prior; DEADLINE=root_boot+120000000000; deadline()
    raw,offer_row=file_bytes(SOURCE/'offer.dat',2097152,dict(sha256=context['offerSha256'],mode='0o644'))
    plan=json.loads(raw); del raw
    need(plan['runtimeAuthority'] is False and plan['commandReady'] is True,'reviewed source readiness only')
    need(plan['names']==NAMES and plan['allNames']==sorted(NAMES.values()),'exact fresh namespace')
    need(plan['cwd']=='/workspace/thorium' and plan['environment']==ENV and
         plan['lock']=='/workspace/.origo/heavy.lock','fixed original operator surface')
    need(sorted(p.name for p in SOURCE.iterdir())==plan['sourceTree']==
         ['cases.dat','launch.py','offer.dat','ops','readme.md','tail.md','worker.mjs'],'exact source root')
    ops=SOURCE/'ops'
    for path in (SOURCE,ops):
        need(path.resolve()==path and stat.S_ISDIR(path.lstat().st_mode) and
             stat.S_IMODE(path.lstat().st_mode)==0o755,'canonical0755 source directory')
    need(sorted(p.name for p in ops.iterdir())==plan['sourceOpsTree']==['close.py','pref.py','run.js'],
         'exact nested source tree')
    rows={}
    def add(row):
        key=row['path']; value={k:row[k] for k in ('path','realpath','bytes','mode','sha256')}
        if key in rows: need(rows[key]==value,'conflicting input identity')
        else: rows[key]=value
    for row in plan['members']+plan['historical18']+plan['hostRuntime']['members']: add(row)
    add(plan['hostRuntimeIdentity']); add(offer_row)
    maintained={str(SOURCE/name) for name in CAPS}
    need(maintained<=set(rows),'all nine maintained input identities')
    for name,maximum in CAPS.items():
        row=rows[str(SOURCE/name)]; need(row['mode']=='0o644' and row['bytes']<=maximum,'source mode/envelope')
    recipes=plan['externalRecipes']
    need(set(recipes)=={'pref','close','run'},'exact three recipe roles')
    for key,name in [('pref','pref.py'),('close','close.py'),('run','run.js')]:
        need(recipes[key]==rows[str(ops/name)],'same maintained recipe identity')
    observed=[]
    for row in rows.values():
        deadline(); _,actual=file_bytes(Path(row['path']),row['bytes'],row,False); observed.append(actual)
    runtime_raw,_=file_bytes(Path(plan['hostRuntimeIdentity']['path']),2097152,plan['hostRuntimeIdentity'])
    need(json.loads(runtime_raw)==plan['hostRuntime'],'same embedded/external runtime authority')
    runtime_sets(plan['hostRuntime'])
    for key,path in plan['hostContextPaths'].items():
        need(Path(path).read_text().strip()==plan['hostContext'][key],'same original host context')
    need(all(not os.path.lexists(path) for path in NAMES.values()) and
         not os.path.lexists(plan['lock']),'fresh actual names and shared slot')
    for name in NAMES.values():
        parent=Path(name).parent
        need(parent.resolve()==parent and stat.S_ISDIR(parent.lstat().st_mode),'plain actual parent')
    deadline(); os.umask(0o077)
    observation=dict(kind='ROMISO_ORIGINAL_ROOT_INPUT_OBSERVATION',runtimeAuthority=False,subjectExecuted=False,
        rootContext=context,hostContext=plan['hostContext'],distinctInputPaths=len(rows),members=observed,
        entryMonotonicNs=ENTRY_MONO,entryBoottimeNs=ENTRY_BOOT,entryWallNs=ENTRY_WALL,
        originalRootUtcMs=utc,correlatedOriginalRootBootNs=root_boot,externalDeadlineBootNs=DEADLINE,
        correlation='entryBoot - (entryWall - originalRootUtc); adjacent ordered samples, same boot',
        runtimeLinksTreesAbsencesVerified=True,freshNames=plan['allNames'],laterAllocationHashExcluded=True)
    obs=write(Path(NAMES['obs']),observation,2097152)
    projection=dict(kind='ROMISO_EXECUTION_ALLOCATION',runtimeAuthority=True,
        rootAllocationCommit=context['rootAllocationCommit'],packetCommit=context['packetCommit'],
        sourceAdmissionAccepted=True,combinedCommandAccepted=True,offerSha256=offer_row['sha256'],
        launcherSha256=rows[str(SOURCE/'launch.py')]['sha256'],externalRecipes=recipes,budget=plan['budget'])
    projection_sha=hashlib.sha256(encoded(projection)).hexdigest()
    own=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    need(0<own+TAIL<=LIMIT,'preflight SELF plus tail')
    pre=dict(kind='ROMISO_ORIGINAL_PREFLIGHT_COMPLETE',complete=True,runtimeAuthority=False,
        offerSha256=offer_row['sha256'],hostContext=plan['hostContext'],membersVerified=len(plan['members']),
        freshNames=plan['allNames'],runtimeTreeSetsVerified=True,allocationProjectionSha256=projection_sha,
        observationSha256=obs['sha256'],observationBytes=obs['bytes'],externalDeadlineBootNs=DEADLINE,
        externalStartEpochNs=utc*1000000,externalRootStartUtcMs=utc,entryMonotonicNs=ENTRY_MONO,
        entryBoottimeNs=ENTRY_BOOT,entryWallNs=ENTRY_WALL,selfPeakBytes=own,selfPlusTailBytes=own+TAIL,
        rootAllocationCommit=context['rootAllocationCommit'],packetCommit=context['packetCommit'])
    saved_pre=write(Path(NAMES['pre']),pre,32768)
    grant=dict(projection,rootProjectionSha256=projection_sha,preflightSha256=saved_pre['sha256'],
               preflightBytes=saved_pre['bytes'])
    saved_grant=write(Path(NAMES['alc']),grant,16384)
    deadline(); final_self=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    need(0<final_self+TAIL<=LIMIT,'final preflight SELF plus tail')
    summary=dict(kind='ROMISO_ROOT_PREFLIGHT_COMPLETE',complete=True,subjectExecuted=False,
        offerSha256=offer_row['sha256'],packetCommit=context['packetCommit'],rootAllocationCommit=context['rootAllocationCommit'],
        preflight=saved_pre,allocation=saved_grant,observation=obs,distinctInputs=len(rows),
        finalSelfBytes=final_self,finalSelfPlusTailBytes=final_self+TAIL,
        externalDeadlineBootNs=DEADLINE,originalRootUtcMs=utc,nativeQualification=False)
    text=json.dumps(summary,separators=(',',':'),allow_nan=False)
    need(len((text+'\n').encode())<=4096,'complete preflight summary cap')
    print(text,flush=True)


if __name__=='__main__':
    main()
