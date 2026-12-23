// Exercise seven host retention failures.
// Collector text is authenticated DATA.
import * as fs from 'node:fs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {dirname, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const check = (ok, code) => { if (!ok) throw new Error(code); };
const hash = raw => createHash('sha256').update(raw).digest('hex');
const same = (a, b) => assert.deepStrictEqual(a, b);
const ORDER = ['U12C01','U12C02','U12C03','U12C04','U12C05','U12C06','U12C07'];
const sourceBytes = (path, cap) => {
  const before = fs.lstatSync(path, {bigint: true});
  check(before.isFile() && before.nlink === 1n && before.size <= BigInt(cap) &&
    fs.realpathSync(path) === path, 'TEDFD_SOURCE_FILE');
  const raw = fs.readFileSync(path);
  const after = fs.lstatSync(path, {bigint: true});
  check(['dev','ino','size','mode','mtimeNs','ctimeNs'].every(k => before[k] === after[k]) &&
    BigInt(raw.length) === before.size, 'TEDFD_SOURCE_STABLE');
  return raw;
};
const fileIdentity = row => {
  const raw = sourceBytes(row.path, row.bytes);
  check(raw.length === row.bytes && hash(raw) === row.sha256 &&
    `0o${Number(fs.lstatSync(row.path).mode & 0o777).toString(8)}` === row.mode,
    'TEDFD_SOURCE_BINDING');
  return raw;
};

// Hash the large provider in blocks.
// Its payload is never retained here.
function providerIdentity(row) {
  const before=fs.lstatSync(row.path,{bigint:true});
  check(before.isFile()&&before.nlink===1n&&fs.realpathSync(row.path)===row.realpath&&
    before.size===BigInt(row.bytes)&&(before.mode&0o777n)===0o755n,'TEDFD_PROVIDER_IDENTITY');
  const fd=fs.openSync(row.path,fs.constants.O_RDONLY|fs.constants.O_NOFOLLOW);
  try {
    const opened=fs.fstatSync(fd,{bigint:true});
    check(opened.dev===before.dev&&opened.ino===before.ino,'TEDFD_PROVIDER_OPEN');
    const value=createHash('sha256'),block=Buffer.alloc(65536); let total=0;
    for (;;) {
      const n=fs.readSync(fd,block,0,block.length,null); if(!n)break;
      total+=n;check(total<=row.bytes,'TEDFD_PROVIDER_CAP');value.update(block.subarray(0,n));
    }
    const after=fs.fstatSync(fd,{bigint:true}),path=fs.lstatSync(row.path,{bigint:true});
    check(total===row.bytes&&value.digest('hex')===row.sha256&&
      ['dev','ino','size','mode','mtimeNs','ctimeNs'].every(k=>before[k]===after[k]&&after[k]===path[k]),
      'TEDFD_PROVIDER_EOF');
  } finally {fs.closeSync(fd);}
}

