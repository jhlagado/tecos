// Same-binary/RAM bitwise vs planar-table CRC and complete native operations.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {crc32} from 'node:zlib';
import {assemble} from '../../../tools/tas.mjs';
import {symbols} from '../../../tools/dbg-sym.mjs';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'../../..');
const tecos=resolve(process.env.TECOS??join(root,'../tec-os'));
const {boot,standardCard,volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const sha=b=>createHash('sha256').update(b).digest('hex');
const files=['ident.asm','bdprobe.asm','jsprobe.asm','jio.asm','jprep.asm','jcheck.asm','japply.asm','jwcore.asm','ovprobe.asm','orig.asm','edit.asm','cache.asm','spans.asm','index.asm','idcore.asm','crc32.asm'];
const sources=Object.fromEntries(files.map(f=>[f,sha(readFileSync(join(root,'experimental/ted-paged/src',f)))]));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url)));
const binaries={};
for(const [key,src,out]of [['identity','ident.asm','IDENT.COM'],['save','jsprobe.asm','JS.COM']]) {
  const b=await assemble({dir:join(root,'experimental/ted-paged/src'),root:src,out});assert.equal(b.code,0,b.console);
  binaries[key]={...b,name:out,s:Object.fromEntries(symbols(b.dbg))};
}
const rows=[],word=(m,p)=>m.read(p)|m.read(p+1)<<8,wide=(m,p)=>word(m,p)+word(m,p+2)*65536;
const put=(m,p,n)=>{for(let i=0;i<4;i++)m.write(p+i,n>>>i*8&255);};
const ram=(m,p,n)=>Buffer.from(Array.from({length:n},(_,i)=>m.read(p+i)));
function rig(key,source,fast) {
  const b=binaries[key],s=b.s,image=standardCard(),a=volume(image,'A');
  a.write(b.name,b.bytes);a.write('SOURCE.TXT',source);a.write('KEEP.BIN',Buffer.from([0,26,255,13,10]));
  const keep=Buffer.from(a.read('KEEP.BIN')),m=boot(image),cpu=m.cpu.cpu;
  m.type(b.name.split('.')[0]+'\r');m.runUntil(()=>m.pc===s.PARK,1_000_000_000);
  m.write(s.CRCFAST,fast);let calls=[];const step=m.step.bind(m);
  m.step=()=>{if(m.pc===5)calls.push({fn:cpu.c,de:cpu.d*256+cpu.e});return step();};
  function call(name,limit=8_000_000_000) {
    const at=calls.length,start=m.cycles;
    cpu.sp=s.STACK-2;m.write(cpu.sp,s.PARK&255);m.write(cpu.sp+1,s.PARK>>8);cpu.pc=s[name];
    m.runUntil(()=>m.pc===s.PARK,limit,name);assert.deepEqual(m.violations,[]);
    const field=name.startsWith('ED')?s.EDERR:name.startsWith('ID')?s.IDERR:name.startsWith('OV')?s.OVERR:s.JERR;
    const seen=calls.slice(at),write=seen.filter(t=>t.fn===34);
    assert.deepEqual(Buffer.from(volume(image,'A').read('KEEP.BIN')),keep);
    return {error:field===undefined?0:m.read(field),result:s.JRESULT?m.read(s.JRESULT):undefined,
      cycles:m.cycles-start,secondsAt4MHz:(m.cycles-start)/4_000_000,
      sourceWrites:write.filter(t=>t.de===s.JSRCFCB).length,
      privateWrites:write.filter(t=>t.de!==s.JSRCFCB).length,
      sequentialReads:seen.filter(t=>t.fn===20).length,
      mutationCalls:seen.filter(t=>[19,22,23,30,34,40].includes(t.fn)).length};
  }
  // Existing helpers name scalar field addresses, not symbol strings.
  return {s,m,cpu,image,call,calls};
}
const raw=rig('identity',Buffer.from([26]),1),{m,cpu,s}=raw;
assert.equal(s.CRCTAB&255,0);assert.equal(s.CRCTAB,0x7000);
for(let i=0;i<256;i++){m.write(s.CRCTAB-256+i,0x5a);m.write(s.CRCTAB+1024+i,0xa5);}
let seed=0x5eed1234;
const bytes=n=>Buffer.from(Array.from({length:n},()=>{seed^=seed<<13;seed^=seed>>>17;seed^=seed<<5;return seed&255;}));
function check(data,initial,fast,{cold=false}={}) {
  const pos=0x6000;m.write(s.CRCFAST,fast);
  if(cold){m.write(s.CRCSET,0);for(let i=0;i<1024;i++)m.write(s.CRCTAB+i,0xee);}
  for(let i=-16;i<data.length+16;i++)m.write(pos+i,0x6d);data.forEach((b,i)=>m.write(pos+i,b));
  cpu.d=initial>>>24;cpu.e=initial>>>16&255;cpu.h=initial>>>8&255;cpu.l=initial&255;
  cpu.c=data.length&255;cpu.b=0x91;cpu.ix=pos;cpu.iy=0x4b69;
  const tableBefore=ram(m,s.CRCTAB,1024),r=raw.call('CRCRUN');
  const actual=(cpu.d*0x1000000+cpu.e*65536+cpu.h*256+cpu.l)>>>0;
  const expected=(crc32(data,(initial^0xffffffff)>>>0)^0xffffffff)>>>0;
  assert.equal(actual,expected);assert.equal(cpu.ix,pos+data.length);assert.equal(cpu.iy,0x4b69);
  assert.equal(cpu.c,0);assert.equal(cpu.b,0);
  assert.deepEqual(ram(m,pos,data.length),data);assert.deepEqual(ram(m,pos-16,16),Buffer.alloc(16,0x6d));assert.deepEqual(ram(m,pos+data.length,16),Buffer.alloc(16,0x6d));
  assert.deepEqual(ram(m,s.CRCTAB-256,256),Buffer.alloc(256,0x5a));assert.deepEqual(ram(m,s.CRCTAB+1024,256),Buffer.alloc(256,0xa5));
  if(!fast)assert.deepEqual(ram(m,s.CRCTAB,1024),tableBefore);
  if(fast)for(let i=0;i<256;i++){
    const expectedEntry=(crc32(Buffer.from([i]),0xffffffff)^0xffffffff)>>>0;
    const actualEntry=m.read(s.CRCTAB+i)+m.read(s.CRCTAB+256+i)*256+m.read(s.CRCTAB+512+i)*65536+m.read(s.CRCTAB+768+i)*0x1000000;
    assert.equal(actualEntry>>>0,expectedEntry);}
  return {fast,cold,bytes:data.length,initial:initial>>>0,rawCrc32:actual,...r};
}
rows.push({case:'cold initialization preserves nondefault running CRC/count/input and generates every planar entry',...check(bytes(17),0x12345678,1,{cold:true})});
for(const initial of [0,0xffffffff,0x12345678])for(const n of [1,2,3,7,15,16,31,32,127,128,129,255,256]) {
  const data=bytes(n),samples=[check(data,initial,0),check(data,initial,1)];
  rows.push({case:'raw update and exact count/register/input/table bounds against independent zlib',bytes:n,initial:initial>>>0,samples,ratio:samples[0].cycles/samples[1].cycles});
}
rows.push({case:'canonical check vector and lazy reinitialization',...check(Buffer.from('123456789'),0xffffffff,1,{cold:true})});
rows.push({case:'all byte values, C=0 means 256',samples:[check(Buffer.from(Array.from({length:256},(_,i)=>i)),0xffffffff,0),check(Buffer.from(Array.from({length:256},(_,i)=>i)),0xffffffff,1)]});
const source=Buffer.concat([Buffer.alloc(65537,65),Buffer.from([26])]);
const identities=[];
for(const fast of [0,1]) {
  const r=rig('identity',source,fast),before=sha(Buffer.from(r.image));
  const capture=r.call('IDCAP');assert.equal(capture.error,0);const base=ram(r.m,r.s.IDBASE,25);
  const verify=r.call('IDVERIFY');assert.equal(verify.error,0);assert.equal(verify.sequentialReads,514);
  assert.equal(verify.mutationCalls,0);assert.equal(sha(Buffer.from(r.image)),before);
  assert.equal(wide(r.m,r.s.IDCRC),crc32(Buffer.from(volume(r.image,'A').read('SOURCE.TXT'))));
  identities.push({fast,capture,verify,identity:base.toString('hex')});
}
assert.equal(identities[0].identity,identities[1].identity);
rows.push({case:'whole-source capture/verification independent machines same binary and total RAM; cold initialization included only in capture',samples:identities,verifyRatio:identities[0].verify.cycles/identities[1].verify.cycles});
for(const [length,dense]of [[65537,false],[8192,true]]) {
  const samples=[];
  for(const fast of [0,1]) {
    const original=Buffer.alloc(length,65),r=rig('save',Buffer.concat([original,Buffer.from([26])]),fast),{m,s}=r;
    for(const name of ['EDINIT','IDCAP','OVINIT'])assert.equal(r.call(name).error,0,name);
    const model=Buffer.from(original),physical=Buffer.from(volume(r.image,'A').read('SOURCE.TXT'));
    for(let at=dense?0:65536;at<length;at+=1024) {
      const n=Math.min(dense?1024:1,length-at);put(m,s.EDITPOS,at);put(m,s.DELETE,n);m.write(s.PUTLEN,n&255);m.write(s.PUTLEN+1,n>>8);
      for(let i=0;i<n;i++)m.write(s.PUTBUF+i,33);assert.equal(r.call('EDREPL').error,0);model.fill(33,at,at+n);
    }
    const saved=r.call('JSAVE');assert.equal(saved.error,0);assert.equal(saved.result,2);
    const expected=Buffer.from(physical);model.copy(expected);if(length%128)expected.fill(26,length,Math.ceil(length/128)*128);
    assert.deepEqual(Buffer.from(volume(r.image,'A').read('SOURCE.TXT')),expected);assert.equal(wide(m,s.IDBASE),crc32(expected));
    const retired=r.call('JRETIRE');assert.equal(retired.error,0);assert.equal(retired.sourceWrites,0);
    samples.push({fast,saved,retired,sourceSha256:sha(expected)});
  }
  assert.equal(samples[0].sourceSha256,samples[1].sourceSha256);
  for(const field of ['sourceWrites','privateWrites','mutationCalls'])assert.equal(samples[0].saved[field],samples[1].saved[field]);
  rows.push({case:'complete native Save and retirement, independent machines same binary/total RAM; prior setup includes table initialization',length,dense,samples,saveRatio:samples[0].saved.cycles/samples[1].saved.cycles,retirementRatio:samples[0].retired.cycles/samples[1].retired.cycles});
  console.log(`CRC comparison: ${length} ${dense?'dense':'sparse'} Save passed`);
}
for(const[f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/crc.json'));mkdirSync(dirname(out),{recursive:true});
writeFileSync(out,JSON.stringify({scope:'Planar CRC independent raw oracle plus same-binary/declared-RAM identity and Save comparisons; all source freshness/serialization unchanged. No latency target, hardware, arbitrary RAM damage or review acceptance.',node:process.version,externalCrcTableBytes:1024,crcTableStart:s.CRCTAB,crcTableEnd:s.CRCTAB+1024,binaries:Object.fromEntries(Object.entries(binaries).map(([k,b])=>[k,{bytes:b.bytes.length,sha256:sha(b.bytes)}])),sources,runnerSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');
console.log(`CRC: ${rows.length} native cases passed; ${out}`);
