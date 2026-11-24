// Immutable AVL join, structural descriptor insertion/removal, no text backing.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig,decode,treeView,check,sample} from './vfixture.mjs';
const {volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const span=i=>({kind:i%2,offset:300000+i*137,length:200+i%47}),length=a=>a.reduce((n,x)=>n+x.length,0),at=(a,i)=>length(a.slice(0,i));
const view=(r,id=word(r.m,s.VROOT))=>id?treeView(decode(r).nodes,id).spans:[];
let minSp=s.STACK,maxJoinDepth=0;const visits={};
const symbols=Object.fromEntries(Object.entries(s).filter(([k])=>k.startsWith('VJBAL')||k==='VJDOUBLE'||k==='VJREC').map(([k,v])=>[v,k]));
function watch(r,old,expected){let published;
 r.watch(m=>{
  assert.equal(word(m,s.VROOT),published??old);
  assert.ok(r.cpu.sp>=s.STACK-512,`stack ${r.cpu.sp.toString(16)}`);minSp=Math.min(minSp,r.cpu.sp);maxJoinDepth=Math.max(maxJoinDepth,m.read(s.VJDEP));if(symbols[m.pc])visits[symbols[m.pc]]=(visits[symbols[m.pc]]??0)+1;
  // Observe the actual LD (VROOT),HL publication instruction, after checks.
  if(m.read(m.pc)===0x22&&word(m,m.pc+1)===s.VROOT){
   assert.ok(expected!==undefined,'constructor or failed operation must never publish');assert.equal(published,undefined,'single final publication');assert.equal(m.read(s.VERR),0);assert.equal(m.read(s.VREADY),1);assert.equal(m.read(s.VBPHASE),0);assert.equal(m.read(s.VBACT),0);const id=r.cpu.h*256+r.cpu.l;assert.deepEqual(view(r,id),expected);published=id;
  }
 });
}
// A small DAG of known AVL roots supplies tall, mirrored and perfect shapes.
const j=rig(),base=span(0),leaf=j.leaf(base),catalog=[{id:0,height:0,spans:[]},{id:leaf,height:1,spans:[base]}],perfect=[0,leaf],left=[0,leaf],right=[0,leaf];j.m.write(s.VBMODE,1);j.select(leaf);
for(let h=2;h<=7;h++){
 perfect[h]=j.branch(perfect[h-1],perfect[h-1]);left[h]=j.branch(left[h-1],left[h-2]||leaf);right[h]=j.branch(right[h-2]||leaf,right[h-1]);
 for(const id of new Set([perfect[h],left[h],right[h]])){const t=treeView(decode(j).nodes,id);assert.equal(t.height,h);catalog.push({id,height:h,spans:t.spans});}
}
for(const a of catalog)for(const b of catalog){
 const old=word(j.m,s.VROOT),before=decode(j).bytes;watch(j,old);const x=j.join(a.id,b.id);j.watch(null);assert.equal(x.error,0,JSON.stringify({a:a.height,b:b.height,...x}));assert.equal(x.root,old);assert.equal(x.flushes,x.nodeWrites);assert.deepEqual(decode(j).bytes.subarray(0,before.length),before);
 const expected=[...a.spans,...b.spans];assert.deepEqual(view(j,x.result),expected);j.select(x.result);if(expected.length)sample(j,expected);else check(j,[]);assert.equal(j.seek(length(expected)).error,1);j.select(old);rows.push({case:'AVL join ordered native roots, complete decoded oracle and native samples',leftHeight:a.height,rightHeight:b.height,left:a.id,right:b.id,...x});
}
assert.ok(visits.VJDOUBLE>0,'double rotations must execute');assert.ok(maxJoinDepth>=4,'tall-spine recursion must execute');
console.log(`Join shape matrix passed: ${catalog.length**2} pairs, depth ${maxJoinDepth}, stack ${s.STACK-minSp}`);
// Repeat a representative tall join with VBMODE=0; joins always use per-node barriers.
j.m.write(s.VBMODE,0);{const a=catalog.at(-1),before=word(j.m,s.VROOT);watch(j,before);const x=j.join(leaf,a.id);j.watch(null);assert.equal(x.error,0);assert.equal(x.flushes,x.nodeWrites);assert.deepEqual(view(j,x.result),[base,...a.spans]);rows.push({case:'structural join per-node reference barrier also with VBMODE=0',...x});}
function edit(r,model,operation,index,value,full=false){
 const old=word(r.m,s.VROOT),oldModel=view(r),before=old?decode(r).bytes:Buffer.alloc(0),pos=at(oldModel,index);watch(r,old,model);const x=operation==='insert'?r.xinsert(pos,value):r.xremove(pos);r.watch(null);assert.equal(x.error,0,JSON.stringify({operation,index,...x}));assert.deepEqual(view(r),model);if(old){const d=decode(r);assert.deepEqual(d.bytes.subarray(0,before.length),before);assert.deepEqual(treeView(d.nodes,old).spans,oldModel);}assert.equal(wide(r.m,s.VDOC),length(model));if(full||!model.length)check(r,model);else{sample(r,model);assert.equal(r.seek(length(model)).error,1);}return x;
}
// Exact slot coverage and the 6/7 on-disk split shape.
for(let index=0;index<=12;index++){
 const r=rig(),initial=Array.from({length:12},(_,i)=>span(i));r.m.write(s.VBMODE,1);r.select(r.packed(initial));const expected=initial.slice(),value={kind:1,offset:600000,length:65537};expected.splice(index,0,value);const x=edit(r,expected,'insert',index,value,true),d=decode(r),n=d.nodes.get(x.root);assert.equal(x.nodeWrites,3);assert.equal(x.flushes,3);assert.equal(n[0],1);assert.equal(d.nodes.get(n.readUInt16LE(8))[8],6);assert.equal(d.nodes.get(n.readUInt16LE(10))[8],7);rows.push({case:'full root leaf split at each of thirteen insertion boundaries with u32 growth',index,...x});
}
// Growing both ends exercises opposite ancestor changes. Then remove every span.
const g=rig();g.m.write(s.VBMODE,1);let model=[];const retained=[];let maxSpans=0,structuralSamples=[];
for(let i=0;i<160;i++){
 const index=i<80?model.length:0,value=i===0?{kind:0,offset:0,length:65537}:span(i),next=model.slice();next.splice(index,0,value);if(model.length&&i%20===0)retained.push({id:word(g.m,s.VROOT),spans:model});const x=edit(g,next,'insert',index,value,i%32===0);if(x.flushes>1)structuralSamples.push({operation:'insert',...x});model=next;maxSpans=Math.max(maxSpans,model.length);rows.push({case:'grow both ends through repeated leaf splits and ancestor balancing',index,...x});
}
let seed=0x52ea91;
for(let i=0;i<240;i++){
 seed^=seed<<13;seed^=seed>>>17;seed^=seed<<5;const ins=(seed>>>0)%3===0,index=(seed>>>4)%(model.length+(ins?1:0)),value=span(200+i),next=model.slice();if(ins)next.splice(index,0,value);else next.splice(index,1);const x=edit(g,next,ins?'insert':'delete',index,value,i%32===0);model=next;maxSpans=Math.max(maxSpans,model.length);if(x.flushes>1)structuralSamples.push({operation:ins?'insert':'delete',...x});rows.push({case:'seeded structural mixed edit with independent whole-tree model',operation:ins?'insert':'delete',index,...x});
}
while(model.length){const index=model.length%2?0:model.length-1,next=model.filter((_,i)=>i!==index),x=edit(g,next,'delete',index,undefined,model.length<4);model=next;rows.push({case:'drain alternating ends through parent removal to empty',index,...x});}
const history=decode(g);for(const q of retained){assert.deepEqual(treeView(history.nodes,q.id).spans,q.spans);g.select(q.id);sample(g,q.spans);}g.select(0);assert.ok(retained.length>0);rows.push({case:'all retained historic roots after structural edits and empty final document',snapshots:retained.length,maxSpans});console.log(`Structural model sequences passed: ${rows.length} cases`);
// Root-parent removal needs no new node or disk mutation.
for(const side of [0,1]){const r=rig(),a=span(1),b=span(2);r.m.write(s.VBMODE,1);const l=r.leaf(a),rr=r.leaf(b);r.select(r.branch(l,rr));const before=decode(r).bytes,x=edit(r,side?[a]:[b],'delete',side?1:0,undefined,true);assert.equal(x.nodeWrites,0);assert.equal(x.flushes,0);assert.deepEqual(decode(r).bytes,before);rows.push({case:'remove nonroot final descriptor and publish verified sibling root without writes',side,...x});}
function setup(op){const r=rig();r.m.write(s.VBMODE,1);if(op==='split')r.select(r.packed(Array.from({length:12},(_,i)=>span(i))));else{const a=r.leaf(span(0)),b=r.leaf(span(1)),c=r.leaf(span(2)),d=r.leaf(span(3)),e=r.leaf(span(4)),f=r.leaf(span(5));r.select(r.branch(r.branch(a,b),r.branch(r.branch(c,d),r.branch(e,f))));}return r;}
const perform=(r,op)=>op==='split'?r.xinsert(0,span(20)):r.xremove(0);
// Exhaust every actual write and flush; selected read/close and verified payload failures.
for(const op of ['split','drop']){
 const baseline=setup(op),start=baseline.trace.length,ok=perform(baseline,op);assert.equal(ok.error,0);const trace=baseline.trace.slice(start),configs=[];
 for(const fn of [34,48])for(let n=1;n<=trace.filter(e=>e.fn===fn).length;n++)for(const mode of ['before','after'])configs.push({fn,n,mode});
 for(const fn of [33,16]){const count=trace.filter(e=>e.fn===fn).length;for(const n of new Set([1,Math.ceil(count/2),count]))configs.push({fn,n,mode:'after'});}
 let read=0,wrote=false,firstReadback;for(const e of trace){if(e.fn===34)wrote=true;if(e.fn===33){read++;if(wrote&&firstReadback===undefined)firstReadback=read;}}
 for(const mode of ['damage','valid'])configs.push({fn:33,n:firstReadback,mode});
 for(const config of configs){const r=setup(op),old=word(r.m,s.VROOT),oldNext=word(r.m,s.VNEXT),before=decode(r).bytes,original=view(r);const stop=r.fault(config.fn,config.n,{mode:config.mode});watch(r,old);const x=perform(r,op);r.watch(null);stop();assert.notEqual(x.error,0,JSON.stringify({op,config,...x}));assert.equal(x.root,old);assert.equal(x.result===old&&x.error===0,false);assert.deepEqual(Buffer.from(volume(r.image,'B').read('VINDEX.VXP')).subarray(0,before.length),before);if(x.next!==oldNext){assert.equal(x.ready,2);assert.equal(r.xinsert(0,span(40)).error,7);assert.equal(r.xremove(0).error,7);}sample(r,original);rows.push({case:'structural failure retains root and old prefix, freezes after allocation',operation:op,...config,...x});}
}
for(const op of ['split','drop']){const r=setup(op),old=word(r.m,s.VROOT),before=decode(r).bytes;setword(r.m,s.VNEXT,65530);const x=perform(r,op);assert.equal(x.error,1);assert.equal(x.root,old);assert.equal(x.nodeWrites,0);assert.equal(x.next,65530);assert.deepEqual(decode(r).bytes,before);rows.push({case:'conservative whole structural path ID reserve refuses before writes',operation:op,...x});}
{const r=setup('drop');assert.equal(r.seek(0).error,0);const depth=r.m.read(s.VDEPTH),reserve=4*depth+10,old=word(r.m,s.VROOT),cursor=65535-(3*depth+10);assert.ok(depth>0);setword(r.m,s.VNEXT,cursor);const x=perform(r,'drop');assert.equal(x.error,1);assert.equal(x.next,cursor);assert.equal(x.root,old);assert.equal(x.nodeWrites,0);rows.push({case:'four-node ancestor reserve rejects before allocation where three-node margin would admit',depth,reserve,...x});}
const exhausted=rig();setword(exhausted.m,s.VNEXT,65535);const zero=exhausted.join(0,0);assert.equal(zero.error,0);assert.equal(zero.result,0);assert.equal(zero.nodeWrites,0);rows.push({case:'empty join needs no allocation even with exhausted IDs',...zero});
for(const [f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vstruct.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Isolated native AVL join and structural descriptor insert/delete, leaf split/parent removal and immutable roots. Logical descriptor mappings only: no actual text backing, arbitrary-byte splitting/range splicing/coalescing, persistent ownership/undo/GC or source Save/recovery integration. No arbitrary reset/controller/hardware/review acceptance.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,stackBytes:512,maxObservedStackBytes:s.STACK-minSp,maxObservedJoinDepth:maxJoinDepth,visitedNativeSymbols:visits,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),comparison:'Structural operations deliberately use verified per-node reference barriers, irrespective of VBMODE. Normal within-leaf mutations retain original selectable barriers. Samples below are functional sequence observations, not a paired complete-engine performance experiment.',structuralSamples,cases:rows.length,rows},null,2)+'\n');console.log(`Structural index: ${rows.length} candidate checks passed; ${out}`);
