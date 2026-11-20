// Thousands of structured growth/removal edits; every new byte materialized natively.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve,join,dirname} from 'node:path';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig} from './vafixture.mjs';
const {volume}=await import(new URL('file://'+join(tecos,'test/lib/fixtures.mjs')));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const data=(n,seed=0)=>Buffer.from(Array.from({length:n},(_,i)=>{const x=(i*73+(i>>>8)*19+seed)&255;return x===26?27:x;}));
function edit(r,pos,cut,bytes){put(r.m,s.VPOS,pos);put(r.m,s.VECUT,cut);setword(r.m,s.VACOUNT,bytes.length);bytes.forEach((b,i)=>r.m.write(s.VAPUT+i,b));return r.call('VAEDIT');}
function range(r,pos,expected){let at=0;while(at<expected.length){put(r.m,s.VPOS,pos+at);setword(r.m,s.VTREQ,128);const q=r.call('VAREAD'),n=r.m.read(s.VTN);assert.equal(q.error,0);assert.ok(n>0);assert.deepEqual(Buffer.from(Array.from({length:n},(_,i)=>r.m.read(s.VTOUT+i))),expected.subarray(at,at+n));at+=n;}}
function whole(r,expected){r.m.write(s.VHPOL,1);assert.equal(r.call('VABEGIN').error,0);range(r,0,expected);assert.equal(r.call('VAEND').error,0);}
for(const size of [65536,131072,262144]){
 const original=data(size),r=rig({text:original});assert.equal(r.call('VAOPEN').error,0);r.select(r.leaf({kind:0,offset:0,length:size}));r.m.write(s.VQMODE,1);r.m.write(s.VQSIZE,32);r.m.write(s.VEMODE,1);r.m.write(s.VTMODE,3);const sourceRoot=word(r.m,s.VROOT),samples=[];let totalInserted=0,totalCycles=0,priorHandle=null;whole(r,original);
 for(let epoch=0;epoch<512;epoch++){
  const payload=data([1,127,128,129,1024][epoch%5],epoch),oldTail=wide(r.m,s.VATAIL),prefix=Buffer.from(volume(r.image,'B').read('VLOG.VXP')),append=edit(r,size,0,payload);assert.equal(append.error,0);totalCycles+=append.cycles;const handle=word(r.m,s.VROOT);assert.equal(wide(r.m,s.VDOC),size+payload.length);range(r,size,payload);assert.equal(wide(r.m,s.VATAIL),oldTail+Math.ceil(payload.length/128)*128);assert.deepEqual(Buffer.from(volume(r.image,'B').read('VLOG.VXP')).subarray(0,prefix.length),prefix);totalInserted+=payload.length;
  if(priorHandle&&epoch%32===0){r.select(priorHandle.id);range(r,size,priorHandle.payload);r.select(handle);range(r,size,payload);}priorHandle={id:handle,payload:Buffer.from(payload)};
  const remove=edit(r,size,payload.length,Buffer.alloc(0));assert.equal(remove.error,0);totalCycles+=remove.cycles;assert.equal(wide(r.m,s.VDOC),size);assert.deepEqual(r.seek(0).span,{kind:0,offset:0,length:size});assert.equal(r.m.read(s.VAACT),0);assert.equal(r.m.read(s.VAREADY),1);
  if(epoch%64===0||epoch===511)samples.push({epoch,newRoot:handle,tail:wide(r.m,s.VATAIL),nextNode:word(r.m,s.VNEXT),appendSecondsAt4MHz:append.secondsAt4MHz,deleteSecondsAt4MHz:remove.secondsAt4MHz});
 }
 whole(r,original);rows.push({case:'1024 structured end-growth/removal edits, all new bytes read through native index and retained payload roots',sourceBytes:size,edits:1024,insertedPayloadBytes:totalInserted,privatePhysicalBytes:volume(r.image,'B').read('VLOG.VXP').length,indexPhysicalBytes:volume(r.image,'B').read('VINDEX.VXP').length,cycles:totalCycles,secondsAt4MHz:totalCycles/4e6,samples});console.log('Append/delete epochs passed',size);
}
for(const[f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vafixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vaepochs.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'3072 structured native append/delete edits, 1024 each at 64/128/256 KiB. All new payload bytes materialized through native index; source fully read initially/finally, private old prefixes preserved and selected retained inserted roots reread. This structured end-edit history is not thousands of arbitrary interior edits, admission/reclamation, reset/Save, full-editor, hardware or adoption qualification.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,externalTextBuffersBytes:256,externalAppendInputBytes:1024,externalAppendRecordBytes:128,stackBytes:512,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');console.log(`Append epochs: ${rows.length} native workloads passed; ${out}`);
