// Focused range-mode/staging cross-product and exact reference node histories.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath} from 'node:url';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,rig,decode,treeView,check} from './vfixture.mjs';
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const length=a=>a.reduce((n,x)=>n+x.length,0),view=r=>word(r.m,s.VROOT)?treeView(decode(r).nodes,word(r.m,s.VROOT)).spans:[];
function cut(a,n){const l=[],r=[];for(const x of a){if(n>=x.length){l.push({...x});n-=x.length;}else if(n){l.push({...x,length:n});r.push({...x,offset:x.offset+n,length:x.length-n});n=0;}else r.push({...x});}assert.equal(n,0);return[l,r];}
function norm(a){const r=[];for(const x of a){const p=r.at(-1);if(p&&p.kind===x.kind&&p.offset+p.length===x.offset)p.length+=x.length;else r.push({...x});}return r;}
for(const coalescing of [0,1])for(const size of [1,8,32]){
 const original=[{kind:0,offset:0,length:131073}],pair=[0,1].map(mode=>{const r=rig();r.m.write(s.VEMODE,coalescing);r.m.write(s.VQMODE,mode);r.m.write(s.VQSIZE,size);r.select(r.leaf(original[0]));return r;});let model=original;
 const operations=[[1,0,{kind:1,offset:1000000,length:129}],[65530,300,{kind:1,offset:2000000,length:513}],[127,66000,null]];
 for(let i=0;i<5;i++){
  const [pos,count,span]=i<3?operations[i]:i===3?[length(model),0,{kind:0,offset:0,length:1024}]:[0,length(model),null], [prefix,pending]=cut(model,pos),[,suffix]=cut(pending,count),raw=[...prefix,...(span?[span]:[]),...suffix],expected=coalescing?norm(raw):raw,samples=[];
  for(let p=0;p<2;p++){const r=pair[p],old=word(r.m,s.VROOT),before=decode(r).bytes;let publishing=false;r.watch(m=>{if(m.pc===s.VEPUB){assert.deepEqual(treeViewOrEmpty(r,word(m,s.VRESULT)),expected);publishing=true;}else if(!publishing&&m.read(s.VQOWNER))assert.equal(word(m,s.VROOT),old);});const x=r.edit(pos,count,span);r.watch(null);assert.equal(x.error,0,JSON.stringify({coalescing,size,i,...x}));assert.deepEqual(view(r),expected);assert.equal(wide(r.m,s.VDOC),length(expected));assert.equal(wide(r.m,s.VPOS),pos);assert.equal(x.flushes,p?Math.ceil(x.nodeWrites/size):x.nodeWrites);assert.deepEqual(decode(r).bytes.subarray(0,before.length),before);for(const k of ['VQOWNER','VQCOUNT','VBACT','VBPHASE'])assert.equal(r.m.read(s[k]),0);assert.equal(r.m.read(s.VQLO),0xa5);assert.equal(r.m.read(s.VQHI),0x5a);check(r,expected);samples.push({staged:p,...x});}
  assert.deepEqual(decode(pair[0]).bytes,decode(pair[1]).bytes);rows.push({case:'coalescing selector and staging size preserve independent interval model and exact reference bytes',coalescing,size,operation:i,samples});model=expected;
 }
}
function treeViewOrEmpty(r,id){return id?treeView(decode(r).nodes,id).spans:[];}
for(const[f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vqmode.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Focused coalescing-off/on and chunk-size 1/8/32 cross-product against per-node reference: variable range metadata edits, exact stored node bytes and independent interval models only. No real source-byte backing, complete editor/Save, hardware/reset/ownership or review acceptance.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,stackBytes:512,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');console.log(`Range/staging modes: ${rows.length} focused native checks passed; ${out}`);
