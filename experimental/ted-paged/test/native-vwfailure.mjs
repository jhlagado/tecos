// Frozen W03 window over owned native appends: accepted virtual bytes and spills.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve,join,dirname} from 'node:path';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig} from './vwfixture.mjs';
const {volume}=await import(new URL('file://'+join(tecos,'test/lib/fixtures.mjs'))),runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const data=(n,seed=0)=>Buffer.from(Array.from({length:n},(_,i)=>{const x=(i*73+(i>>>8)*19+seed)&255;return x===26?27:x;}));
function call(r,name){const q=r.call(name);return {...q,backendError:q.error,error:r.m.read(s.WERR)};}
function open(text=data(65536),options={}){const r=rig({text,...options});r.m.write(s.VQMODE,1);r.m.write(s.VQSIZE,32);r.m.write(s.VEMODE,1);r.m.write(s.VTMODE,3);assert.equal(call(r,'WOPEN').error,0);return r;}
function move(r,pos){put(r.m,s.WREQ,pos);return call(r,'WMOVE');}
function insert(r,byte){r.m.write(s.WCHAR,byte);return call(r,'VWINS');}
function read(r,pos,n=128){put(r.m,s.WDPOS,pos);setword(r.m,s.WREADLEN,n);const q=call(r,'WREAD'),count=word(r.m,s.WCOUNT);return {...q,count,bytes:Buffer.from(Array.from({length:count},(_,i)=>r.m.read(s.WOUT+i)))};}
function full(r,expected){call(r,'WGETLEN');assert.equal(wide(r.m,s.WDOC),expected.length);for(let at=0;at<expected.length;){const q=read(r,at);assert.equal(q.error,0);assert.ok(q.count>0);assert.deepEqual(q.bytes,expected.subarray(at,at+q.count));at+=q.count;}const eof=read(r,expected.length);assert.equal(eof.error,0);assert.equal(eof.count,0);}
function snapshot(r){return {base:wide(r.m,s.WBASE),len:wide(r.m,s.WLEN),old:wide(r.m,s.WOLD),cursor:wide(r.m,s.WCPOS),off:word(r.m,s.WOFF),dirty:r.m.read(s.WDIRTY),unsaved:r.m.read(s.WUNSAVE),valid:r.m.read(s.WVALID),data:Buffer.from(Array.from({length:1024},(_,i)=>r.m.read(s.WBUF+i))),root:word(r.m,s.VROOT),backingLength:wide(r.m,s.VDOC)};}
// Capacity rollover, edge deletion/backspace and empty-file byte preservation.
{
 const r=open(data(4096));let expected=data(4096);assert.equal(move(r,512).error,0);for(let i=0;i<513;i++)assert.equal(insert(r,90).error,0);expected=Buffer.concat([expected.subarray(0,512),Buffer.alloc(513,90),expected.subarray(512)]);full(r,expected);assert.equal(move(r,1024).error,0);assert.equal(call(r,'WBACK').error,0);expected=Buffer.concat([expected.subarray(0,1023),expected.subarray(1024)]);full(r,expected);assert.equal(move(r,expected.length).error,0);assert.equal(call(r,'WDEL').error,0);full(r,expected);rows.push({case:'1024-byte capacity rollover, boundary backspace and EOF deletion'});
}
{
 const r=open(Buffer.from([26]));let expected=Buffer.alloc(0);full(r,expected);for(const byte of [0,128,255,13,10,10,13]){assert.equal(insert(r,byte).error,0);expected=Buffer.concat([expected,Buffer.from([byte])]);}full(r,expected);const before=snapshot(r),at=r.trace.length;assert.equal(insert(r,26).error,6);assert.deepEqual(snapshot(r),before);assert.equal(r.trace.length,at);assert.equal(call(r,'WSPILL').error,0);full(r,expected);rows.push({case:'empty logical source, NUL/high bytes/newlines preserved, SUB refuses without I/O'});
}
// Clean load failure retains cursor/window and retries; no source publication.
for(const fn of [15,33])for(const mode of ['before','after']){
 const r=open(data(4096)),before=snapshot(r);r.call('VTDROP');const done=r.fault(fn,1,{target:'VTFCA',mode}),q=move(r,2048);done();assert.equal(q.error,2);assert.deepEqual(snapshot(r),before);assert.equal(move(r,2048).error,0);full(r,data(4096));rows.push({case:'clean source-load failure keeps accepted window/cursor and retries',fn,mode});
}
// Private uncertainty preserves accepted RAM overlay but intentionally freezes spilling.
for(const [fn,n,mode]of [[15,1,'after'],[34,1,'before'],[34,1,'after'],[16,1,'after'],[48,1,'after'],[33,1,'damage'],[16,2,'after']]){
 const original=data(4096),r=open(original);assert.equal(move(r,127).error,0);assert.equal(insert(r,90).error,0);const expected=Buffer.concat([original.subarray(0,127),Buffer.from([90]),original.subarray(127)]),before=snapshot(r),done=r.fault(fn,n,{...(fn===48?{}:{target:'VAFCB'}),mode}),q=move(r,2048);done();assert.equal(q.error,2);assert.deepEqual(snapshot(r),before);assert.equal(r.m.read(s.VAREADY),2);full(r,expected);assert.equal(call(r,'WSPILL').error,7);assert.equal(r.m.read(s.WDIRTY),1);assert.equal(r.m.read(s.WOPENED),1);rows.push({case:'uncertain spill retains every accepted RAM byte/cursor, overlay remains readable, retry freezes',fn,n,mode});
}
// Failure before append writes can retry without discarding the dirty overlay.
{
 const r=open(data(4096));assert.equal(insert(r,90).error,0);const expected=Buffer.concat([Buffer.from([90]),data(4096)]),before=snapshot(r),done=r.fault(33,1,{target:'VFCB',mode:'before'});assert.equal(call(r,'WSPILL').error,2);done();assert.deepEqual(snapshot(r),before);assert.equal(r.m.read(s.VAREADY),1);assert.equal(call(r,'WSPILL').error,0);full(r,expected);rows.push({case:'pre-append metadata read failure keeps dirty window and retries successfully'});
}
// Actual full card: failed spill keeps the complete accepted virtual document.
{
 const original=data(4096),r=open(original,{reserveBytes:8192});let expected=Buffer.from(original);assert.equal(move(r,512).error,0);for(let i=0;i<512;i++)assert.equal(insert(r,90).error,0);expected=Buffer.concat([expected.subarray(0,512),Buffer.alloc(512,90),expected.subarray(512)]);let failed=false;
 for(let i=0;i<32;i++){const before=snapshot(r),q=call(r,'WSPILL');if(q.error){assert.equal(q.error,2);assert.deepEqual(snapshot(r),before);failed=true;break;}assert.equal(move(r,0).error,0);assert.equal(insert(r,89).error,0);expected=Buffer.concat([Buffer.from([89]),expected]);assert.equal(move(r,512).error,0);}
 assert.ok(failed);assert.equal(volume(r.image,'B').freeBytes(),0);assert.equal(r.m.read(s.WDIRTY),1);call(r,'WGETLEN');assert.equal(wide(r.m,s.WDOC),expected.length);full(r,expected);rows.push({case:'actual full-card spill failure preserves accepted RAM/cursor/map and full virtual bytes',freeBytes:0,acceptedBytes:expected.length,appendState:r.m.read(s.VAREADY),metadataState:r.m.read(s.VREADY)});
}