// Each call gets fresh virtual state.
// Real report I/O uses qualified fs.
function factory(vector, retain) {
  const id = vector.id;
  const primary = Object.assign(new Error(vector.primary.message), {code: 'EIO', stack: vector.primary.stack});
  const secondary = vector.secondary && Object.assign(new Error(vector.secondary.message),
    {code: 'EIO', stack: vector.secondary.stack});
  const operations = [], logs = [], files = new Map(), fds = new Map();
  const counts = {open:0,close:0,read:0,write:0,fsync:0,fchmod:0,fstat:0,lstat:0,realpath:0};
  const constants = fs.constants;
  const console = {error: (...args) => logs.push(args.map(String))};
  const INPUT = '/source/input.dat';
  const PROGRAM = '/workspace/scratch/tedxrb01/program.com';
  const FAIL = '/workspace/scratch/tedxrb01/fail.dat';
  const EVENTS = '/workspace/scratch/tedxrb01/events.dat';
  const directories = ['/', '/workspace', '/workspace/scratch', '/workspace/scratch/tedxrb01', '/source'];
  let caughtAction, propagated, afterAction, actionReturned = false;
  const snapshot = () => ({total, eventBytes, eventCount, endPresent: end !== undefined,
    receipts: receipts.map(row => row.name)});
  function note(op, args) {
    assert(operations.length < 128, 'TEDFD_IO_BOUND');
    counts[op]++;
    const row = {op, args};
    if (op === 'open' || op === 'write') row.before = snapshot();
    operations.push(row);
    return row;
  }
  const fail = (row, error) => { row.error = {message:error.message, code:error.code}; throw error; };
  const done = (row, value) => { row.returned = value; return value; };
  function descriptor(fd) {
    const value = fds.get(fd);
    assert(value && value.state === 'open', 'TEDFD_UNKNOWN_OR_CLOSED_FD');
    return value;
  }
  function metadata(path) {
    const file = files.get(path);
    assert(file, 'TEDFD_METADATA_FILE');
    const ino = path === PROGRAM ? 101n : path === FAIL ? 102n : path === INPUT ? 103n : 104n;
    return {dev:1n, ino, size:BigInt(file.length), mtimeNs:0n, ctimeNs:0n, nlink:1n,
      mode:0o100600n, isFile:()=>true, isDirectory:()=>false};
  }
  function openSync(path, flags, mode) {
    const row = note('open', {path, flags, mode:mode ?? null});
    let fd, kind;
    if (path === PROGRAM && [ORDER[0],ORDER[1],ORDER[4]].includes(id)) {
      if (flags === (constants.O_WRONLY | constants.O_CREAT | constants.O_EXCL | constants.O_NOFOLLOW)) {
        same(mode, 0o600); assert(!files.has(path)); files.set(path, Buffer.alloc(0)); fd=11; kind='write';
      } else { same(id, ORDER[1]); same(flags, constants.O_RDONLY | constants.O_NOFOLLOW); assert(mode === undefined); fd=21; kind='read'; }
    } else if (path === INPUT) {
      same(id, ORDER[3]); same(flags, constants.O_RDONLY | constants.O_NOFOLLOW); assert(mode === undefined); fd=41; kind='read';
    } else if (path === FAIL) {
      assert(vector.expected.failureRecordCreated, 'TEDFD_UNEXPECTED_FAILURE_OPEN');
      if (flags === (constants.O_WRONLY | constants.O_CREAT | constants.O_EXCL | constants.O_NOFOLLOW)) {
        same(mode, 0o600); assert(!files.has(path)); files.set(path, Buffer.alloc(0)); fd=12; kind='write';
      } else { same(flags, constants.O_RDONLY | constants.O_NOFOLLOW); assert(mode === undefined); fd=22; kind='read'; }
    } else {
      same(path, OUTPUT); same(flags, constants.O_RDONLY | constants.O_DIRECTORY | constants.O_NOFOLLOW);
      assert(mode === undefined); fd=id === ORDER[5] && !fds.has(51) ? 51 : 52; kind='directory';
      assert(fd === 51 || vector.expected.failureRecordCreated, 'TEDFD_UNEXPECTED_DIRECTORY');
    }
    assert(!fds.has(fd), 'TEDFD_REOPEN'); fds.set(fd, {path,kind,state:'open',at:0});
    return done(row, fd);
  }
  function closeSync(fd) {
    const row=note('close', {fd}), value=descriptor(fd);
    const bad = id===ORDER[3] && fd===41 || id===ORDER[4] && fd===11 ||
      id===ORDER[5] && fd===51 || id===ORDER[6] && fd===61;
    if (bad) { value.state='close-failed'; fail(row, secondary ?? primary); }
    value.state='closed'; return done(row, null);
  }
  function readSync(fd, block, offset, length, position) {
    const row=note('read', {fd,bufferLength:block.length,offset,length,position});
    const value=descriptor(fd); same(value.kind,'read'); same(offset,0); same(length,131072); same(position,null);
    if (id===ORDER[3] && fd===41 || id===ORDER[1] && fd===21 && value.at===4) fail(row,primary);
    const raw=files.get(value.path); assert(raw);
    const n=Math.min(length,raw.length-value.at); raw.copy(block,offset,value.at,value.at+n); value.at+=n;
    return done(row,n);
  }
  function writeSync(fd, raw, offset, length) {
    const row=note('write', {fd,rawHex:raw.toString('hex'),offset,length});
    const value=descriptor(fd); assert(value.kind==='write' || value.kind==='event');
    assert(Buffer.isBuffer(raw) && offset>=0 && length===raw.length-offset);
    if (id===ORDER[4] && fd===11 && offset===2 || id===ORDER[2] && fd===31 && offset===5) fail(row,primary);
    let n=length;
    if (id===ORDER[4] && fd===11) { same(offset,0); same(raw.toString('hex'),'41424344'); n=2; }
    if (id===ORDER[2] && fd===31) { same(offset,0); same(raw.toString('hex'),vector.action.rowOracle.hex); n=5; }
    files.set(value.path,Buffer.concat([files.get(value.path),raw.subarray(offset,offset+n)]));
    return done(row,n);
  }
  function fsyncSync(fd) {
    const row=note('fsync',{fd}); descriptor(fd);
    if (id===ORDER[0] && fd===11 || id===ORDER[5] && fd===51) fail(row,primary);
    return done(row,null);
  }
  function fchmodSync(fd,mode) {
    const row=note('fchmod',{fd,mode}); same(descriptor(fd).kind,'write'); same(mode,0o600); return done(row,null);
  }
  function fstatSync(fd,options) {
    const row=note('fstat',{fd,bigint:options?.bigint}); same(options,{bigint:true});
    const value=descriptor(fd); assert(value.kind!=='directory');
    row.returned={path:value.path,bytes:files.get(value.path).length}; return metadata(value.path);
  }
  function lstatSync(path,options) {
    const row=note('lstat',{path,bigint:options?.bigint ?? null});
    if (directories.includes(path)) {
      assert(options===undefined); done(row,{directory:true}); return {isDirectory:()=>true};
    }
    assert([PROGRAM,FAIL,INPUT].includes(path));
    if (path===FAIL && !files.has(path)) {
      assert(options===undefined); const e=Object.assign(new Error('TEDFD_FIXED_ABSENT_FAILURE'),{code:'ENOENT'}); fail(row,e);
    }
    same(options,{bigint:true}); done(row,{bytes:files.get(path).length}); return metadata(path);
  }
  function realpathSync(path) {
    const row=note('realpath',{path}); same(path,FAIL); assert(files.has(path)); return done(row,path);
  }
const OUTPUT = '/workspace/scratch/tedxrb01';
const MAX_ARTIFACT = 64000000;
const MAX_EVENTS = 16000000;
const MAX_TOTAL = 256000000;
const NORMAL_FILES = Object.freeze([
  'events.dat', 'program.com', 'raw.sym', 'raw.lst', 'map.d8',
  'gen.dat', 'layout.dat', 'project.dat', 'parts.dat', 'native.dat',
  'globals.dat', 'final.dat', 'inputs.dat', 'code.dat', 'source.dat', 'plan.dat',
  'baseline.dat', 'facts.dat',
]);
const secondaryCloseErrors = [];
const need = (ok, code) => { if (!ok) throw new Error(code); };
const sha = data => createHash('sha256').update(data).digest('hex');
const encode = value => JSON.stringify(value, function (key, item) {
  const original = this[key];
  if (ArrayBuffer.isView(original)) {
    need(original instanceof Uint8Array, 'XR02_BYTE_ARRAY_TYPE');
    return [...original];
  }
  need(!['bigint', 'function', 'symbol'].includes(typeof item) &&
    (typeof item !== 'number' || Number.isFinite(item)), 'XR02_SERIALIZABLE_VALUE');
  return item;
});
const stable = value => [value.dev, value.ino, value.size, value.mtimeNs,
  value.ctimeNs, value.nlink, value.mode].join(':');
function plainParents(path) {
  for (let at = dirname(path); ; at = dirname(at)) {
    need(lstatSync(at).isDirectory(), 'XR02_PLAIN_PARENT');
    if (at === dirname(at)) break;
  }
}
function exists(path) {
  try { lstatSync(path); return true; }
  catch (error) { if (error.code === 'ENOENT') return false; throw error; }
}

function closeOwned(fd, bodyFailed, context) {
  try { closeSync(fd); }
  catch (error) {
    if (!bodyFailed) throw error;
    try { secondaryCloseErrors.push({ context, error: String(error), stack: error.stack ?? null }); }
    catch (retentionError) {
      try { console.error(retentionError.stack ?? String(retentionError)); } catch {}
    }
    try { console.error('XR02_SECONDARY_CLOSE', context, error.stack ?? String(error)); } catch {}
  }
}

function read(path, maximum, expected, retain = false) {
  plainParents(path);
  const before = lstatSync(path, { bigint: true });
  need(before.isFile() && before.nlink === 1n && before.size <= BigInt(maximum),
    'XR02_REGULAR_INPUT');
  const fd = openSync(path, constants.O_RDONLY | constants.O_NOFOLLOW);
  const hash = createHash('sha256'), chunks = [];
  let bytes = 0, after, bodyFailed = false;
  try {
    need(stable(before) === stable(fstatSync(fd, { bigint: true })), 'XR02_OPEN_IDENTITY');
    const block = Buffer.alloc(131072);
    for (;;) {
      const count = readSync(fd, block, 0, block.length, null);
      if (!count) break;
      bytes += count;
      need(bytes <= maximum, 'XR02_INPUT_CAP');
      hash.update(block.subarray(0, count));
      if (retain) chunks.push(Buffer.from(block.subarray(0, count)));
    }
    after = fstatSync(fd, { bigint: true });
  } catch (error) { bodyFailed = true; throw error; }
  finally { closeOwned(fd, bodyFailed, 'read'); }
  need(bytes === Number(before.size) && stable(before) === stable(after) &&
    stable(after) === stable(lstatSync(path, { bigint: true })), 'XR02_INPUT_EOF');
  const row = { path, realpath: realpathSync(path), bytes,
    sha256: hash.digest('hex'), mode: `0o${Number(after.mode & 0o777n).toString(8)}` };
  if (expected) need(row.realpath === path && row.bytes === expected.bytes &&
    row.sha256 === expected.sha256 && row.mode === expected.mode, 'XR02_INPUT_BINDING');
  return retain ? { row, data: Buffer.concat(chunks, bytes) } : row;
}
function syncDirectory(path) {
  const fd = openSync(path, constants.O_RDONLY | constants.O_DIRECTORY | constants.O_NOFOLLOW);
  let bodyFailed = false;
  try { fsyncSync(fd); }
  catch (error) { bodyFailed = true; throw error; }
  finally { closeOwned(fd, bodyFailed, 'directory-fsync'); }
}
function completeWrite(fd, raw) {
  for (let at = 0; at < raw.length;) {
    const count = writeSync(fd, raw, at, raw.length - at);
    need(count > 0, 'XR02_POSITIVE_WRITE');
    at += count;
  }
}
  let eventFd, eventBytes = 0, eventCount = 0, end, total = 0;
  const receipts = [];
  function save(name, value, binary = false) {
    need(NORMAL_FILES.includes(name) || name === 'fail.dat', 'XR02_OUTPUT_NAME');
    const raw = binary ? Buffer.from(value) : Buffer.from(encode(value) + '\n');
    need(raw.length <= (name === 'fail.dat' ? 16384 : MAX_ARTIFACT) &&
      total + raw.length <= MAX_TOTAL, 'XR02_ARTIFACT_CAP');
    total += raw.length;
    const path = resolve(OUTPUT, name);
    const fd = openSync(path, constants.O_WRONLY | constants.O_CREAT | constants.O_EXCL | constants.O_NOFOLLOW, 0o600);
    let stored, bodyFailed = false;
    try {
      fchmodSync(fd, 0o600); completeWrite(fd, raw); fsyncSync(fd);
      stored = fstatSync(fd, { bigint: true });
    } catch (error) { bodyFailed = true; throw error; }
    finally { closeOwned(fd, bodyFailed, 'write-fsync'); }
    const row = read(path, raw.length, { bytes: raw.length, sha256: sha(raw), mode: '0o600' });
    need(stable(stored) === stable(lstatSync(path, { bigint: true })), 'XR02_CREATED_OUTPUT_IDENTITY');
    receipts.push({ name, ...row });
    return row;
  }
  function closeEvents() {
    if (eventFd === undefined) return [];
    const fd = eventFd; eventFd = undefined;
    const errors = [];
    try { fsyncSync(fd); } catch (error) { errors.push(error); }
    try { closeSync(fd); } catch (error) { errors.push(error); }
    return errors;
  }

  total = vector.initial.total; eventBytes = vector.initial.eventBytes;
  eventCount = vector.initial.eventCount;
  if (id === ORDER[2]) {
    eventFd=31; files.set(EVENTS,Buffer.alloc(0)); fds.set(31,{path:EVENTS,kind:'event',state:'open',at:0});
  }
  if (id === ORDER[3]) files.set(INPUT,Buffer.from('41424344','hex'));
  if (id === ORDER[6]) fds.set(61,{path:INPUT,kind:'preowned',state:'open',at:0});
  const emitter = {
emit(event) {
        const bytes = Buffer.from(encode(event) + '\n');
        need(event.sequence === eventCount + 1 && eventCount < 50000 &&
          !end && eventBytes + bytes.length <= MAX_EVENTS &&
          total + bytes.length <= MAX_TOTAL, 'XR02_EVENT_CAP_ORDER');
        eventBytes += bytes.length; total += bytes.length;
        completeWrite(eventFd, bytes); eventCount++;
        if (event.stage === 'end') end = event;
      }
  };
  try {
  try {
    try {
      switch (id) {
        case 'U12C01': case 'U12C02': case 'U12C05':
          save('program.com',Buffer.from([65,66,67,68]),true); break;
        case 'U12C03': emitter.emit({sequence:50000,stage:'end'}); break;
        case 'U12C04': read(INPUT,4,undefined,true); break;
        case 'U12C06': syncDirectory(OUTPUT); break;
        case 'U12C07': closeOwned(61,false,'read'); break;
        default: throw new Error('TEDFD_UNKNOWN_CASE');
      }
      actionReturned=true;
    } catch (error) { caughtAction=error; afterAction=snapshot(); throw error; }
  } catch (error) {
    for (const closingError of closeEvents())
      console.error(closingError.stack ?? String(closingError));
    // Retain the first endpoint. The outer
    // records the complete thrown error.
    if (!exists(resolve(OUTPUT, 'fail.dat'))) {
      try { save('fail.dat', { state: 'FIRST_BASELINE_CAPTURE_FAILURE', error: String(error),
        eventCount, eventBytesReserved: eventBytes, aggregateBytesReservedBeforeFailure: total,
        secondaryCloseErrors: [...secondaryCloseErrors],
        completedFiles: receipts.map(x => x.name), retry: false,
        nativeComplete: false }); syncDirectory(OUTPUT); }
      catch (retentionError) { console.error(retentionError.stack ?? String(retentionError)); }
    }
    throw error;
  }
  } catch (error) { propagated=error; }
  const expected=vector.expected;
  const actualFiles=[...files].map(([path,raw])=>({path,hex:raw.toString('hex'),bytes:raw.length}));
  const fdStates=[...fds].map(([fd,value])=>({fd,path:value.path,kind:value.kind,state:value.state,at:value.at}));
  const logsExact=logs.map(args=>args[0]==='XR02_SECONDARY_CLOSE' ?
    {kind:'secondary-close',tag:args[0],context:args[1],stack:args[2]} :
    {kind:'retention-failure',stack:args.join(' ')});
  const observation={id,primaryIdenticalToInjected:propagated===primary,
    primaryIdenticalAcrossRetentionCatch:caughtAction===primary && propagated===caughtAction,
    primary:{name:propagated?.name ?? null,message:propagated?.message ?? null,
      code:propagated?.code ?? null,stack:propagated?.stack ?? null},
    normalSubjectCompletion:actionReturned,afterAction:afterAction ?? null,
    final:snapshot(),eventFdAbsent:eventFd===undefined,secondaryCloseErrors:[...secondaryCloseErrors],
    receipts:[...receipts],operations,counts,files:actualFiles,fdStates,logs:logsExact,
    attemptedFailureOracle:vector.failureRecordOracle,
    failureBytesStored:files.has(FAIL),attemptedOracleIsObservedBuffer:false,
    nativeApiCalls:0,compilerImported:false,machineImported:false,matched:false};
  retain(observation);
  assert(!actionReturned && propagated===primary && caughtAction===primary,'TEDFD_PRIMARY_IDENTITY');
  same(observation.primary,{name:'Error',message:vector.primary.message,code:'EIO',stack:vector.primary.stack});
  same(afterAction,vector.oracle.afterAction); same(snapshot(),vector.oracle.final);
  same(secondaryCloseErrors,expected.secondaryCloseErrors);
  same(receipts,vector.oracle.receipts); same(counts,expected.shimCallCounts);
  same(actualFiles,vector.oracle.files); same(fdStates,vector.oracle.fdStates);
  same(operations,vector.oracle.operations); assert(eventFd===undefined,'TEDFD_EVENT_FD_CLOSED');
  const failFile=files.get(FAIL);
  same(!!failFile,expected.failureRecordCreated);
  if (failFile) {
    same(failFile.toString('hex'),vector.failureRecordOracle.hex);
    same(failFile.length,vector.failureRecordOracle.bytes);
    same(hash(failFile),vector.failureRecordOracle.sha256);
  }
  same(logsExact.length,expected.consoleLogs.length);
  for (let i=0;i<logsExact.length;i++) {
    const want=expected.consoleLogs[i],got=logsExact[i]; same(got.kind,want.kind);
    if (want.kind==='secondary-close') same(got,want);
    else check(got.stack.startsWith(want.messageStartsWith+'\n') &&
      got.stack.length<=8192,'TEDFD_RETENTION_STACK');
  }
  observation.matched=true;
  return observation;
}

