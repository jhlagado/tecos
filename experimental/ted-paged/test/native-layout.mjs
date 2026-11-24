// Compact same-RAM layout, poisoned external hint arena and linked live/cold window.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync,mkdtempSync,cpSync,rmSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {tmpdir} from 'node:os';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {crc32} from 'node:zlib';
import {assemble} from '../../../tools/tas.mjs';
import {symbols} from '../../../tools/dbg-sym.mjs';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'../../..');
const tecos=resolve(process.env.TECOS??join(root,'../tec-os'));
const {boot,standardCard,volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const sha=b=>createHash('sha256').update(b).digest('hex');
const files=['allprobe.asm','window.asm','rprobe.asm','rcparse.asm','rcsource.asm','rcrepair.asm','jsprobe.asm','jio.asm','jprep.asm','jcheck.asm','japply.asm','jwcore.asm','jwcold.asm','ovprobe.asm','orig.asm','edit.asm','cache.asm','spans.asm','index.asm','idcore.asm','crc32.asm'];
const sourceHashes=Object.fromEntries(files.map(f=>[f,sha(readFileSync(join(root,'experimental/ted-paged/src',f)))]));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url)));
const bins={};
for(const [name,src]of [['live','jsprobe.asm'],['cold','rprobe.asm'],['linked','allprobe.asm']]) {
 const r=await assemble({dir:join(root,'experimental/ted-paged/src'),root:src,out:'ALL.COM'});assert.equal(r.code,0,r.console);bins[name]=r;
}
assert.equal(bins.live.bytes.length,11163);assert.equal(bins.cold.bytes.length,13134);
const bin=bins.linked,s=Object.fromEntries(symbols(bin.dbg)),rows=[];
const word=(m,p)=>m.read(p)|m.read(p+1)<<8,wide=(m,p)=>word(m,p)+word(m,p+2)*65536;
const put=(m,p,n)=>{for(let i=0;i<4;i++)m.write(p+i,n>>>i*8&255);};
const ram=(m,p,n)=>Buffer.from(Array.from({length:n},(_,i)=>m.read(p+i)));
const ranges=[['code/state',0x100,0x100+bin.bytes.length],['stack',s.STACK-256,s.STACK],
 ['source cache 0',s.CACHE0,s.CACHE0+s.PAGESIZE],['source cache 1',s.CACHE1,s.CACHE1+s.PAGESIZE],
 ['original hints',s.OVHINT,s.OVHEND],['insert buffer',s.PUTBUF,s.PUTBUF+1024],
 ['read buffer',s.READBUF,s.READBUF+128],['index write record',s.LOGBUF,s.LOGBUF+128],
 ['window',s.WBUF,s.WBUF+1024],['window stage',s.WSTAGE,s.WSTAGE+512],['window output',s.WOUT,s.WOUT+128],
 ...['JBEFORE','JAFTER','JPACK','JHEAD','JMARK','RCHEAD','RCCUR'].map(n=>[n,s[n],s[n]+512]),
 ['CRC table',s.CRCTAB,s.CRCTAB+1024]].sort((a,b)=>a[1]-b[1]);