{
 const r=open(data(4096));const before=snapshot(r);assert.equal(move(r,4097).error,1);assert.deepEqual(snapshot(r),before);put(r.m,s.VDOC,0xffffff);const saved=snapshot(r),at=r.trace.length;assert.equal(insert(r,65).error,1);assert.deepEqual(snapshot(r),saved);assert.equal(r.trace.length,at);put(r.m,s.VDOC,4096);assert.equal(call(r,'WCLOSE').error,0);assert.equal(r.m.read(s.WOPENED),0);assert.equal(call(r,'WREAD').error,5);assert.equal(call(r,'WSPILL').error,5);rows.push({case:'position/known size limit admission and close rejection; private files retained'});
}
for(const[f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vwfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vwfailure.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Frozen W03 window over owned append/index: boundary/capacity/EOF, selected load/spill errors, actual full-card accepted RAM/map preservation and close/domain admission. No large-workload timing claim from this suite. Uncertain append freezes spills while accepted RAM remains readable; no general retry/lifecycle, Save, UI, equal-budget full-engine/hardware or adoption qualification.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),baselinePrefixBytes:9898,baselinePrefixSha256:sha(bin.bytes.subarray(0,9898)),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,externalTextBuffersBytes:256,externalAppendInputBytes:1024,externalAppendRecordBytes:128,externalWindowBytes:1024,externalWindowStageBytes:512,externalWindowOutputBytes:128,externalReadAccumulationBytes:128,stackBytes:512,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');console.log(`Owned-map window failures: ${rows.length} native cases passed; ${out}`);
