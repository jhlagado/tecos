// Equal-binary/RAM read strategies over real backing and independent flat bytes.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve,join,dirname} from 'node:path';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig,decode} from './vtfixture.mjs';
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const data=n=>Buffer.from(Array.from({length:n},(_,i)=>{const x=(i*73+(i>>>8)*19)%256;return x===26?27:x;}));
function open(text=data(4096),insertBytes=data(8192)){const r=rig({text,insertBytes});assert.equal(r.call('VTOPEN').error,0);if(text.length)r.select(r.leaf({kind:0,offset:0,length:text.length}));r.m.write(s.VQMODE,1);r.m.write(s.VQSIZE,32);r.m.write(s.VEMODE,1);return r;}
function read(r,pos,n=128){put(r.m,s.VPOS,pos);setword(r.m,s.VTREQ,n);const at=r.trace.length,q=r.call('VTREAD'),t=r.trace.slice(at),count=r.m.read(s.VTN);assert.equal(wide(r.m,s.VPOS),pos);return {...q,count,bytes:Buffer.from(Array.from({length:count},(_,i)=>r.m.read(s.VTOUT+i))),indexReads:t.filter(x=>x.fn===33&&x.de===s.VFCB).length,backingReads:t.filter(x=>x.fn===33&&(x.de===s.VTFCA||x.de===s.VTFCB)).length,opens:t.filter(x=>x.fn===15).length,closes:t.filter(x=>x.fn===16).length};}
function check(r,pos,expected,n=128){const q=read(r,pos,n);assert.equal(q.error,0,JSON.stringify(q));assert.ok(q.count>0||pos===expected.length);assert.deepEqual(q.bytes,expected.subarray(pos,pos+q.count));return q;}
function edit(r,pos,cut,span){put(r.m,s.VPOS,pos);put(r.m,s.VECUT,cut);r.m.write(s.VEHAS,span?1:0);if(span)r.spec(span);return r.call('VTEDIT');}
function full(r,expected){const totals={bytes:0,cycles:0,indexReads:0,backingReads:0,opens:0,closes:0};while(totals.bytes<expected.length){const q=check(r,totals.bytes,expected);assert.ok(q.count>0);totals.bytes+=q.count;for(const k of ['cycles','indexReads','backingReads','opens','closes'])totals[k]+=q[k];assert.equal(q.nodeWrites,0);}const eof=read(r,expected.length);assert.equal(eof.error,0);assert.equal(eof.count,0);assert.equal(eof.nodeReads,0);return {...totals,secondsAt4MHz:totals.cycles/4e6};}
// Same accepted root, binary, RAM and bytes, caches explicitly dropped before each profile.
for(const size of [65536,131072,262144]){
 const original=data(size),inserted=data(8192),r=open(original,inserted);let expected=Buffer.from(original),seed=size+17;const ops=[],profiles=[];const rand=n=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed%n;};
 for(let i=0;i<32;i++){const pos=i===0?127:i===1?65530:rand(expected.length+1),cut=Math.min(i%3===0?0:rand(260),expected.length-pos),n=i%5===4?0:1+rand(200),off=rand(inserted.length-Math.max(n,1));const q=edit(r,pos,cut,n?{kind:1,offset:off,length:n}:null);assert.equal(q.error,0);expected=Buffer.concat([expected.subarray(0,pos),inserted.subarray(off,off+n),expected.subarray(pos+cut)]);ops.push({pos,cut,n,off});}
 const prefix=decode(r).bytes,rootId=word(r.m,s.VROOT);for(const mode of [0,1,2,3]){r.m.write(s.VTMODE,mode);r.call('VTDROP');const q=full(r,expected);assert.equal(word(r.m,s.VROOT),rootId);assert.equal(wide(r.m,s.VDOC),expected.length);assert.deepEqual(decode(r).bytes,prefix);profiles.push({mode,...q});console.log(`Native byte reader ${size}, mode ${mode}: ${q.secondsAt4MHz.toFixed(6)} seconds`);}
 rows.push({case:'same-root full native bytes at equal binary/RAM after 32 mixed edits',originalBytes:size,finalBytes:expected.length,ops,profiles});
}
// Cache hits may skip I/O, never context guards; modes may change without stale bytes.
for(const mode of [1,2,3]){
 const original=data(4096),inserted=data(8192),r=open(original,inserted);r.m.write(s.VTMODE,mode);check(r,128,original,1);const q=check(r,129,original,1);if(mode&1)assert.equal(q.indexReads,0);if(mode&2)assert.equal(q.backingReads,0);
 for(const p of [255,0,4095,127,256,128,655%4096])check(r,p,original,1);
 r.m.write(s.VDISK,3);const bad=read(r,128,1);assert.equal(bad.error,6);assert.equal(bad.count,0);assert.equal(bad.nodeReads,0);r.m.write(s.VDISK,2);
 r.m.write(s.FN,32);setword(r.m,s.PARAM,7);r.call('INVOKE');const foreign=read(r,128,1);assert.equal(foreign.error,6);assert.equal(foreign.count,0);assert.equal(foreign.nodeReads,0);setword(r.m,s.PARAM,0);r.call('INVOKE');
 r.m.write(s.VQOWNER,1);const busy=read(r,128,1);assert.equal(busy.error,4);assert.equal(busy.count,0);assert.equal(busy.nodeReads,0);r.m.write(s.VQOWNER,0);
 for(const m of [0,3,2,1,0,3]){r.m.write(s.VTMODE,m);check(r,384+m,original,1);}r.call('VTDROP');assert.equal(r.m.read(s.VFHAVE),0);assert.equal(r.m.read(s.VCHAVE),0);rows.push({case:'forward/backward record and mode changes, guards before cache hits',mode});
}
// Immutable root ID keys the span finger; selection and accepted/failed edits remain correct.
for(const mode of [1,2,3]){
 const original=data(4096),inserted=data(8192),r=open(original,inserted);r.m.write(s.VTMODE,mode);const old=word(r.m,s.VROOT);check(r,0,original);assert.equal(edit(r,0,100,{kind:1,offset:4096,length:100}).error,0);const expected=Buffer.concat([inserted.subarray(4096,4196),original.subarray(100)]);full(r,expected);const newer=word(r.m,s.VROOT);r.select(old);full(r,original);r.select(newer);check(r,0,expected);assert.equal(edit(r,0,1,{kind:1,offset:8192,length:1}).error,1);assert.equal(word(r.m,s.VROOT),newer);full(r,expected);rows.push({case:'root selection, same-length edit and failed edit cannot reuse wrong span/file',mode});
}
// Different FCBs at the same record number must never alias the one-record cache.
{
 const original=Buffer.alloc(128,65),inserted=Buffer.alloc(128,66),r=open(original,inserted);assert.equal(edit(r,64,0,{kind:1,offset:0,length:64}).error,0);const expected=Buffer.concat([original.subarray(0,64),inserted.subarray(0,64),original.subarray(64)]);r.m.write(s.VTMODE,3);for(const p of [0,64,128,65,1,129])check(r,p,expected,1);rows.push({case:'same offset in different backing files has distinct cache identity'});
}
// Failed miss cannot certify cache bytes; retries must do real I/O and preserve output/root.
for(const mode of [1,2,3])for(const[fn,target]of[[15,'VTFCA'],[33,'VTFCA'],[16,'VTFCA']])for(const timing of ['before','after']){
 const r=open();r.m.write(s.VTMODE,mode);check(r,0,data(4096),1);const rootId=word(r.m,s.VROOT);for(let i=0;i<128;i++)r.m.write(s.VTOUT+i,0xa5);const done=r.fault(fn,1,{target,mode:timing}),q=read(r,256,1);done();assert.equal(q.error,2);assert.equal(q.count,0);assert.equal(r.m.read(s.VCHAVE),0);for(let i=0;i<128;i++)assert.equal(r.m.read(s.VTOUT+i),0xa5);const retry=check(r,256,data(4096),1);assert.equal(retry.backingReads,1);assert.equal(word(r.m,s.VROOT),rootId);rows.push({case:'failed cache miss is never published and retry reads backing',mode,fn,timing});
}
for(const mode of [4,255]){const r=open();r.m.write(s.VTMODE,mode);const q=read(r,0);assert.equal(q.error,1);assert.equal(q.count,0);assert.equal(q.nodeReads,0);rows.push({case:'invalid mode rejected before random I/O',mode});}
for(const[f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vtfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vtcache.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Optional immutable-root span finger and one-record backing cache over fixed read-only ordinary-text backings. Equal binary/RAM same-root mode 0/1/2/3 complete byte reads after 32 mixed edits each at 64/128/256 KiB. Guard, selected returned miss failure/retry, root and mode switches only. Backings/session exclude external changes. No retained FCBs, append, Save, source-change authentication, full editor, hardware, independent review or adoption acceptance.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,externalTextBuffersBytes:256,stackBytes:512,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');console.log(`Byte reader caches: ${rows.length} native cases passed; ${out}`);
