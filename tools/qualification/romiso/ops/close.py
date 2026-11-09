"""Close failed and complete captures."""
import time
import hashlib
import json
import os
from pathlib import Path
import resource
import stat
import sys
from types import SimpleNamespace as R

SOURCE = Path('/workspace/thorium/tools/qualification/romiso')
ROOT = Path('/workspace/scratch/r814iso1.wrk')
NAMES={k:'/workspace/scratch/r814iso1.'+k for k in
       ('alc','pre','obs','out','err','met','wrk','hst','cls','tgz','idx')}
COLD=dict(acceptance=False,logicalSlotReleased=False,nativeQualification=False)
ENV = dict(PATH='/usr/bin:/bin', LANG='C.UTF-8', LC_ALL='C.UTF-8', TMPDIR='/tmp')
TAIL=8388608; LIMIT=629145600; PAYLOAD=1383448576
ROWS=[]; ERRORS=[]; ABSENT=[]; TOTAL=0

def need(ok, message):
    if not ok: raise ValueError(message)

def same(record, **want):
    record=vars(record)
    return all(type(record.get(k)) is type(v) and record[k]==v for k,v in want.items())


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
        TOTAL+=count; need(TOTAL<=PAYLOAD,'payload cap')
        ROWS.append(row)
    return b''.join(chunks) if retain else None,row

def json_lines(path, cap, line_cap):
    fd=os.open(path,os.O_RDONLY|os.O_NOFOLLOW|os.O_NONBLOCK)
    try:
        before=os.fstat(fd); h=hashlib.sha256(); count=0
        with os.fdopen(fd,'rb',closefd=False) as stream:
            while True:
                line=stream.readline(line_cap+2)
                if not line: break
                count+=len(line); h.update(line)
                need(count<=cap and len(line)<=line_cap+1 and line.endswith(b'\n'),'JSONL cap/LF')
                yield json.loads(line)
        actual=next(r for r in ROWS if r['path']==str(path))
        need(identity(before)==identity(os.fstat(fd))==identity(path.lstat()) and
         count==actual['bytes'] and h.hexdigest()==actual['sha256'],'full stable JSONL')
    finally: os.close(fd)

def parsed(path, cap, expected=None):
    raw,row=read(path,cap,expected)
    return R(**json.loads(raw)),row

def sync_dir(path):
    fd=os.open(path,os.O_RDONLY|os.O_DIRECTORY|os.O_NOFOLLOW)
    try: os.fsync(fd)
    finally: os.close(fd)

def write_raw(path, raw, cap):
    need(len(raw)<=cap,'record cap')
    fd=os.open(path,os.O_WRONLY|os.O_CREAT|os.O_EXCL|os.O_NOFOLLOW,0o600)
    try:
        rest=memoryview(raw)
        while rest:
            n=os.write(fd,rest); need(0<n<=len(rest),'positive write'); rest=rest[n:]
        os.fsync(fd)
    finally: os.close(fd)
    _,row=read(path,cap,dict(bytes=len(raw),mode='0o600',sha256=hashlib.sha256(raw).hexdigest()))
    return row

def error(path, value):
    need(len(ERRORS)<256,'error count cap')
    ERRORS.append(dict(path=str(path),error=type(value).__name__+': '+str(value)[:512]))

def row_join(offered, actual):
    return set(offered)=={'path','bytes','mode','sha256'} and all(offered[k]==actual[k] for k in offered)


