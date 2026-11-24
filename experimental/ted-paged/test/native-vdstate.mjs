// Public changed-range window state, capacity, failures and mode switching.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve,join,dirname} from 'node:path';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig} from './vdfixture.mjs';
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const data=(n,seed=0)=>Buffer.from(Array.from({length:n},(_,i)=>{const x=(i*73+(i>>>8)*19+seed)&255;return x===26?27:x;}));
const call=(r,name)=>{const q=r.call(name);return {...q,error:r.m.read(s.WERR)};};
function make(mode=1,text=data(4096),options={}){const diskText=text.includes(26)?text:Buffer.concat([text,Buffer.from([26])]),r=rig({text:diskText,...options});r.m.write(s.VDMODE,mode);r.m.write(s.VQMODE,1);r.m.write(s.VQSIZE,32);r.m.write(s.VEMODE,1);r.m.write(s.VTMODE,3);assert.equal(call(r,'VDOPEN').error,0);return r;}
const move=(r,p)=>{put(r.m,s.WREQ,p);return call(r,'VDMOVE');};
const ins=(r,b)=>{r.m.write(s.WCHAR,b);return call(r,'VDINS');};
function read(r,p,n=128){put(r.m,s.WDPOS,p);setword(r.m,s.WREADLEN,n);const q=call(r,'VDREAD'),count=word(r.m,s.WCOUNT);return {...q,count,bytes:Buffer.from(Array.from({length:count},(_,i)=>r.m.read(s.WOUT+i)))};}
function full(r,expected){for(let at=0;at<expected.length;){const q=read(r,at);assert.equal(q.error,0);assert.ok(q.count>0);assert.deepEqual(q.bytes,expected.subarray(at,at+q.count));at+=q.count;}assert.equal(read(r,expected.length).count,0);}
function snap(r){return {base:wide(r.m,s.WBASE),len:wide(r.m,s.WLEN),old:wide(r.m,s.WOLD),cursor:wide(r.m,s.WCPOS),off:word(r.m,s.WOFF),dirty:r.m.read(s.WDIRTY),unsaved:r.m.read(s.WUNSAVE),data:Buffer.from(Array.from({length:1024},(_,i)=>r.m.read(s.WBUF+i))),baseline:Buffer.from(Array.from({length:1024},(_,i)=>r.m.read(s.VDBUF+i))),root:word(r.m,s.VROOT),doc:wide(r.m,s.VDOC)};}
for(const mode of [0,1])for(const size of [0,1,127,128,511,512,513,4096]){
 const original=data(size),r=make(mode,original.length?original:Buffer.from([26]));let expected=Buffer.from(original),seed=size+113;const rand=n=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed%n;};
 for(let i=0;i<48;i++){const pos=rand(expected.length+1);assert.equal(move(r,pos).error,0);if(i%4===0&&pos<expected.length){assert.equal(call(r,'VDDEL').error,0);expected=Buffer.concat([expected.subarray(0,pos),expected.subarray(pos+1)]);}else if(i%4===1&&pos>0){assert.equal(call(r,'VDBACK').error,0);expected=Buffer.concat([expected.subarray(0,pos-1),expected.subarray(pos)]);}else{assert.equal(ins(r,65+i%26).error,0);expected=Buffer.concat([expected.subarray(0,pos),Buffer.from([65+i%26]),expected.subarray(pos)]);}if(i%8===7){full(r,expected);assert.equal(call(r,'VDSPILL').error,0);full(r,expected);}}
 full(r,expected);rows.push({case:'48 mixed public cursor edits and repeated certified spills match flat bytes',mode,size,finalBytes:expected.length});console.log('Changed-range state passed',mode,size);
}
for(const mode of [0,1]){
 const r=make(mode,data(65536));let expected=data(65536);assert.equal(move(r,65536).error,0);for(let i=0;i<1025;i++)assert.equal(ins(r,90).error,0);expected=Buffer.concat([expected,Buffer.alloc(1025,90)]);full(r,expected);assert.equal(call(r,'VDSPILL').error,0);full(r,expected);assert.equal(move(r,65535).error,0);assert.equal(call(r,'VDBACK').error,0);expected=Buffer.concat([expected.subarray(0,65534),expected.subarray(65535)]);full(r,expected);rows.push({case:'capacity reload and backward edit across 64-KiB cursor, baseline refresh after automatic spill',mode});
}
// Equal prefix/suffix cannot overlap; repeated bytes may choose an equivalent interval.
for(const mode of [0,1]){
 const r=make(mode,Buffer.alloc(4096,65));assert.equal(move(r,127).error,0);for(let i=0;i<100;i++)assert.equal(call(r,'VDDEL').error,0);full(r,Buffer.alloc(3996,65));assert.equal(call(r,'VDSPILL').error,0);full(r,Buffer.alloc(3996,65));rows.push({case:'repeated-byte prefix/suffix handles logical deletion without overlap',mode});
}
// Policy switching while dirty is safe because both profiles capture the baseline.
{
 const r=make(0),original=data(4096);assert.equal(move(r,127).error,0);assert.equal(ins(r,90).error,0);r.m.write(s.VDMODE,1);assert.equal(call(r,'VDSPILL').error,0);let expected=Buffer.concat([original.subarray(0,127),Buffer.from([90]),original.subarray(127)]);full(r,expected);assert.equal(ins(r,89).error,0);r.m.write(s.VDMODE,0);assert.equal(call(r,'VDSPILL').error,0);expected=Buffer.concat([expected.subarray(0,128),Buffer.from([89]),expected.subarray(128)]);full(r,expected);rows.push({case:'dirty policy changes preserve common baseline and complete virtual stream'});
}
for(const[fn,target,n,timing]of[[15,'VAFCB',1,'after'],[34,'VAFCB',1,'before'],[34,'VAFCB',1,'after'],[16,'VAFCB',1,'after'],[48,null,1,'after'],[33,'VAFCB',1,'damage'],[16,'VAFCB',2,'after'],[34,'VWFCB',1,'after']]){
 const original=data(4096),r=make();assert.equal(move(r,127).error,0);assert.equal(ins(r,90).error,0);const expected=Buffer.concat([original.subarray(0,127),Buffer.from([90]),original.subarray(127)]),before=snap(r),done=r.fault(fn,n,{...(target?{target}:{}),mode:timing}),q=call(r,'VDSPILL');done();assert.equal(q.error,2);assert.deepEqual(snap(r),before);assert.equal(r.m.read(s.VDOWN),0);full(r,expected);assert.equal(call(r,'VDSPILL').error,7);rows.push({case:'failed shortened spill retains RAM/baseline/cursor/map and preserves freeze semantics',fn,target,n,timing});
}
// A known read-only preflight failure can retry with the same byte baseline.
{
 const r=make(),original=data(4096);assert.equal(ins(r,90).error,0);const before=snap(r),done=r.fault(33,1,{target:'VFCB',mode:'before'});assert.equal(call(r,'VDSPILL').error,2);done();assert.deepEqual(snap(r),before);assert.equal(call(r,'VDSPILL').error,0);full(r,Buffer.concat([Buffer.from([90]),original]));rows.push({case:'pre-append read failure retains exact baseline and retries'});
}
// Valid no-op cleans restored RAM without claiming that a frozen backend healed.
{
 const r=make(),original=data(4096);assert.equal(ins(r,90).error,0);const done=r.fault(34,1,{target:'VAFCB',mode:'after'});assert.equal(call(r,'VDSPILL').error,2);done();assert.equal(call(r,'VDBACK').error,0);const at=r.trace.length;assert.equal(call(r,'VDSPILL').error,0);assert.equal(r.trace.length,at);assert.equal(r.m.read(s.VAREADY),2);assert.equal(r.m.read(s.WDIRTY),0);full(r,original);rows.push({case:'restored RAM no-op does not perform I/O or heal frozen private backend'});
}
{
 const r=make();assert.equal(ins(r,90).error,0);const before=snap(r);r.m.write(s.VDMODE,2);const at=r.trace.length;assert.equal(call(r,'VDSPILL').error,1);assert.equal(r.trace.length,at);assert.deepEqual(snap(r),before);r.m.write(s.VDMODE,1);r.m.write(s.VDOWN,1);for(const name of ['VDINS','VDDEL','VDBACK','VDMOVE','VDSPILL','VDREAD','VDCLOSE'])assert.equal(call(r,name).error,4);r.m.write(s.VDOWN,0);assert.equal(call(r,'VDSPILL').error,0);rows.push({case:'invalid policy and busy public calls refuse without data/ownership loss'});
}
for(const field of ['VDBROOT','VDBLEN','VDBPOS','VDBDOC']){const r=make();assert.equal(ins(r,90).error,0);const old=r.m.read(s[field]);r.m.write(s[field],old^1);const before=snap(r),at=r.trace.length;assert.equal(call(r,'VDSPILL').error,3);assert.equal(r.trace.length,at);assert.deepEqual(snap(r),before);assert.equal(r.m.read(s.VDOWN),0);r.m.write(s[field],old);assert.equal(call(r,'VDSPILL').error,0);rows.push({case:'stale baseline identity refuses before backing I/O (deliberate metadata perturbation)',field});}
for(const[f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vdfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vdstate.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Public changed-range window state: both modes, explicit-SUB small/empty/record boundaries, 64-KiB capacity/cursor, repeated bytes, policy switches, selected failures/freeze/preflight retry, restored-RAM no-op and deliberate stale-baseline metadata checks. Independent flat byte oracle. Not arbitrary RAM corruption, external source/media changes, general retry/lifecycle, Save/UI/hardware or promotion qualification.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,externalTextBuffersBytes:256,externalAppendInputBytes:1024,externalAppendRecordBytes:128,externalWindowBytes:1024,externalWindowStageBytes:512,externalWindowOutputBytes:128,externalReadAccumulationBytes:128,externalWindowBaselineBytes:1024,stackBytes:512,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');console.log(`Changed-range state: ${rows.length} native cases passed; ${out}`);
