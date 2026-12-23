// Native descriptor-count edits; no byte backing, split or parent removal.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig,decode,treeView,check,sample,pathNodes} from './vfixture.mjs';
const {volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const span=i=>({kind:i%2,offset:100000+i*1000,length:100+i%30}),at=(a,i)=>a.slice(0,i).reduce((n,x)=>n+x.length,0);
const view=(r,id=word(r.m,s.VROOT))=>id?treeView(decode(r).nodes,id).spans:[];
function accept(r,model,kind,index,value){
 const old=word(r.m,s.VROOT),prior=view(r),prev=old?decode(r).bytes:Buffer.alloc(0),pos=at(prior,index),path=old?pathNodes(decode(r).nodes,old,Math.min(pos,at(prior,prior.length)-1)):1;
 r.watch(m=>{if(m.read(s.VBPHASE))assert.equal(word(m,s.VROOT),old);});
 const x=kind==='insert'?r.insert(pos,value):r.remove(pos);r.watch(null);
 assert.equal(x.error,0,JSON.stringify({kind,index,...x}));assert.deepEqual(view(r),model);
 if(prior.length===1&&kind==='delete'){assert.equal(x.nodeWrites,0);assert.equal(x.flushes,0);assert.equal(x.result,0);}else{assert.equal(x.nodeWrites,path);assert.equal(x.flushes,r.m.read(s.VBMODE)?1:path);}
 if(old){assert.deepEqual(decode(r).bytes.subarray(0,prev.length),prev);assert.deepEqual(view(r,old),prior);}
 check(r,model);return x;
}
for(const batch of [0,1]){
 const r=rig();r.m.write(s.VBMODE,batch);let model=[];
 let x=accept(r,[span(0)],'insert',0,span(0));model=[span(0)];rows.push({case:'empty root insertion with verified publication',batch,...x});
 let seed=0xcafebabe;
 for(let i=0;i<120;i++){
  seed^=seed<<13;seed^=seed>>>17;seed^=seed<<5;const insert=model.length===0||(model.length<12&&(seed>>>0)%3!==0),index=(seed>>>4)%(model.length+(insert?1:0)),next=model.map(x=>({...x})),v=span(i+1);
  if(insert)next.splice(index,0,v);else next.splice(index,1);
  x=accept(r,next,insert?'insert':'delete',index,v);model=next;
  rows.push({case:'seeded independent model, every span/EOF and immutable prior root/prefix',batch,operation:insert?'insert':'delete',index,...x});
 }
 while(model.length){const next=model.slice(1);accept(r,next,'delete',0);model=next;}
 assert.equal(wide(r.m,s.VDOC),0);assert.equal(r.remove(0).error,1);rows.push({case:'delete final root to empty, reject empty deletion and reinsert after retained history',batch,...accept(r,[span(130)],'insert',0,span(130))});
}
for(const legacy of [false,true])for(const end of [false,true]){
 const r=rig(),first={kind:0,offset:65536,length:65537},second={kind:1,offset:400000,length:131073};r.m.write(s.VBMODE,1);r.select(legacy?r.leaf(first):r.packed([first]));
 rows.push({case:'single/packed canonicalization at start and inclusive 64 KiB EOF',legacy,end,...accept(r,end?[first,second]:[second,first],'insert',end?1:0,second)});
}
for(let slot=0;slot<12;slot++){
 const r=rig(),model=Array.from({length:12},(_,i)=>span(i));r.m.write(s.VBMODE,1);r.select(r.packed(model));const expected=model.filter((_,i)=>i!==slot);
 rows.push({case:'delete each of twelve slots including zero-byte shift on final slot',slot,...accept(r,expected,'delete',slot)});
 const next=expected.slice();next.splice(slot,0,span(40));rows.push({case:'insert each of twelve slots including full-leaf result',slot,...accept(r,next,'insert',slot,span(40))});
}
const mixed=rig();mixed.m.write(s.VBMODE,1);let left=[span(0),span(1)],right=[span(2)],model=[...left,...right];mixed.select(mixed.branch(mixed.packed(left),mixed.leaf(right[0])));
let next=[...model.slice(0,2),span(4),model[2]];rows.push({case:'boundary selects right legacy child, clones ancestors and adjusts left length only for left edit',...accept(mixed,next,'insert',2,span(4))});model=next;
next=[span(5),...model];rows.push({case:'left leaf count growth updates ancestor routing',...accept(mixed,next,'insert',0,span(5))});model=next;
next=model.slice(1);rows.push({case:'left leaf count reduction updates ancestor routing',...accept(mixed,next,'delete',0)});
// Fail unsupported edits before any allocation or accepted-state change.
function refuse(r,operation,position,value,error=1){const old=word(r.m,s.VROOT),n=word(r.m,s.VNEXT),doc=wide(r.m,s.VDOC),before=old?decode(r).bytes:null,prior=view(r);const x=operation==='insert'?r.insert(position,value):r.remove(position);assert.equal(x.error,error,JSON.stringify(x));assert.equal(x.root,old);assert.equal(x.next,n);assert.equal(x.nodeWrites,0);assert.equal(x.flushes,0);assert.equal(wide(r.m,s.VDOC),doc);if(before)assert.deepEqual(decode(r).bytes,before);check(r,prior);return x;}
const bounded=rig(),list=Array.from({length:12},(_,i)=>span(i));bounded.select(bounded.packed(list));
for(const [op,pos]of [['insert',0],['insert',at(list,12)],['insert',at(list,12)+1],['insert',1],['delete',1],['delete',at(list,12)]])rows.push({case:'full/interior/out-of-range operation rejects before allocation',operation:op,position:pos,...refuse(bounded,op,pos,span(20))});
for(const bad of [{kind:2,length:1},{length:0},{offset:0xffffff,length:1},{length:0x1000000}]){const r=rig();rows.push({case:'invalid insertion spec on empty root',bad,...refuse(r,'insert',0,bad)});}
const only=rig();only.select(only.branch(only.leaf(span(1)),only.leaf(span(2))));for(const pos of [0,span(1).length])rows.push({case:'nonroot leaf underflow refuses pending parent removal/rebalance',...refuse(only,'delete',pos)});
const limit=rig();limit.select(limit.leaf({kind:0,offset:0,length:0xfffffe}));rows.push({case:'u32 document domain overflow refuses before writes',...refuse(limit,'insert',0,{kind:1,offset:0,length:2})});
const quota=rig();quota.select(quota.packed([span(1),span(2)]));setword(quota.m,s.VNEXT,65535);for(const op of ['insert','delete'])rows.push({case:'entire new path ID budget refuses before writes',operation:op,...refuse(quota,op,0,span(3))});
const empty=rig();rows.push({case:'nonzero insertion position on empty root refuses',...refuse(empty,'insert',1,span(0))});
for(const op of ['insert','delete'])for(const batch of [0,1])for(const type of ['write','close','flush','readback','damaged','unexpected']){
 const r=rig(),beforeModel=[span(0),span(1),span(2),span(3)];r.m.write(s.VBMODE,batch);r.select(r.branch(r.packed(beforeModel.slice(0,2)),r.packed(beforeModel.slice(2))));const old=word(r.m,s.VROOT),before=decode(r).bytes;
 const fn={write:34,close:16,flush:48,readback:33,damaged:33,unexpected:33}[type],target=type==='flush'?undefined:batch&&['write','close'].includes(type)?'VWFCB':'VFCB',phase=batch?['readback','damaged','unexpected'].includes(type)?2:1:0;
 // Per-node VGET first reads selected leaf's path before mutation.
 const nth=!batch&&['readback','damaged','unexpected'].includes(type)?3:!batch&&type==='close'?3:1;
 const stop=r.fault(fn,nth,{target,phase,mode:type==='damaged'?'damage':type==='unexpected'?'valid':'after'});
 r.watch(m=>{if(m.read(s.VBPHASE))assert.equal(word(m,s.VROOT),old);});const x=op==='insert'?r.insert(0,span(5)):r.remove(0);r.watch(null);stop();
 assert.notEqual(x.error,0,JSON.stringify({op,batch,type,...x}));assert.equal(x.root,old);assert.equal(x.ready,2);assert.deepEqual(Buffer.from(volume(r.image,'B').read('VINDEX.VXP')).subarray(0,before.length),before);sample(r,beforeModel);assert.equal(r.insert(0,span(6)).error,7);assert.equal(r.remove(0).error,7);
 rows.push({case:'selected mutation uncertainty retains root and freezes both operations',operation:op,batch,type,...x});
}
for(const batch of [0,1]){const r=rig({full:true});r.m.write(s.VBMODE,batch);assert.equal(volume(r.image,'B').freeBytes(),0);const x=r.insert(0,span(1));assert.notEqual(x.error,0);assert.equal(x.root,0);assert.equal(x.ready,2);check(r,[]);rows.push({case:'actual preboot-full card refuses first insertion allocation and preserves empty root',batch,...x});}
for(const [f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vsplice.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Isolated native descriptor-count insertion/deletion within a leaf at boundaries, empty-root handling and same-topology ancestor publication. Ordinary source sentinel checked every call. No byte backing, full leaf split, parent removal/rebalance, full recovery or hardware/review qualification.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,stackBytes:512,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');console.log(`Descriptor splice: ${rows.length} candidate checks passed; ${out}`);