for(let i=0;i<ranges.length;i++) {const [name,start,end]=ranges[i];assert.ok(Number.isInteger(start)&&end>start,name);assert.ok(end<=0x7400,name);if(i)assert.ok(ranges[i-1][2]<=start,name+' overlap');}
assert.equal(s.OVHINT,0x4800);assert.equal(s.OVHEND,0x5000);assert.equal(s.OVHEND,s.PUTBUF);
assert.equal(s.CACHE1+s.PAGESIZE,s.OVHINT);assert.equal(bin.bytes.length,14362);
const reservedBytes=ranges.reduce((n,[,start,end])=>n+end-start,0);assert.equal(reservedBytes,26266);
rows.push({case:'assembled live/cold/linked code and disjoint declared arenas, same total RAM with hints external',ranges,reservedBytes,linkedLowCodeFreeBytes:0x3e00-0x100-bin.bytes.length});
function machine(image) {
 const m=boot(image),cpu=m.cpu.cpu;m.type('ALL\r');m.runUntil(()=>m.pc===s.PARK,1_000_000_000);
 assert.ok(word(m,6)>=0x7400,'reference TPA contains all declared arenas');
 const trace=[],step=m.step.bind(m);m.step=()=>{if(m.pc===5)trace.push({fn:cpu.c,de:cpu.d*256+cpu.e});return step();};
 function call(name) {
  const at=trace.length,start=m.cycles;cpu.sp=s.STACK-2;m.write(cpu.sp,s.PARK&255);m.write(cpu.sp+1,s.PARK>>8);cpu.pc=s[name];
  m.runUntil(()=>m.pc===s.PARK,5_000_000_000,name);assert.deepEqual(m.violations,[]);
  const field=name.startsWith('W')?s.WERR:name.startsWith('ED')?s.EDERR:name.startsWith('ID')?s.IDERR:name.startsWith('OV')?s.OVERR:s.JERR;
  return {error:m.read(field),result:m.read(s.JRESULT),action:m.read(s.RCACTION),cycles:m.cycles-start,sourceWrites:trace.slice(at).filter(t=>t.fn===34&&t.de===s.JSRCFCB).length,bdosCalls:trace.length-at};
 }
 return {m,cpu,trace,call};
}
const image=standardCard(),a=volume(image,'A'),model=Buffer.from(Array.from({length:65537},(_,i)=>65+i%26));
model[600]=0;model[601]=233;model[700]=13;model[701]=10;
a.write('ALL.COM',bin.bytes);a.write('SOURCE.TXT',Buffer.concat([model,Buffer.from([26])]));a.write('KEEP.BIN',Buffer.from([0,255,26,13,10]));
const original=Buffer.from(a.read('SOURCE.TXT')),keep=Buffer.from(a.read('KEEP.BIN')),r=machine(image),{m,call}=r;
assert.equal(call('WOPEN').error,0);assert.equal(call('IDCAP').error,0);
for(let i=-16;i<2064;i++)m.write(s.OVHINT+i,0xa5);
const sourceBefore=Buffer.from(volume(image,'A').read('SOURCE.TXT'));assert.equal(call('OVINIT').error,0);
assert.deepEqual(ram(m,s.OVHINT,2048),Buffer.alloc(2048));
assert.deepEqual(ram(m,s.OVHINT-16,16),Buffer.alloc(16,0xa5));assert.deepEqual(ram(m,s.OVHEND,16),Buffer.alloc(16,0xa5));
assert.deepEqual(Buffer.from(volume(image,'A').read('SOURCE.TXT')),sourceBefore);
rows.push({case:'OVINIT clears poisoned external hints without touching adjacent cache/insert bytes or source'});
const tags=[0,1,511,512,513,1023,1024,0x1ffff];
for(const n of tags){put(m,s.OVREC,n);call('OVHLOC');assert.equal(r.cpu.h*256+r.cpu.l,s.OVHINT+(n&511)*4);}
rows.push({case:'hint addresses stay within all 512 slots across collision and high-record inputs',records:tags});
put(m,s.OVREC,511);assert.equal(call('OVBACK').error,0);assert.equal(wide(m,s.OVHINT+511*4),1);
assert.deepEqual(ram(m,s.OVHEND,16),Buffer.alloc(16,0xa5));assert.equal(wide(m,s.OVCNT),1);
rows.push({case:'real checked backup publishes last hint slot without overwriting insert-buffer boundary'});
function move(n){put(m,s.WREQ,n);assert.equal(call('WMOVE').error,0);}
function replace(byte){assert.equal(call('WDEL').error,0);m.write(s.WCHAR,byte);assert.equal(call('WINS').error,0);}
function checkWindow(){const actual=Buffer.alloc(model.length);for(let at=0;at<model.length;at+=128){put(m,s.WDPOS,at);m.write(s.WREADLEN,128);m.write(s.WREADLEN+1,0);assert.equal(call('WREAD').error,0);ram(m,s.WOUT,word(m,s.WCOUNT)).copy(actual,at);}assert.deepEqual(actual,model);}
move(100);const beforeTyping=r.trace.length;
for(let i=0;i<100;i++){const b=97+i%26;replace(b);model[100+i]=b;}
assert.equal(r.trace.length,beforeTyping);assert.equal(m.read(s.WDIRTY),1);assert.equal(m.read(s.WUNSAVE),1);
assert.deepEqual(Buffer.from(volume(image,'A').read('SOURCE.TXT')),original);call('WGETLEN');assert.equal(wide(m,s.WDOC),65537);
rows.push({case:'linked 100-character fixed-size replace burst remains in window RAM with zero BDOS and unchanged source'});
assert.equal(call('WSPILL').error,0);assert.equal(m.read(s.WDIRTY),0);const first=call('JSAVE');assert.equal(first.error,0);assert.equal(first.result,2);assert.equal(first.sourceWrites,3);
const expected=Buffer.from(original);model.copy(expected);expected.fill(26,model.length,Math.ceil(model.length/128)*128);
assert.deepEqual(Buffer.from(volume(image,'A').read('SOURCE.TXT')),expected);assert.equal(wide(m,s.IDBASE),crc32(expected));checkWindow();
rows.push({case:'linked window spill and complete native Save preserve all 65,537 logical bytes and physical padding',...first});
for(const rec of [0,512]){m.write(s.OVCVALID,0);for(let i=0;i<3;i++)m.write(s.FCB+33+i,rec>>>i*8&255);m.write(s.DEST,s.READBUF&255);m.write(s.DEST+1,s.READBUF>>8);assert.equal(call('OVREAD').error,0);assert.deepEqual(ram(m,s.READBUF,128),original.subarray(rec*128,(rec+1)*128));}
rows.push({case:'relocated hints resolve original-record collision after source Save, never confusing original/current-before bytes'});
move(65536);replace(33);model[65536]=33;assert.equal(call('WSPILL').error,0);
const second=call('JSAVE');assert.equal(second.error,0);assert.equal(second.result,2);assert.equal(second.sourceWrites,1);assert.equal(wide(m,s.JSEQ),2);
model.copy(expected);assert.deepEqual(Buffer.from(volume(image,'A').read('SOURCE.TXT')),expected);checkWindow();assert.deepEqual(Buffer.from(volume(image,'A').read('KEEP.BIN')),keep);
rows.push({case:'second linked Save at the 64 KiB boundary retains accepted window/core text and latest-before recovery',...second});
const cold=[];
for(let i=0;i<2;i++){const c=machine(image);for(let j=0;j<2048;j++)c.m.write(s.OVHINT+j,0x5a);put(c.m,s.RCSEQ,2);const card=sha(Buffer.from(image)),result=c.call('RCRECOV');assert.equal(result.error,0);assert.equal(result.action,2);assert.equal(result.sourceWrites,0);assert.equal(sha(Buffer.from(image)),card);assert.deepEqual(ram(c.m,s.OVHINT,2048),Buffer.alloc(2048,0x5a));assert.deepEqual(Buffer.from(volume(image,'A').read('SOURCE.TXT')),expected);cold.push(result);}
rows.push({case:'two fresh linked cold recoveries verify committed text without reading/initializing live hint state or writing card',samples:cold});
const dir=mkdtempSync(join(tmpdir(),'ted-layout-'));
try{cpSync(join(root,'experimental/ted-paged/src'),dir,{recursive:true});const path=join(dir,'edit.asm');const text=readFileSync(path,'utf8');assert.ok(text.includes('PAGEBITS  EQU   10'));writeFileSync(path,text.replace('PAGEBITS  EQU   10','PAGEBITS  EQU   11'));
 const invalid=await assemble({dir,root:'allprobe.asm',out:'BAD.COM'});assert.notEqual(invalid.code,0);assert.match(invalid.console,/orig\.asm/i);rows.push({case:'native assembler rejects larger source slots that would overlap hints/insert buffer',code:invalid.code,diagnostic:invalid.console.slice(-1000)});
}finally{rmSync(dir,{recursive:true,force:true});}
for(const[f,h]of Object.entries(sourceHashes))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);
assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/layout.json'));mkdirSync(dirname(out),{recursive:true});
writeFileSync(out,JSON.stringify({scope:'Declared-range/link/negative-assembly checks plus native external-hint initialization, bounded address/backup access, integrated RAM window/spill/fixed-size Save and cold verification. Not a complete editor, UI or production ownership/hardware acceptance.',node:process.version,externalHintBytes:2048,externalCrcTableBytes:1024,binaries:Object.fromEntries(Object.entries(bins).map(([n,b])=>[n,{bytes:b.bytes.length,sha256:sha(b.bytes)}])),sources:sourceHashes,runnerSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');
console.log(`Layout: ${rows.length} layout/integration checks passed; ${out}`);
