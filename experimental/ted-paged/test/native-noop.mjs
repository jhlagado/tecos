// Same-binary/RAM unchanged-Save comparison with a fresh source fingerprint.
import assert from 'node:assert/strict';
import { crc32 } from 'node:zlib';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { dirname, resolve, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { createHash } from 'node:crypto';
import { assemble } from '../../../tools/tas.mjs';
import { symbols } from '../../../tools/dbg-sym.mjs';
const root = resolve(dirname(fileURLToPath(import.meta.url)), '../../..');
const tecos = resolve(process.env.TECOS ?? join(root, '../tec-os'));
const { boot, standardCard, volume } = await import(pathToFileURL(join(tecos, 'test/lib/fixtures.mjs')));
const sha = b => createHash('sha256').update(b).digest('hex');
const files = ['rprobe.asm', 'rcparse.asm', 'rcsource.asm', 'rcrepair.asm', 'jsprobe.asm', 'jio.asm', 'jprep.asm', 'jcheck.asm', 'japply.asm', 'jwcore.asm', 'jwcold.asm', 'ovprobe.asm', 'orig.asm', 'edit.asm', 'cache.asm', 'spans.asm', 'index.asm', 'idcore.asm', 'crc32.asm'];
const sourceHashes = Object.fromEntries(files.map(f => [f, sha(readFileSync(join(root, 'experimental/ted-paged/src', f)))]));
const runnerHash = sha(readFileSync(fileURLToPath(import.meta.url)));
const bin = await assemble({ dir: join(root, 'experimental/ted-paged/src'), root: 'rprobe.asm', out: 'RT.COM' });
assert.equal(bin.code, 0, bin.console);
const s = Object.fromEntries(symbols(bin.dbg)), rows = [];
const appendRow=rows.push.bind(rows);rows.push=(...items)=>{for(const item of items)console.log('Checked: '+item.case);return appendRow(...items);};
const word = (m, p) => m.read(p) | m.read(p + 1) << 8;
const wide = (m, p) => word(m, p) + word(m, p + 2) * 65536;
const put = (m, p, n) => { for (let i = 0; i < 4; i++) m.write(p + i, n >>> i * 8 & 255); };
const ram = (m, p, n) => Buffer.from(Array.from({ length: n }, (_, i) => m.read(p + i)));
const keeper = Buffer.from(Array.from({length: 256}, (_, i) => i));
function machine(image) {
  const m = boot(image), cpu = m.cpu.cpu, trace = [], faults = [];
  m.type('RT\r'); m.runUntil(() => m.pc === s.PARK, 1_000_000_000);
  const base = m.step.bind(m); let pending;
  m.step = () => {
    if (m.pc === 5) {
      const fn = cpu.c, de = cpu.d * 256 + cpu.e;
      trace.push({ fn, de, record: wide(m, s.JRNUM) });
      const f = faults.find(f => !f.hit && f.fn === fn && (f.target === null || s[f.target] === de) && (f.phase === undefined || m.read(s.JPHASE) === f.phase));
      if (f) {
        f.hit = true; const ret = { pc: word(m, cpu.sp), sp: cpu.sp + 2 };
        if (f.mode === 'refuse') { cpu.pc = ret.pc; cpu.sp = ret.sp; cpu.a = cpu.l = 255; cpu.h = cpu.b = 1; }
        else pending = ret;
      }
    }
    const result = base();
    if (pending && m.pc === pending.pc && cpu.sp === pending.sp) {
      cpu.a = cpu.l = 255; cpu.h = cpu.b = 1; pending = null;
    }
    return result;
  };
  const call = name => {
    const start = m.cycles, at = trace.length;
    cpu.sp = s.STACK - 2; m.write(cpu.sp, s.PARK & 255); m.write(cpu.sp + 1, s.PARK >> 8); cpu.pc = s[name];
    m.runUntil(() => m.pc === s.PARK, 3_000_000_000, name); assert.deepEqual(m.violations, []);
    return { error: m.read(name.startsWith('ED') ? s.EDERR : name.startsWith('ID') ? s.IDERR : name.startsWith('OV') ? s.OVERR : s.JERR),
      result: m.read(s.JRESULT), action: m.read(s.RCACTION), cycles: m.cycles - start, secondsAt4MHz: (m.cycles - start) / 4_000_000,
      sourceRecordWriteAttempts: trace.slice(at).filter(t => t.fn === 34 && t.de === s.JSRCFCB).length,
      journalRecordWriteAttempts: trace.slice(at).filter(t => t.fn === 34 && [s.JFCB0, s.JFCB1].includes(t.de)).length };
  };
  const bdos = (fn, param) => { m.write(s.OVFN, fn); m.write(s.OVPARAM, param & 255); m.write(s.OVPARAM + 1, param >> 8); call('OVCALL'); return m.read(s.OVRES); };
  const write = (name, record, bytes) => {
    const fcb = s.PUTBUF + 512;
    for (let j = 0; j < 36; j++) m.write(fcb + j, 0);
    const [base, ext = ''] = name.split('.'); Buffer.from(base.padEnd(8, ' ') + ext.padEnd(3, ' ')).forEach((b, i) => m.write(fcb + 1 + i, b));
    assert.ok(bdos(15, fcb) < 4); m.write(fcb + 33, record & 255); m.write(fcb + 34, record >> 8 & 255); m.write(fcb + 35, record >> 16);
    bytes.forEach((b, i) => m.write(s.PUTBUF + i, b)); assert.equal(bdos(26, s.PUTBUF), 0); assert.equal(bdos(34, fcb), 0);
    assert.ok(bdos(16, fcb) < 4); assert.equal(bdos(48, 0), 0);
  };
  return { m, cpu, image, trace, faults, call, write, bdos };
}
function producer({ degraded = true, abort = false, reserve = null, length = 1025 } = {}) {
  const image = standardCard(), a = volume(image, 'A'), model = Buffer.from(Array.from({length}, (_, i) => 65 + i % 26));
  a.write('RT.COM', bin.bytes); a.write('SOURCE.TXT', Buffer.concat([model, Buffer.from([26])])); a.write('KEEP.BIN', keeper);
  const initialFree=a.freeBytes();
  if(reserve!==null)a.write('FILL.BIN',new Uint8Array(a.freeBytes()-reserve));
  const before = Buffer.from(a.read('SOURCE.TXT')), r = machine(image);
  for (const name of ['EDINIT', 'IDCAP', 'OVINIT']) assert.equal(r.call(name).error, 0, name);
  put(r.m, s.EDITPOS, 0); put(r.m, s.DELETE, 1); r.m.write(s.PUTLEN, 1); r.m.write(s.PUTLEN + 1, 0); r.m.write(s.PUTBUF, 33);
  assert.equal(r.call('EDREPL').error, 0);
  if (abort) r.faults.push({ fn:34, target:'JSRCFCB', phase:2, mode:'after' });
  if (degraded) r.faults.push({ fn:34, target:'JFCB1', phase:abort ? 6 : 3, mode:'refuse' });
  const result = r.call('JSAVE'); assert.equal(result.error, abort ? 2 : 0, JSON.stringify(result));
  assert.equal(result.result, abort ? 3 : 2); assert.equal(r.m.read(s.JOWN), 1); assert.equal(r.m.read(s.JTERM), abort ? 2 : 1);
  for (const f of r.faults) assert.ok(f.hit);
  const source = Buffer.from(volume(image, 'A').read('SOURCE.TXT'));
  if (abort) assert.deepEqual(source, before); else assert.equal(source[0], 33);
  const markRecord = wide(r.m, s.JLASTREC), marker0 = Buffer.from(volume(image, 'A').read('EDIT.JA0').subarray(markRecord * 128, markRecord * 128 + 512));
  assert.equal(marker0.toString('ascii', 0, 4), abort ? 'TJA1' : 'TJC1');
  if (degraded) assert.deepEqual(Buffer.from(volume(image, 'A').read('EDIT.JA1').subarray(markRecord * 128, markRecord * 128 + 512)), Buffer.alloc(512));
  return { ...r, source, sourceBefore:before, marker0, markRecord, abort, initialFree };
}

function mutations(r,start){return r.trace.slice(start).filter(x=>[19,22,23,30,34,40].includes(x.fn));}
function noop(r,opt=1){assert.equal(r.bdos(48,0),0);r.m.write(s.JPOPT,opt);r.m.write(s.VALID0,0);r.m.write(s.VALID1,0);r.m.write(s.OVCVALID,0);
 const before=Buffer.from(r.image),start=r.trace.length;let writes=0;r.m.sd.onWrite=()=>writes++;
 const result=r.call('JSAVE');r.m.sd.onWrite=undefined;const changed=mutations(r,start);
 if(opt&&result.error===0){assert.equal(result.result,1);assert.equal(changed.length,0);assert.equal(sha(r.image),sha(before),'read-only Save changed persisted card bytes');}
 return {...result,mutatingBdosCalls:changed.length,physicalSectorWriteCallbacks:writes,sourceFingerprintRecords:r.trace.slice(start).filter(x=>x.fn===20&&x.de===s.IDFCB).length};
}
function edit(r,at,text){const bytes=Buffer.from(text);put(r.m,s.EDITPOS,at);put(r.m,s.DELETE,bytes.length);r.m.write(s.PUTLEN,bytes.length&255);r.m.write(s.PUTLEN+1,bytes.length>>8);bytes.forEach((b,i)=>r.m.write(s.PUTBUF+i,b));assert.equal(r.call('EDREPL').error,0);assert.equal(r.m.read(s.EDDIRTY),1);}
for(const length of [1025,65537]){
 const samples=[];
 for(const opt of [0,1]){const r=producer({degraded:false,length});assert.equal(r.m.read(s.EDDIRTY),0);assert.equal(r.m.read(s.JSYNC),1);const result=noop(r,opt);assert.equal(result.error,0);assert.equal(result.result,1);assert.equal(result.sourceRecordWriteAttempts,0);assert.ok(result.sourceFingerprintRecords>=r.source.length/128);samples.push({opt,...result});if(opt){assert.ok(volume(r.image,'A').find('EDIT.JA0'));assert.equal(volume(r.image,'A').find('EDIT.WT0'),undefined);}}
 assert.ok(samples[1].cycles<samples[0].cycles);rows.push({case:'same binary/RAM and same first-Save setup; optimized repeat Save verifies source once and retains completed journals',length,samples,ratio:samples[0].cycles/samples[1].cycles});
}
console.log('Unchanged Save: equal-RAM comparisons passed');
const baseline=producer({degraded:false}),reserve=baseline.initialFree-volume(baseline.image,'A').freeBytes();
const full=producer({degraded:false,reserve});assert.equal(volume(full.image,'A').freeBytes(),0);const fullResult=noop(full);assert.equal(fullResult.error,0);assert.ok(volume(full.image,'A').find('EDIT.JA0'));assert.equal(volume(full.image,'A').find('EDIT.WT0'),undefined);
rows.push({case:'repeat unchanged Save succeeds on actual full data area without allocating witness or deleting recovery proof',...fullResult});
const directory=producer({degraded:false});for(let i=0;i<512;i++){const f=s.PUTBUF+512;for(let j=0;j<36;j++)directory.m.write(f+j,0);Buffer.from('F'+String(i).padStart(7,'0')+'TMP').forEach((b,j)=>directory.m.write(f+1+j,b));if(directory.bdos(22,f)===255)break;assert.ok(directory.bdos(16,f)<4);assert.notEqual(i,511);}
const dirResult=noop(directory);assert.equal(dirResult.error,0);assert.ok(volume(directory.image,'A').find('EDIT.JA0'));rows.push({case:'repeat unchanged Save succeeds on actual full directory without mutation',...dirResult});
const changed=producer({degraded:false});edit(changed,1,'?');let result=changed.call('JSAVE');assert.equal(result.error,0);assert.equal(result.result,2);assert.ok(result.sourceRecordWriteAttempts>0);assert.equal(changed.m.read(s.EDDIRTY),0);const again=noop(changed);assert.equal(again.error,0);
rows.push({case:'accepted replacement invalidates saved proof and commits changed text; later repeat returns read-only',save:result,repeat:again});
const same=producer({degraded:false});edit(same,0,'!');result=same.call('JSAVE');assert.equal(result.error,0);assert.equal(result.result,1);assert.equal(same.m.read(s.EDDIRTY),0);assert.equal(noop(same).error,0);rows.push({case:'equal-byte replacement is conservatively dirty until full comparison proves unchanged',...result});
const failed=producer({degraded:false});put(failed.m,s.EDITPOS,99999);failed.m.write(s.PUTLEN,1);failed.m.write(s.PUTLEN+1,0);failed.m.write(s.PUTBUF,33);put(failed.m,s.DELETE,1);assert.equal(failed.call('EDREPL').error,1);assert.equal(failed.m.read(s.EDDIRTY),0);assert.equal(noop(failed).error,0);rows.push({case:'failed range edit leaves accepted document and saved proof unchanged'});
const io=producer({degraded:false});io.faults.push({fn:34,target:null,mode:'after'});put(io.m,s.EDITPOS,1);put(io.m,s.DELETE,1);io.m.write(s.PUTLEN,1);io.m.write(s.PUTLEN+1,0);io.m.write(s.PUTBUF,63);assert.equal(io.call('EDREPL').error,2);assert.ok(io.faults.at(-1).hit);assert.equal(io.m.read(s.EDDIRTY),0);assert.equal(noop(io).error,0);rows.push({case:'failed private edit write cannot falsely invalidate or change the accepted saved document'});
const ext=producer({degraded:false}),outside=Buffer.from(ext.source.subarray(0,128));outside[1]=35;ext.write('SOURCE.TXT',0,outside);const card=Buffer.from(ext.image),extResult=noop(ext);assert.equal(extResult.error,3);assert.equal(sha(ext.image),sha(card),'conflict path changed persisted card');assert.ok(volume(ext.image,'A').find('EDIT.JA0'));assert.equal(volume(ext.image,'A').find('EDIT.WT0'),undefined);rows.push({case:'fresh source fingerprint detects competing native write before retirement, preserving source and prior journals',...extResult});
const recap=producer({degraded:false}),newer=Buffer.from(recap.source.subarray(0,128));newer[1]=35;recap.write('SOURCE.TXT',0,newer);assert.equal(recap.call('IDCAP').error,0);result=recap.call('JSAVE');assert.equal(result.error,0);assert.equal(result.result,2);assert.ok(result.sourceRecordWriteAttempts>0);assert.deepEqual(Buffer.from(volume(recap.image,'A').read('SOURCE.TXT')),recap.source);rows.push({case:'recaptured source baseline cannot make an old clean flag falsely claim document equality',...result});
const work=producer({degraded:false});work.m.write(s.OVWORK,2);const workResult=noop(work);assert.equal(workResult.error,3);assert.equal(workResult.mutatingBdosCalls,0);rows.push({case:'changed work-drive context is refused before the optimized path',...workResult});
const degraded=producer({degraded:true});assert.equal(degraded.m.read(s.JDEGRADE),1);const degResult=noop(degraded);assert.equal(degResult.error,0);assert.equal(degraded.m.read(s.JDEGRADE),1);assert.ok(volume(degraded.image,'A').find('EDIT.JA0'));rows.push({case:'read-only repeat preserves pending replica-repair status and its valid receipt',...degResult});
const out=resolve(process.argv[2]??join(root,'build/ted-paged/noop.json'));mkdirSync(dirname(out),{recursive:true});
for(const[f,h]of Object.entries(sourceHashes))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h,`source changed ${f}`);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerHash);
writeFileSync(out,JSON.stringify({scope:'Live unchanged-document Save proof with fresh whole-source identity; same binary/RAM flag comparison, no production ownership or hardware/performance acceptance.',node:process.version,externalHintBytes: 2048, externalCrcTableBytes: 1024, binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),sources:sourceHashes,runnerSha256:runnerHash,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),comparison:'Independent native machines, identical first-Save setup, same compiled binary/RAM; JPOPT flag differs only for measured call. PG1/payload caches invalidated equally; lower ROM cache state after deterministic setup is not reset.',cases:rows.length,rows},null,2)+'\n');
console.log(`Unchanged Save: ${rows.length} native cases passed; ${out}`);