// Report bytes use real O_SYNC writes.
// The outer supplies file/parent fsync.
let reportAttempted=false;
function reportWrite(directory,value) {
  const raw=Buffer.from(JSON.stringify(value)+'\n');
  check(raw.length>0 && raw.length<=262144,'TEDFD_REPORT_CAP');
  const flags=[fs.constants.O_TRUNC,fs.constants.O_CREAT,fs.constants.O_WRONLY,
    fs.constants.O_EXCL,fs.constants.O_SYNC];
  check(flags.every(n=>Number.isInteger(n)&&n>0),'TEDFD_REPORT_FLAGS');
  reportAttempted=true;
  const fd=fs.openSync(resolve(directory,'result.dat'),flags.reduce((a,b)=>a|b,0),0o600);
  try {
    for (let at=0;at<raw.length;) {
      const n=fs.writeSync(fd,raw,at,raw.length-at);
      check(Number.isInteger(n)&&n>0&&n<=raw.length-at,'TEDFD_REPORT_PROGRESS'); at+=n;
    }
  } finally { fs.closeSync(fd); }
  return {bytes:raw.length,sha256:hash(raw)};
}

let active=null, stage='setup', offer, record, work;
try {
  check(process.platform==='linux' && process.argv.length===4,'TEDFD_FIXED_ENTRY');
  check(process.permission && !process.permission.has('child') && !process.permission.has('worker'),
    'TEDFD_CHILD_WORKER_DENIED');
  const rawOffer=sourceBytes(resolve(HERE,'offer.dat'),2097152); offer=JSON.parse(rawOffer);
  check(offer.runtimeAuthority===false && offer.allocationIssued===false &&
    offer.state==='SOURCE_ONLY_UNRUN_NOT_ALLOCATED' && hash(rawOffer)===process.env.TEDFD_OFFER_SHA,
    'TEDFD_INACTIVE_SOURCE_OFFER');
  same(process.argv,offer.leafProcessArgv); same(process.execArgv,offer.nodeFlags);
  same(process.execPath,offer.nodeIdentity.realpath); same(process.cwd(),offer.cwd);
  const guard=Number(process.env.ORIGO_GUARD);
  check(Number.isSafeInteger(guard)&&guard>1&&guard===process.ppid,'TEDFD_ACTUAL_GUARD_PARENT');
  same({...process.env},{...offer.environment,TEDFD_OFFER_SHA:hash(rawOffer),
    ORIGO_GUARD:String(guard),NODE_OPTIONS:'--max-old-space-size=64'});
  work=offer.work; same(process.argv[2],resolve(HERE,'cases.dat')); same(process.argv[3],work);
  const precheck=()=>{
    same(fs.readdirSync(HERE).sort(),offer.closedSourceDirs[0].names);
    for(const row of offer.sourceRows) fileIdentity(row);
    providerIdentity(offer.nodeIdentity);
    check(hash(sourceBytes(resolve(HERE,'offer.dat'),2097152))===hash(rawOffer),'TEDFD_OFFER_CHANGED');
  };
  precheck();
  const vectors=JSON.parse(sourceBytes(process.argv[2],65536));
  same(vectors.order,ORDER); same(vectors.cases.map(x=>x.id),ORDER);
  same(vectors.source,offer.subjectSource);
  const original=fileIdentity(vectors.source.collector),descriptor=fileIdentity(vectors.source.descriptor);
  const self=sourceBytes(fileURLToPath(import.meta.url),32768);
  check(vectors.fragments.length===19 && vectors.fragments.reduce((n,f)=>n+f.bytes,0)===6555,
    'TEDFD_COMPLETE_PROJECTIONS');
  const intervals=[];
  for(const f of vectors.fragments) {
    const a=original.subarray(f.sourceStartByte,f.sourceEndByteExclusive);
    const b=self.subarray(f.embeddedStartByte,f.embeddedEndByteExclusive);
    check(a.length===f.bytes&&b.length===f.bytes&&hash(a)===f.sha256&&hash(b)===f.sha256&&
      a.equals(b)&&a.equals(Buffer.from(f.literalUtf8)),'TEDFD_LITERAL_PROJECTION');
    check(!intervals.some(([lo,hi])=>f.embeddedStartByte<hi&&f.embeddedEndByteExclusive>lo),
      'TEDFD_DUPLICATE_PROJECTION'); intervals.push([f.embeddedStartByte,f.embeddedEndByteExclusive]);
  }
  const declaration=JSON.parse(descriptor);
  same(vectors.declarations,offer.controlDeclarations);
  same(declaration.requiredDirectFailureControls,vectors.declarations);
  record={state:'TEDFD01_SEVEN_DIRECT_HOST_CONTROLS_INCOMPLETE',complete:false,firstFailure:null,
    pid:process.pid,ppid:process.ppid,guardPid:guard,executable:process.execPath,
    argv:process.argv,execArgv:process.execArgv,environment:{...process.env},cwd:process.cwd(),
    offerSha256:hash(rawOffer),work,childDenied:true,workerDenied:true,
    sourcePreflightComplete:true,sourcePostflightComplete:false,projectionSpans:19,projectionBytes:6555,
    observations:[],active:null,nativeApiCalls:0,compilerImported:false,machineImported:false,
    nativeExecution:false,productAcceptance:false,resourceAcceptance:false};
  stage='cases';
  for(const vector of vectors.cases) {
    active={id:vector.id,matched:false}; record.active=active;
    const row=factory(vector,partial=>{active=partial;record.active=partial;});
    record.observations.push(row); record.active=null;
  }
  stage='postflight'; precheck(); record.sourcePostflightComplete=true;
  record.state='TEDFD01_SEVEN_DIRECT_HOST_CONTROLS_COMPLETE_REVIEW_REQUIRED'; record.complete=true;
  stage='report'; const written=reportWrite(work,record);
  const marker={kind:'TEDFD01_SEVEN_CONTROLS_RETURNED',pid:process.pid,ppid:process.ppid,
    guardPid:guard,observations:7,reportBytes:written.bytes,reportSha256:written.sha256,
    interpreterShutdownPending:true};
  check(Buffer.byteLength(JSON.stringify(marker)+'\n')<=512,'TEDFD_MARKER_BOUND');
  console.log(JSON.stringify(marker));
} catch(error) {
  if(record) {
    record.complete=false; record.state='TEDFD01_INCOMPLETE_REVIEW_REQUIRED';
    record.firstFailure={stage,name:error.name,code:error.code??null,message:String(error.message).slice(0,1024),
      stack:String(error.stack??error).slice(0,8192)};
    record.active=active;
    try { if(!reportAttempted) reportWrite(work,record); }
    catch(retentionError) { console.error(retentionError.stack??String(retentionError)); }
  }
  console.error(error.stack??String(error));process.exitCode=1;
}
