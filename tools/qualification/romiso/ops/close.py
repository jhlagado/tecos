"""Close failed and complete captures."""
import time
import hashlib
import json
import os
from pathlib import Path
import resource
import stat
import sys

SOURCE = Path('/workspace/thorium/tools/qualification/romiso')
ROOT = Path('/workspace/scratch/r814iso1.wrk')
PYTHON = '/opt/tool/runtime/dependencies/python/bin/python3.12'
ENV = dict(PATH='/usr/bin:/bin', LANG='C.UTF-8', LC_ALL='C.UTF-8', TMPDIR='/tmp')
TAIL=8388608; LIMIT=629145600; PAYLOAD=1383448576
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
    return json.loads(raw),row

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
    need(sys.executable==PYTHON and sys.flags.isolated and sys.flags.no_site and sys.dont_write_bytecode and
         dict(os.environ)==ENV and os.getcwd()=='/workspace/thorium','root interpreter')
    need(len(sys.argv)==2 and len(sys.argv[1].encode())<=65536,'root argument')
    raw_state=(sys.argv[1]+'\n').encode(); state=json.loads(sys.argv[1]); phase=state['phase']
    need(phase in ('PREFLIGHT_FAILED','SUBJECT_TERMINAL'),'terminal phase')
    is_ref=state.get('kind')=='ROMISO_FAILURE_CLOSURE_REFERENCE'
    if is_ref:
        need(state['historyInline'] is False and state['fullHistoryRootStore']=='romisoAutomaticActual' and
             state['fullHistoryBytes']>65536,'history reference')
        history=[state['terminalWitness']]
    else: history=state['runtime'] if phase=='SUBJECT_TERMINAL' else state['preflight']
    need(history and type(history[-1].get('exit_code')) is int,'terminal required')
    ctx=state['rootContext']
    need(ctx['kind']=='ROMISO_ROOT_OPERATOR_CONTEXT' and ctx['runtimeAuthority'] is True and
         ctx['sourceAdmissionAccepted'] is True and ctx['combinedCommandAccepted'] is True and
         state['acceptance'] is False and state['logicalSlotReleased'] is False,'root context')
    plan,offer=parsed(SOURCE/'offer.dat',2097152,dict(sha256=ctx['offerSha256'],mode='0o644'))
    need(plan['runtimeAuthority'] is False and plan['commandReady'] is True,'source readiness')
    names=plan['names']; need(Path(names['wrk'])==ROOT,'fixed worker root')
    limits={Path(names[k]):cap for k,cap in [('alc',16384),('pre',32768),('obs',2097152),('out',4194304),
        ('err',4194304),('met',65536),('hst',8388608),('cls',262144)]}
    for n in range(1,157):
        directory=ROOT/('l'+str(n).zfill(6))
        for name,cap in [('out.dat',4194304),('err.dat',4194304),('guard.dat',65536),('phase.dat',262144)]:
            limits[directory/name]=cap
    for name,cap in [('wait.dat',2097152),('result.dat',262144),('audit.dat',2097152)]: limits[ROOT/name]=cap
    need(len(limits)==635,'file inventory')
    dirs_ok={ROOT}|{ROOT/('l'+str(n).zfill(6)) for n in range(1,157)}
    history_row=write_raw(Path(names['hst']),raw_state,8388608)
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
    reasons=['FULL_HISTORY_INTERFACE_EXCEEDED'] if is_ref else []
    pre=None; price=None; maximum=0; checked=0
    try:
        grant,_=parsed(Path(names['alc']),16384,dict(mode='0o600'))
        pre,pre_row=parsed(Path(names['pre']),32768,dict(sha256=grant['preflightSha256'],mode='0o600'))
        read(Path(names['obs']),2097152,dict(sha256=pre['observationSha256'],
            bytes=pre['observationBytes'],mode='0o600'),False)
        projection=dict(kind='ROMISO_EXECUTION_ALLOCATION',runtimeAuthority=True,
            rootAllocationCommit=ctx['rootAllocationCommit'],packetCommit=ctx['packetCommit'],
            sourceAdmissionAccepted=True,combinedCommandAccepted=True,offerSha256=offer['sha256'],
            launcherSha256=grant['launcherSha256'],externalRecipes=plan['externalRecipes'],budget=plan['budget'])
        raw=(json.dumps(projection,separators=(',',':'),allow_nan=False)+'\n').encode()
        need(all(grant[k]==v for k,v in projection.items()) and
             hashlib.sha256(raw).hexdigest()==grant['rootProjectionSha256']==pre['allocationProjectionSha256'],
             'projection')
        need(pre['kind']=='ROMISO_ORIGINAL_PREFLIGHT_COMPLETE' and pre['complete'] is True and
             pre['offerSha256']==offer['sha256'] and pre['hostContext']==plan['hostContext'] and
             pre['freshNames']==plan['allNames'] and pre['runtimeTreeSetsVerified'] is True and
             pre['membersVerified']==len(plan['members']) and pre['rootAllocationCommit']==ctx['rootAllocationCommit'] and
             pre['packetCommit']==ctx['packetCommit'] and
             pre['externalRootStartUtcMs']==ctx['externalRootStartUtcMs']==state['externalRootStartUtcMs'],
             'preflight context')
        # Full provider postflight precedes the
        # bound parent's SELF. Recheck our code,
        # protected inputs and manifest here.
        rows={r['path']:r for r in plan['members'] if Path(r['path']).is_relative_to(SOURCE)}
        for row in plan['historical18']+[offer,plan['hostRuntimeIdentity']]: rows[row['path']]=row
        for row in rows.values(): read(Path(row['path']),row['bytes'],row,False)
        checked=len(rows)
        for key,path in plan['hostContextPaths'].items():
            need(Path(path).read_text().strip()==plan['hostContext'][key],'boot context')
        need(projection['launcherSha256']==rows[str(SOURCE/'launch.py')]['sha256'],'launcher identity')
    except BaseException as exc:
        error(SOURCE,exc); reasons.append('SOURCE_OR_AUTHORITY_JOIN')
    if phase!='SUBJECT_TERMINAL': reasons.append('PREFLIGHT_FAILED_NO_SUBJECT')
    else:
        try:
            need(not is_ref and history[-1]['exit_code']==state['runtimeExitCode']==0,'outer zero')
            need(0<=state['runtimeTerminalUtcMs']-state['runtimeStartUtcMs']<118000,'actual outer118')
            receipt,met_row=parsed(Path(names['met']),65536,dict(mode='0o600'))
            wanted=dict(state='ROMISO_COMPLETE_PENDING_INDEPENDENT_REVIEW',terminalReturned=0,
                completedAttempts=156,completeBufferPut=106,specificRefusals=50,finalECHILD=True,
                resourceReleaseAccepted=False,nativeApiCalls=0,compilerImported=False,crossCaseSameProcess=False)
            need(all(type(receipt.get(k)) is type(v) and receipt[k]==v for k,v in wanted.items()) and
                 not receipt['held'] and not receipt['signals'] and receipt['runtimeBefore']==receipt['runtimePostflight'] and
                 receipt['runtimePostflight']['manifestSha256']==plan['hostRuntimeIdentity']['sha256'],'receipt')
            need(receipt['allocationSha256']==read(Path(names['alc']),16384)[1]['sha256'] and
                 receipt['offerSha256']==offer['sha256'] and receipt['packetCommit']==ctx['packetCommit'] and
                 receipt['originalPreflightSha256']==pre_row['sha256'] and
                 receipt['externalDeadlineBootNs']==pre['externalDeadlineBootNs'],'receipt binding')
            raw,_=read(Path(names['out']),4194304); lines=raw.splitlines()
            need(raw.endswith(b'\n') and len(lines)==1,'sole outer summary')
            summary=json.loads(lines[0]); need(summary['state']=='ROMISO_RECEIPT_FSYNCED' and summary['terminal']==0 and
                 0<=summary['elapsedThroughReceiptFsyncNs']<118000000000 and
                 summary['bootThroughReceiptFsyncNs']<pre['externalDeadlineBootNs'],'final summary')
            need(not read(Path(names['err']),4194304)[0],'outer stderr')
            phases,_=parsed(SOURCE/'cases.dat',65536,rows[str(SOURCE/'cases.dat')])
            # The bound parent validates semantics
            # and aggregates before its audit.
            # Reconstruct the owned waits here.
            it=json_lines(ROOT/'wait.dat',2097152,12288); peak_at=None
            try:
                for index,spec in enumerate(phases['phases']):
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
                need(len(phases['phases'])==156 and next(it,None) is None,'156 pairs only')
            finally: it.close()
            rp=receipt['price']; need(rp['maximumSpecificWaitBytes']==maximum and rp['actorBound']==5 and
                rp['normalFamilies']==156 and rp['conservativeBytes']==rp['outerSelfBytes']+4*maximum+TAIL,'normal price')
            price=rp['conservativeBytes']
            need(rp['maximumOrdinal']==peak_at,'maximum identity')
            actual={r['path']:r for r in ROWS}; audit_row=actual[str(ROOT/'audit.dat')]
            wanted={str(p) for p in limits if p.is_relative_to(ROOT) and p!=ROOT/'audit.dat'}
            seen=set(); it=json_lines(ROOT/'audit.dat',2097152,4096)
            try:
                for row in it:
                    name=row['path']; need(name in wanted and name not in seen and row_join(row,actual[name]),'audit row')
                    seen.add(name)
                need(len(seen)==626 and seen==wanted,'626 audit rows')
            finally: it.close()
            need(row_join(receipt['retention']['audit'],audit_row) and receipt['retention']['auditSelfExcluded'] is True,
                 'audit identity')
        except BaseException as exc: reasons.append(type(exc).__name__+': '+str(exc)[:512])
    own=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    final_pre=(state.get('preflightSummary') or {}).get('finalSelfPlusTailBytes',0)
    if price is not None: price=max(price,final_pre,own+TAIL)
    if price is None or price>LIMIT: reasons.append('WHOLE_PRICE_UNPROVEN_OR_EXCEEDED')
    if TOTAL+262144>PAYLOAD: reasons.append('CLOSURE_WITNESS_RESERVE_EXCEEDED')
    if ERRORS: reasons.append('SOURCE_OR_CAPTURE_ERRORS')
    if ABSENT: reasons.append('PARTIAL_ABSENT_FILES')
    boot=time.clock_gettime_ns(time.CLOCK_BOOTTIME)
    deadline=pre['externalDeadlineBootNs'] if pre else None
    if deadline is None or boot>=deadline: reasons.append('ORIGINAL_BOOT_INTERVAL_UNPROVEN_OR_EXCEEDED')
    value=dict(kind='ROMISO_CAPTURE_CLOSURE_REVIEW_REQUIRED',history=history_row,
    throughAuditBootNs=boot,originalDeadlineBootNs=deadline,
    rows=ROWS,absent=ABSENT,errors=ERRORS,totalBeforeWitness=TOTAL,maintainedInputsRechecked=checked,
    maximumNormalSpecificWaitBytes=maximum,
    containingPriceBytes=price,preflightFinalSelfPlusTailBytes=final_pre,closureSelfBytes=own,
    normalCandidate=not reasons,normalFailureReasons=reasons,acceptance=False,logicalSlotReleased=False,
    nativeQualification=False,actualFinalToolReturnStillRequired=True)
    raw=(json.dumps(value,separators=(',',':'),allow_nan=False)+'\n').encode()
    saved=write_raw(Path(names['cls']),raw,262144); sync_dir(ROOT.parent)
    own=resource.getrusage(resource.RUSAGE_SELF).ru_maxrss*1024
    final_price=max(price,own+TAIL) if price is not None else None
    result=dict(state='ROMISO_CAPTURES_CLOSED_REVIEW_REQUIRED',closure=saved,errors=len(ERRORS),absent=len(ABSENT),
    finalCaptureBytes=TOTAL+saved['bytes'],finalContainingPriceBytes=final_price,
    finalSequentialClosureBytes=own+TAIL,finalBootNs=time.clock_gettime_ns(time.CLOCK_BOOTTIME),
    normalCandidate=not reasons and final_price is not None and final_price<=LIMIT and
        TOTAL+saved['bytes']<=PAYLOAD and deadline is not None and time.clock_gettime_ns(time.CLOCK_BOOTTIME)<deadline,
    acceptance=False,logicalSlotReleased=False,nativeQualification=False)
    text=json.dumps(result,separators=(',',':'),allow_nan=False)
    need(len((text+'\n').encode())<=4096,'summary cap'); print(text,flush=True)


if __name__=='__main__':
    main()
