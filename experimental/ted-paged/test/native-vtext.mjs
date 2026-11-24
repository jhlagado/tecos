// Native fixed-backing byte reader: ordinary text, no append or Save claim.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve,join,dirname} from 'node:path';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig} from './vtfixture.mjs';
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const physical=b=>{const r=Buffer.alloc(Math.ceil(b.length/128)*128,26);b.copy(r);return r;};
const data=n=>Buffer.from(Array.from({length:n},(_,i)=>{const x=(i*73+(i>>>8)*19)%256;return x===26?27:x;}));
function make(text,insertBytes=physical(Buffer.from('ab\r\nCD\nef\r\0\x80\xff'))){const r=rig({text,insertBytes});const q=r.call('VTOPEN');assert.equal(q.error,0,JSON.stringify(q));return r;}
function initial(r,n){if(n)r.select(r.leaf({kind:0,offset:0,length:n}));else r.select(0);}
function chunk(r,pos,n=128){put(r.m,s.VPOS,pos);setword(r.m,s.VTREQ,n);const q=r.call('VTREAD'),count=r.m.read(s.VTN);assert.equal(wide(r.m,s.VPOS),pos);return {...q,count,bytes:Buffer.from(Array.from({length:count},(_,i)=>r.m.read(s.VTOUT+i)))};}
function readAll(r,expected){const out=[];let at=0,cycles=0,reads=0;while(at<expected.length){const q=chunk(r,at);assert.equal(q.error,0,JSON.stringify(q));assert.ok(q.count>0);assert.deepEqual(q.bytes,expected.subarray(at,at+q.count));at+=q.count;cycles+=q.cycles;reads+=q.nodeReads;out.push(q.bytes);}assert.deepEqual(Buffer.concat(out),expected);assert.equal(chunk(r,at).count,0);return {bytes:at,cycles,secondsAt4MHz:cycles/4e6,allRandomReads:reads};}
function edit(r,pos,cut,span){put(r.m,s.VPOS,pos);put(r.m,s.VECUT,cut);r.m.write(s.VEHAS,span?1:0);if(span)r.spec(span);return r.call('VTEDIT');}
for(const text of [Buffer.alloc(0),Buffer.from([26,65,66]),Buffer.from('a\r\nb\nc\r\0\x80\xff\x1atail','latin1'),data(128),data(129),data(65536)]){
 const disk=physical(text),eof=disk.indexOf(26),expected=disk.subarray(0,eof<0?disk.length:eof),r=make(disk);assert.equal(wide(r.m,s.VTLENA),expected.length);initial(r,expected.length);const sample=readAll(r,expected);console.log(`EOF/preservation ${expected.length} bytes passed`);assert.equal(r.call('VTOPEN').error,4);rows.push({case:'first SUB or physical EOF, preserve all other bytes',logicalBytes:expected.length,...sample});
}
for(const size of [65536,131072,262144]){
 const original=data(size),inserted=data(8192),r=make(original,inserted);initial(r,size);r.m.write(s.VQMODE,1);r.m.write(s.VQSIZE,32);r.m.write(s.VEMODE,1);let expected=Buffer.from(original),seed=size+17;const snapshots=[readAll(r,expected)],ops=[];
 const rand=n=>{seed=(Math.imul(seed,1664525)+1013904223)>>>0;return seed%n;};
 for(let i=0;i<32;i++){
  const pos=i===0?127:i===1?65530:rand(expected.length+1),cut=Math.min(i%3===0?0:rand(260),expected.length-pos),n=i%5===4?0:1+rand(200),off=rand(inserted.length-Math.max(n,1)),span=n?{kind:1,offset:off,length:n}:null;
  const q=edit(r,pos,cut,span);assert.equal(q.error,0,JSON.stringify({size,i,...q}));expected=Buffer.concat([expected.subarray(0,pos),inserted.subarray(off,off+n),expected.subarray(pos+cut)]);assert.equal(wide(r.m,s.VDOC),expected.length);assert.equal(wide(r.m,s.VPOS),pos);
  for(const at of new Set([0,Math.max(0,pos-1),Math.min(pos,expected.length-1),expected.length-1])){const x=chunk(r,at,1);assert.equal(x.error,0);assert.deepEqual(x.bytes,expected.subarray(at,at+1));}
  if(i===15||i===31)snapshots.push(readAll(r,expected));ops.push({operation:i,position:pos,cut,inserted:n,cycles:q.cycles,secondsAt4MHz:q.secondsAt4MHz});
 }
 console.log(`Mixed byte-backed edits ${size} passed`);rows.push({case:'real 64/128/256 KiB backing, mixed range edits, sampled bytes each operation and full snapshots',size,operations:ops,snapshots,finalBytes:expected.length});
}
// Invalid backing ranges refuse before metadata writes; source stays read-only.
{
 const r=make(physical(Buffer.from('hello')),physical(Buffer.from('world')));initial(r,5);const old=word(r.m,s.VROOT),next=word(r.m,s.VNEXT);
 for(const span of [{kind:0,offset:4,length:2},{kind:1,offset:5,length:1},{kind:2,offset:0,length:1},{kind:1,offset:0xffffff,length:2}]){const q=edit(r,1,1,span);assert.equal(q.error,1);assert.equal(q.nodeWrites,0);assert.equal(word(r.m,s.VROOT),old);assert.equal(word(r.m,s.VNEXT),next);rows.push({case:'out-of-backing edit rejected before allocation',span});}
 for(const req of [0,129,256]){const x=chunk(r,0,req);assert.equal(x.error,1);assert.equal(x.count,0);rows.push({case:'invalid read size',req});}
 assert.equal(chunk(r,6).error,1);
 r.select(r.leaf({kind:1,offset:4,length:2}));const x=chunk(r,0);assert.equal(x.error,1);assert.equal(x.count,0);rows.push({case:'reader rejects unvalidated metadata beyond backing'});
}
// Selected open/read/close failures must not expose partial output or mutate root.
for(const [fn,target] of [[15,'VTFCA'],[33,'VTFCA'],[16,'VTFCA']])for(const mode of ['before','after']){
 const r=make(physical(Buffer.from('hello')));initial(r,5);const old=word(r.m,s.VROOT);for(let i=0;i<128;i++)r.m.write(s.VTOUT+i,0xa5);const done=r.fault(fn,1,{target,mode}),q=chunk(r,0);done();assert.equal(q.error,2);assert.equal(q.count,0);assert.equal(word(r.m,s.VROOT),old);for(let i=0;i<128;i++)assert.equal(r.m.read(s.VTOUT+i),0xa5);rows.push({case:'selected returned read-path failure with unpublished output',fn,mode});
}
for(const [f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vtfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vtext.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Read-only fixed ordinary-text backing adapter and validated metadata edit wrapper. First SUB/physical EOF, mixed terminators/NUL/high-bit preservation, materialized native bytes for 64/128/256 KiB and selected returned I/O failures. Fixed diagnostic names, caller excludes external changes. No insertion append, durable session identity, source-change verification, Save/recovery, integrated UI/RAM layout, hardware, independent review or adoption acceptance.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,externalTextBuffersBytes:256,stackBytes:512,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');console.log(`Text backing: ${rows.length} native cases passed; ${out}`);
