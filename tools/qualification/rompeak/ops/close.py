"""Close captures intact."""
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
ROOT = Path('/workspace/scratch/r814pk01')
ENV = dict(PATH='/usr/bin:/bin', LANG='C.UTF-8', LC_ALL='C.UTF-8', TMPDIR='/tmp')
PYTHON = '/opt/tool/runtime/dependencies/python/bin/python3.12'
TAIL = 8388608
LIMIT = 629145600
ROWS=[]; ERRORS=[]; ABSENT=[]; TOTAL=0

def need(ok, message):
    if not ok: raise ValueError(message)

def identity(s):
    return (s.st_dev,s.st_ino,s.st_size,s.st_mode,s.st_nlink,s.st_mtime_ns,s.st_ctime_ns)

def read(path, maximum, expected=None, retain=True, durable=False):
    global TOTAL
    before=path.lstat()
    need(path.resolve()==path and stat.S_ISREG(before.st_mode) and before.st_nlink==1 and
         0<=before.st_size<=maximum,'file: '+str(path))
    fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    h=hashlib.sha256(); count=0; chunks=[]
    try:
        need(identity(os.fstat(fd))==identity(before),'open identity')
        while True:
            block=os.read(fd,65536)
            if not block: break
            count+=len(block); need(count<=maximum,'EOF cap'); h.update(block)
            if retain: chunks.append(block)
        if durable: os.fsync(fd)
        need(count==before.st_size and identity(before)==identity(os.fstat(fd))==identity(path.lstat()) and
             path.resolve()==path,'stable EOF')
    finally: os.close(fd)
    row=dict(path=str(path),realpath=str(path),bytes=count,mode=oct(stat.S_IMODE(before.st_mode)),sha256=h.hexdigest())
    for field in ('realpath','bytes','mode','sha256'):
        if field in (expected or {}): need(row[field]==expected[field],'binding '+field)
    if durable:
        TOTAL+=count; need(TOTAL<=298223462,'102-file payload cap')
        ROWS.append(row)
    return b''.join(chunks) if retain else None,row

def parsed(path, maximum, expected=None):
    raw,row=read(path,maximum,expected)
    return json.loads(raw),row