def main():
    need(sys.flags.isolated and sys.flags.no_site and sys.dont_write_bytecode and
     dict(os.environ)==ENV and os.getcwd()=='/workspace/thorium','operator flags')
    need(len(sys.argv)==2 and len(sys.argv[1].encode())<=65536,'argument')
    raw_state=(sys.argv[1]+'\n').encode(); state=R(**json.loads(sys.argv[1])); phase=state.phase
    need(phase in ('PREFLIGHT_FAILED','SUBJECT_TERMINAL'),'terminal phase')
    ref=getattr(state,'kind',None)=='ROMISO_FAILURE_CLOSURE_REFERENCE'
    if ref:
        need(state.historyInline is False and state.fullHistoryRootStore=='romisoAutomaticActual' and
         state.fullHistoryBytes>65536,'reference')
        history=[state.terminalWitness]
    else: history=state.runtime if phase=='SUBJECT_TERMINAL' else state.preflight
    need(history and type(history[-1].get('exit_code')) is int,'terminal required')
    ctx=R(**state.rootContext)
    allocation=ctx.rootAllocationCommit; packet=ctx.packetCommit; utc=ctx.externalRootStartUtcMs
    need(same(ctx,kind='ROMISO_ROOT_OPERATOR_CONTEXT',runtimeAuthority=True,
        sourceAdmissionAccepted=True,combinedCommandAccepted=True) and
        same(state,acceptance=False,logicalSlotReleased=False),'context')
    names=NAMES; plan=None
    limits={Path(names[k]):cap for k,cap in [('alc',16384),('pre',32768),('obs',2097152),('out',4194304),
        ('err',4194304),('met',65536),('hst',8388608),('cls',262144)]}
    leaf_caps={'out.dat':4194304,'err.dat':4194304,'guard.dat':65536,'phase.dat':262144}
    limits.update({ROOT/('l'+str(n).zfill(6))/f:c for n in range(1,157) for f,c in leaf_caps.items()})
    for name,cap in [('wait.dat',2097152),('result.dat',262144),('audit.dat',2097152)]: limits[ROOT/name]=cap
    dirs_ok={ROOT}|{ROOT/('l'+str(n).zfill(6)) for n in range(1,157)}
    hst=write_raw(Path(names['hst']),raw_state,8388608)
    need(not os.path.lexists(names['cls']),'fresh witness')
    for path,cap in limits.items():
        if path==Path(names['cls']): continue
        if not os.path.lexists(path): ABSENT.append(str(path)); continue
        try: read(path,cap,dict(mode='0o600'),False,True)
        except BaseException as exc: error(path,exc)
    if os.path.lexists(ROOT):
        try:
            for current,dirs,files in os.walk(ROOT,followlinks=False):
                p=Path(current); info=p.lstat()
                need(p in dirs_ok and p.resolve()==p and stat.S_ISDIR(info.st_mode) and
                 stat.S_IMODE(info.st_mode)==0o700,'private directory')
                need(all(p/n in dirs_ok for n in dirs) and all(p/n in limits for n in files),'closed tree')
            for path in sorted(dirs_ok,key=lambda p:-len(p.parts)):
                if os.path.lexists(path): sync_dir(path)
        except BaseException as exc: error(ROOT,exc)
    reasons=['HISTORY_INTERFACE_EXCEEDED'] if ref else []
    pre=None; price=None; maximum=0; checked=0; final_pre=None; edge=None
    try:
        plan,offer=parsed(SOURCE/'offer.dat',2097152,dict(sha256=ctx.offerSha256,mode='0o644'))
        need(same(plan,runtimeAuthority=False,commandReady=True,names=NAMES),'source')
        grant,grant_row=parsed(Path(names['alc']),16384,dict(mode='0o600'))
        pre,pre_row=parsed(Path(names['pre']),32768,dict(sha256=grant.preflightSha256,mode='0o600'))
        edge=getattr(pre,'externalDeadlineBootNs',None)
        if type(edge) is not int: edge=None
        _,obs_row=read(Path(names['obs']),2097152,dict(sha256=pre.observationSha256,
            bytes=pre.observationBytes,mode='0o600'),False)
        projection=dict(kind='ROMISO_EXECUTION_ALLOCATION',runtimeAuthority=True,
            rootAllocationCommit=allocation,packetCommit=packet,
            sourceAdmissionAccepted=True,combinedCommandAccepted=True,offerSha256=offer['sha256'],
            launcherSha256=grant.launcherSha256,externalRecipes=plan.externalRecipes,budget=plan.budget)
        raw=(json.dumps(projection,separators=(',',':'),allow_nan=False)+'\n').encode()
        need(all(getattr(grant,k)==v for k,v in projection.items()) and
         hashlib.sha256(raw).hexdigest()==grant.rootProjectionSha256==pre.allocationProjectionSha256,
         'projection')
        need(same(pre,kind='ROMISO_ORIGINAL_PREFLIGHT_COMPLETE',complete=True,offerSha256=offer['sha256'],
            hostContext=plan.hostContext,freshNames=plan.allNames,runtimeTreeSetsVerified=True,
            membersVerified=len(plan.members),rootAllocationCommit=allocation,
            packetCommit=packet,externalRootStartUtcMs=utc) and
            utc==state.externalRootStartUtcMs,'preflight')
        if not ref:
            ps=R(**state.preflightSummary)
            need(state.preflight[-1]['exit_code']==0 and
             vars(ps)==json.loads(''.join(r['output'] for r in state.preflight)) and
             same(ps,kind='ROMISO_ROOT_PREFLIGHT_COMPLETE',complete=True,subjectExecuted=False,
                 nativeQualification=False,offerSha256=offer['sha256'],packetCommit=packet,
                 rootAllocationCommit=allocation,originalRootUtcMs=utc) and
             ps.preflight==pre_row and ps.allocation==grant_row and ps.observation==obs_row,
             'preflight summary')
            v=ps.finalSelfBytes; need(type(v) is int and v>0 and ps.finalSelfPlusTailBytes==v+TAIL<=LIMIT,'preflight price')
            final_pre=v+TAIL
        # Parent checks providers before SELF.
        # Recheck our code and inputs here.
        rows={r['path']:r for r in plan.members if Path(r['path']).is_relative_to(SOURCE)}
        for row in plan.historical18+[offer,plan.hostRuntimeIdentity]: rows[row['path']]=row
        for row in rows.values(): read(Path(row['path']),row['bytes'],row,False)
        checked=len(rows)
        for key,path in plan.hostContextPaths.items():
            need(Path(path).read_text().strip()==plan.hostContext[key],'boot context')
        need(projection['launcherSha256']==rows[str(SOURCE/'launch.py')]['sha256'],'launcher')
    except BaseException as exc:
        error(SOURCE,exc)
    if phase!='SUBJECT_TERMINAL': reasons.append('PREFLIGHT_FAILED_NO_SUBJECT')
    else:
        try:
            need(not ref and history[-1]['exit_code']==state.runtimeExitCode==0,'outer zero')
            need(0<=state.runtimeTerminalUtcMs-state.runtimeStartUtcMs<118000,'actual outer118')
            receipt,_=parsed(Path(names['met']),65536,dict(mode='0o600'))
            wanted=dict(state='ROMISO_COMPLETE_PENDING_INDEPENDENT_REVIEW',terminalReturned=0,
                completedAttempts=156,completeBufferPut=106,specificRefusals=50,finalECHILD=True,
                resourceReleaseAccepted=False,nativeApiCalls=0,compilerImported=False,crossCaseSameProcess=False)
            need(same(receipt,**wanted) and
             not receipt.held and not receipt.signals and receipt.runtimeBefore==receipt.runtimePostflight and
             receipt.runtimePostflight['manifestSha256']==plan.hostRuntimeIdentity['sha256'],'receipt')
            need(receipt.allocationSha256==read(Path(names['alc']),16384)[1]['sha256'] and
             receipt.offerSha256==offer['sha256'] and receipt.packetCommit==packet and
             receipt.originalPreflightSha256==pre_row['sha256'] and
             receipt.externalDeadlineBootNs==edge,'receipt IDs')
            it=json_lines(Path(names['out']),4194304,512)
            try:
                summary=R(**next(it)); need(next(it,None) is None,'sole summary')
            finally: it.close()
            need(same(summary,state='ROMISO_RECEIPT_FSYNCED',terminal=0) and
             0<=summary.elapsedThroughReceiptFsyncNs<118000000000 and
             summary.bootThroughReceiptFsyncNs<edge,'final summary')
            need(any(r['path']==names['err'] and r['bytes']==0 for r in ROWS),'outer stderr')
            phases,_=parsed(SOURCE/'cases.dat',65536,rows[str(SOURCE/'cases.dat')])
            # Parent checks leaves and aggregate.
            # Rebuild its owned waits here.
            it=json_lines(ROOT/'wait.dat',2097152,12288); peak_at=None
            try:
                for spec in phases.phases:
                    intent=next(it); end=next(it)
                    need(intent['event']=='intent' and end['event']=='ending' and
                     intent['ordinal']==end['ordinal']==spec['ordinal'] and intent['id']==spec['id'] and
                     intent['candidate']==spec['candidate'] and intent['environment']==ENV and
                     end['finalECHILD'] is True and not end['held'] and not end['signals'] and len(end['waits'])==1,
                     'closed family')
                    wait=end['waits'][0]; who=wait['identity']; pid=end['directPid']
                    need(wait['pid']==pid and wait['rawStatus']==wait['terminal']==0 and who['available'] is True and
                     who['state']=='Z' and who['pid']==who['pgid']==who['session']==pid and
                     who['birthTick']>0 and who['cmdlineHex']=='','wait identity')
                    peak=wait['rusage']['ru_maxrss']*1024; need(type(peak) is int and peak>0,'wait units')
                    if peak>maximum: maximum=peak; peak_at=spec['ordinal']
                need(len(phases.phases)==156 and next(it,None) is None,'156 pairs')
            finally: it.close()
            rp=receipt.price; need(rp['maximumSpecificWaitBytes']==maximum and rp['actorBound']==5 and
                rp['normalFamilies']==156 and rp['conservativeBytes']==rp['outerSelfBytes']+4*maximum+TAIL,'normal price')
            price=rp['conservativeBytes']
            need(rp['maximumOrdinal']==peak_at,'peak ordinal')
            actual={r['path']:r for r in ROWS}; audit_row=actual[str(ROOT/'audit.dat')]
            wanted={str(p) for p in limits if p.is_relative_to(ROOT) and p!=ROOT/'audit.dat'}
            seen=set(); it=json_lines(ROOT/'audit.dat',2097152,4096)
            try:
                for row in it:
                    name=row['path']; need(name in wanted and name not in seen and row_join(row,actual[name]),'audit row')
                    seen.add(name)
                need(len(seen)==626 and seen==wanted,'626 audit rows')
            finally: it.close()
            need(row_join(receipt.retention['audit'],audit_row) and receipt.retention['auditSelfExcluded'] is True,
             'audit identity')
        except BaseException as exc: reasons.append(type(exc).__name__+': '+str(exc)[:512])
    own=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    price=max(price,final_pre,own+TAIL) if price is not None and final_pre is not None else None
    if price is None or price>LIMIT: reasons.append('PRICE_UNPROVEN_OR_EXCEEDED')
    if TOTAL+262144>PAYLOAD: reasons.append('WITNESS_BOUND_EXCEEDED')
    if ERRORS: reasons.append('AUDIT_ERRORS')
    if ABSENT: reasons.append('MISSING_FILES')
    boot=time.clock_gettime_ns(time.CLOCK_BOOTTIME)
    deadline=edge
    if deadline is None or boot>=deadline: reasons.append('BOOT_LIMIT_UNPROVEN_OR_EXCEEDED')
    value=dict(kind='ROMISO_CAPTURE_CLOSURE_REVIEW_REQUIRED',history=hst,
    throughAuditBootNs=boot,originalDeadlineBootNs=deadline,
    rows=ROWS,absent=ABSENT,errors=ERRORS,totalBeforeWitness=TOTAL,maintainedInputsRechecked=checked,
    maximumNormalSpecificWaitBytes=maximum,
    containingPriceBytes=price,preflightBoundBytes=final_pre,closureSelfBytes=own,
    normalCandidate=not reasons,normalFailureReasons=reasons,actualReturnPending=True,**COLD)
    raw=(json.dumps(value,separators=(',',':'),allow_nan=False)+'\n').encode()
    saved=write_raw(Path(names['cls']),raw,262144); sync_dir(ROOT.parent)
    own=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    final_price=max(price,own+TAIL) if price is not None else None
    result=dict(state='ROMISO_CAPTURES_CLOSED_REVIEW_REQUIRED',closure=saved,errors=len(ERRORS),absent=len(ABSENT),
    finalCaptureBytes=TOTAL+saved['bytes'],finalContainingPriceBytes=final_price,
    finalSequentialClosureBytes=own+TAIL,finalBootNs=time.clock_gettime_ns(time.CLOCK_BOOTTIME),
    normalCandidate=not reasons and final_price is not None and final_price<=LIMIT and
        TOTAL+saved['bytes']<=PAYLOAD and deadline is not None and time.clock_gettime_ns(time.CLOCK_BOOTTIME)<deadline,
    **COLD)
    text=json.dumps(result,separators=(',',':'),allow_nan=False)
    need(len((text+'\n').encode())<=4096,'summary cap'); print(text,flush=True)


if __name__=='__main__':
    main()