def sync_dir(path):
    fd=os.open(path,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
    try: os.fsync(fd)
    finally: os.close(fd)

def write(path, value, maximum):
    raw=(json.dumps(value,separators=(',',':'),allow_nan=False)+'\n').encode()
    need(len(raw)<=maximum,'record bound')
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
    try:
        rest=memoryview(raw)
        while rest:
            n=os.write(fd,rest); need(0<n<=len(rest),'positive write'); rest=rest[n:]
        os.fsync(fd)
    finally: os.close(fd)
    _,row=read(path,maximum,dict(bytes=len(raw),sha256=hashlib.sha256(raw).hexdigest(),mode='0o600'))
    return row

def error(path, value):
    need(len(ERRORS)<128,'error cap')
    ERRORS.append(dict(path=str(path),error=type(value).__name__+': '+str(value)[:512]))

def runtime_check(runtime):
    for row in runtime['symlinks']:
        p=Path(row['path'])
        need(p.is_symlink() and os.readlink(p)==row['target'] and str(p.resolve())==row['realpath'],'runtime link')
    for name in runtime['absentPaths']: need(not os.path.lexists(name),'runtime absence')
    for tree in runtime['closedTrees']:
        root=Path(tree['path']); need(root.resolve()==root and stat.S_ISDIR(root.lstat().st_mode),'plain runtime root')
        files=set(); directories=set()
        for current,dirs,names in os.walk(root,followlinks=False):
            if Path(current)==root: dirs[:]=[n for n in dirs if n not in tree.get('excludedTopDirectories',[])]
            for name in dirs+names:
                p=Path(current)/name; mode=p.lstat().st_mode; rel=p.relative_to(root).as_posix()
                if stat.S_ISREG(mode): files.add(rel)
                elif stat.S_ISDIR(mode): directories.add(rel)
                else: raise ValueError('special scoped runtime entry')
        need(files==set(tree['files']) and directories==set(tree['directories']),'runtime census')

def main():
    need(sys.executable==PYTHON and sys.flags.isolated and sys.flags.no_site and sys.dont_write_bytecode and
         dict(os.environ)==ENV and os.getcwd()=='/workspace/thorium','root interpreter')
    need(len(sys.argv)==2 and len(sys.argv[1].encode())<=65536,'root history bound')
    state=json.loads(sys.argv[1]); phase=state['phase']
    need(phase in ('PREFLIGHT_FAILED','SUBJECT_TERMINAL'),'terminal phase')
    reference=state.get('kind')=='ROMPRICE_FAILURE_CLOSURE_REFERENCE'
    if reference:
        need(state['historyInline'] is False and state['fullHistoryRootStore']=='rpkAutomaticActual' and
             state['fullHistoryBytes']>65536,'history reference')
        history=[state['terminalWitness']]
    else: history=state['runtime'] if phase=='SUBJECT_TERMINAL' else state['preflight']
    need(history and type(history[-1].get('exit_code')) is int,'terminal required')
    context=state['rootContext']
    need(context['issuedByRoot'] is True and context['runtimeAuthority'] is True,'root context')
    ready,_=parsed(READY,16384,dict(sha256=context['readySha256'],mode='0o600'))
    need(ready['packetCommit']==context['packetCommit'] and state['acceptance'] is False and
         state['logicalSlotReleased'] is False,'packet identity')
    source_rows={r['path']:r for r in ready['sources']}
    need(len(source_rows)==7 and str(TOOL/'ops/close.py') in source_rows,'seven sources')
    for row in source_rows.values(): read(Path(row['path']),row['bytes'],row,False)
    packet,_=parsed(TOOL/'peak.dat',2097152,source_rows[str(TOOL/'peak.dat')]); design=packet['design']
    need(packet['completeImplementation'] is True and packet['runtimeAuthority'] is False,'readiness projection')
    paths=design['rootOutputPaths']; pre=None; receipt=None; report=None; marker=None
    expected={Path(row['path']):row['maximumBytes'] for row in paths.values()}
    captures=[Path(p) for p in ready['operatorCaptures']]
    need(captures==[ROOT.parent/'rpktool1.out',ROOT.parent/'rpktool1.err'],'capture names')
    expected.update({p:4194304 for p in captures})
    roots=[ROOT]+[Path(a['root']) for a in design['arms']]
    for arm in design['arms']:
        for row in arm['projection']: expected[Path(row['destination'])]=row['source']['bytes']
        for name in arm['originalContractOutputs']: expected[Path(name)]=16777216
        expected[Path(arm['journal'])]=65536
        for key,name in arm['raw'].items(): expected[Path(name)]=65536 if key=='guard' else 4194304
    need(len(expected)==102,'file inventory')
    directories=set(roots)
    for p in expected:
        for root in roots:
            if p.is_relative_to(root):
                q=p.parent
                while q.is_relative_to(root):
                    directories.add(q)
                    if q==root: break
                    q=q.parent
    need(len(directories)==20,'directory inventory')
    if os.path.lexists(ROOT):
        need(ROOT.resolve()==ROOT and stat.S_ISDIR(ROOT.lstat().st_mode) and
             stat.S_IMODE(ROOT.lstat().st_mode)==0o700,'operator root')
        write(Path(paths['history']['path']),state,1048576)
    else:
        need(phase=='PREFLIGHT_FAILED','missing subject root')
    for p,cap in expected.items():
        if p==Path(paths['closure']['path']):
            need(not os.path.lexists(p),'fresh closure record'); continue
        if not os.path.lexists(p): ABSENT.append(str(p)); continue
        try: read(p,cap,dict(mode='0o600'),False,True)
        except BaseException as exc: error(p,exc)
    for root in roots:
        if not os.path.lexists(root): continue
        try:
            for current,dirs,names in os.walk(root,followlinks=False):
                p=Path(current)
                need(p in directories and p.resolve()==p and stat.S_ISDIR(p.lstat().st_mode) and
                     stat.S_IMODE(p.lstat().st_mode)==0o700,'private directory')
                for name in dirs: need(p/name in directories,'extra directory')
                for name in names: need(p/name in expected,'extra file')
            for p in sorted((d for d in directories if d.is_relative_to(root)),key=lambda p:-len(p.parts)):
                if os.path.lexists(p): sync_dir(p)
        except BaseException as exc: error(root,exc)
    reasons=['FULL_HISTORY_INTERFACE_EXCEEDED'] if reference else []
    try:
        pre,pre_row=parsed(Path(paths['preflight']['path']),2097152,dict(mode='0o600'))
        grant,_=parsed(Path(paths['allocation']['path']),16384,dict(mode='0o600'))
        need(grant['rootAllocationCommit']==context['allocationCommit'] and
             grant['publicationCommit']==context['packetCommit'] and grant['actualAuthority'] is True and
             grant['originalPreflightSha256']==pre_row['sha256'] and grant['originalPreflightBytes']==pre_row['bytes'] and
             grant['descriptorSha256']==source_rows[str(TOOL/'peak.dat')]['sha256'] and
             pre['readyFrameSha256']==context['readySha256'],'authority joins')
        for row in pre['members']: read(Path(row['path']),row['bytes'],row,False)
        native,_=parsed(Path(design['originalNativePlan']['path']),2097152,design['originalNativePlan'])
        runtime_check(native['hostRuntime'])
        for key,path in native['hostContextPaths'].items():
            need(Path(path).read_text().strip()==native['hostContext'][key],'host context')
        need(pre['hostContext']==native['hostContext']==ready['hostContext'],'host')
        need(int(grant['originalExternalEntryNs'])==pre['externalEntryMonotonicNs']<=BEGAN,'origin')
    except BaseException as exc:
        error(ROOT,exc); reasons.append('SOURCE_PREFLIGHT_OR_GRANT_JOIN')
    if phase!='SUBJECT_TERMINAL': reasons.append('PREFLIGHT_FAILED_NO_SUBJECT')
    else:
        try:
            need(not reference and history[-1]['exit_code']==state['runtimeExitCode']==0,'owner zero')
            elapsed_ms=state['runtimeTerminalUtcMs']-state['runtimeStartUtcMs']
            need(0<=elapsed_ms<118000,'owner 118 seconds')
            receipt,receipt_row=parsed(Path(paths['outerReceipt']['path']),65536,dict(mode='0o600'))
            report,report_row=parsed(Path(paths['report']['path']),262144,dict(mode='0o600'))
            waits,waits_row=parsed(Path(paths['waits']['path']),131072,dict(mode='0o600'))
            need(all(receipt['report'][k]==report_row[k] for k in receipt['report']) and
                 all(receipt['waits'][k]==waits_row[k] for k in receipt['waits']),'receipt bindings')
            need(receipt['state']=='PAIR_DATA_RETAINED_PENDING_OUTSIDE_JUDGEMENT' and
                 receipt['reportStateAtWrite']==report['state']=='PAIR_OBSERVATIONS_RETAINED_PENDING_FINALISATION' and
                 receipt['terminalCandidate']==0 and receipt['terminalIsProvisional'] is True and
                 receipt['actualToolReturnStillRequired'] is True and receipt['completedArms']==2 and
                 not receipt['failureReasons'] and not receipt['finalisationFailures'] and
                 not report['finalisationFailuresAtWrite'] and not report['held'] and not report['signals'] and
                 report['waitsAllConsumed'] is True and report['resourceReleaseAccepted'] is False,
                 'normal state')
            raw,_=read(captures[0],4194304,dict(mode='0o600'))
            need(raw.endswith(b'\n'),'marker LF')
            lines=raw.decode().splitlines(); markers=[json.loads(line) for line in lines]
            need(len(markers)==1,'sole marker')
            marker=markers[0]
            need(len(raw)<=4096 and marker['kind']=='ROMPRICE_OUTER_FINAL_TAIL' and
                 marker['state']==marker['receiptState']==receipt['state'] and all(marker['receipt'][k]==receipt_row[k] for k in marker['receipt']) and
                 not marker['failureReasons'] and marker['terminalCandidate']==0 and
                 marker['terminalIsProvisional'] is True and marker['actualToolReturnStillRequired'] is True,
                 'marker joins')
            stderr,_=read(captures[1],4194304,dict(mode='0o600')); need(not stderr,'empty stderr')
            need(waits==report['waits'] and len(waits)==2,'two waits')
            for spec,arm,wait in zip(design['arms'],report['arms'],waits,strict=True):
                need(arm['arm']==spec['arm'] and arm['specificWait']==wait and wait['rawStatus']==0 and
                     wait['identity']['state']=='Z' and wait['identity']['cmdlineHex']=='' and
                     wait['rusage']['ru_maxrss']>0,'specific wait')
                obs=arm['observations']
                need(len(obs)==18 and [o['ordinal'] for o in obs]==list(range(18)) and
                     all(o['arm']==spec['arm'] for o in obs),'two-arm observations')
                guard=arm['guard']; need(len(guard)==2 and [g['event'] for g in guard]==['start','end'] and
                     guard[-1]['code']==0 and guard[0]['waitedSeconds']==0 and
                     all(g['limitMB']==600 and g['heapMB']==64 and g['name']=='p5-rompeak-'+spec['arm']+'01'
                         for g in guard),'guard rows')
                for row in arm['captures']: read(Path(row['path']),row['bytes'],row,False)
                guard_raw,_=read(Path(spec['raw']['guard']),65536,dict(mode='0o600'))
                need([json.loads(line) for line in guard_raw.splitlines()]==guard,'guard binding')
        except BaseException as exc:
            reasons.append(type(exc).__name__+': '+str(exc)[:512])
    own=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    pre_peak=(state.get('preflightSummary') or {}).get('finalDataSelfPeakBytes',0) if pre else 0
    price=None
    if receipt is not None:
        try:
            o=receipt['launcherSelfPeakBytes']; t=receipt['descendantPeakBytes']
            need(type(o) is int and type(t) is int and o>0 and t>0,'price units')
            need(receipt['conservativeBytes']==o+4*t+TAIL,'price formula')
            price=max(o+4*t+TAIL,pre_peak+TAIL,own+TAIL)
        except BaseException as exc: error(ROOT,exc)
    if price is None or price>LIMIT: reasons.append('WHOLE_PRICE_UNPROVEN_OR_EXCEEDED')
    if TOTAL+262144>298223462: reasons.append('CLOSURE_WITNESS_RESERVE_EXCEEDED')
    if ERRORS: reasons.append('CAPTURE_OR_SOURCE_ERRORS')
    if ABSENT: reasons.append('PARTIAL_ABSENT_OUTPUTS')
    elapsed=time.monotonic_ns()-pre['externalEntryMonotonicNs'] if pre else None
    if elapsed is None or not 0<=elapsed<120000000000: reasons.append('ORIGINAL_120_UNPROVEN_OR_EXCEEDED')
    value=dict(kind='ROMPRICE_ROOT_CAPTURE_CLOSURE_REVIEW_REQUIRED',originalRootState=state,
        closureEntryMonotonicNs=BEGAN,rows=ROWS,absent=ABSENT,errors=ERRORS,totalCaptureBytes=TOTAL,
        originalElapsedThroughAuditNs=elapsed,closureSelfPeakBytes=own,preflightSelfPeakBytes=pre_peak,
        containingPriceBytes=price,formula='max(O+4*max(T_off,T_on)+8388608,preSELF+8388608,closeSELF+8388608)',
        normalCandidate=not reasons,normalFailureReasons=reasons,
        acceptance=False,logicalSlotReleased=False,nativeQualification=False,actualFinalToolReturnStillRequired=True)
    saved=None
    if os.path.lexists(ROOT):
        saved=write(Path(paths['closure']['path']),value,262144); sync_dir(ROOT)
    sync_dir(ROOT.parent)
    final_own=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    final_elapsed=time.monotonic_ns()-pre['externalEntryMonotonicNs'] if pre else None
    final_price=max(price,final_own+TAIL) if price is not None else None
    summary=dict(state='ROMPRICE_CAPTURES_CLOSED_REVIEW_REQUIRED',closure=saved,errors=len(ERRORS),absent=len(ABSENT),
        finalCaptureBytes=TOTAL+(saved['bytes'] if saved else 0),
        finalSequentialClosureBytes=final_own+TAIL,
        normalCandidate=not reasons and TOTAL+(saved['bytes'] if saved else 0)<=298223462 and
            final_price is not None and final_price<=LIMIT and final_elapsed is not None and
            0<=final_elapsed<120000000000,finalContainingPriceBytes=final_price,
        finalOriginalElapsedNs=final_elapsed,finalClosureSelfPeakBytes=final_own,
        acceptance=False,logicalSlotReleased=False,nativeQualification=False)
    encoded=json.dumps(summary,separators=(',',':'),allow_nan=False)
    need(len((encoded+'\n').encode())<=4096,'closure summary bound')
    print(encoded,flush=True)


if __name__=='__main__':
    main()
