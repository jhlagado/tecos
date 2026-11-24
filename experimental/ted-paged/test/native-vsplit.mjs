// Native arbitrary-byte splits of known roots, logical reference intervals only.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig,decode,treeView,check,sample} from './vfixture.mjs';
const {volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const length=a=>a.reduce((n,x)=>n+x.length,0),view=(r,id)=>id?treeView(decode(r).nodes,id).spans:[];
function cut(a,pos){const left=[],right=[];for(const x of a){if(pos>=x.length){left.push({...x});pos-=x.length;}else if(pos){left.push({...x,length:pos});right.push({...x,offset:x.offset+pos,length:x.length-pos});pos=0;}else right.push({...x});}assert.equal(pos,0);return[left,right];}
function normalize(a){const out=[];for(const x of a){const p=out.at(-1);if(p&&p.kind===x.kind&&p.offset+p.length===x.offset)p.length+=x.length;else out.push({...x});}return out;}
function tree(r,leaves){if(leaves.length===1)return leaves[0];const half=Math.floor(leaves.length/2);return r.branch(tree(r,leaves.slice(0,half)),tree(r,leaves.slice(half)));}
function build(r,a,width=12){const leaves=[];for(let i=0;i<a.length;i+=width){const part=a.slice(i,i+width);leaves.push(part.length===1?r.leaf(part[0]):r.packed(part));}return tree(r,leaves);}
let minSp=s.STACK,maxJoinDepth=0;
function watch(r,old,doc,expected){let guarded=false,returning=false;
 r.watch(m=>{assert.equal(word(m,s.VROOT),old);assert.equal(wide(m,s.VDOC),doc);assert.ok(r.cpu.sp>=s.STACK-512);minSp=Math.min(minSp,r.cpu.sp);maxJoinDepth=Math.max(maxJoinDepth,m.read(s.VJDEP));
  if(m.pc===s.VSBEGIN)guarded=true;
  if(m.pc===s.VSDONE){assert.ok(expected!==undefined,'failed split must not return handles');assert.equal(m.read(s.VERR),0);assert.equal(m.read(s.VBPHASE),0);assert.equal(m.read(s.VBACT),0);assert.deepEqual(view(r,word(m,s.VSLWORK)),expected[0]);assert.deepEqual(view(r,word(m,s.VSRWORK)),expected[1]);returning=true;}
  if(guarded&&!returning){assert.equal(word(m,s.VSLEFT),0);assert.equal(word(m,s.VSRIGHT),0);}
 });
}
function one(r,id,a,pos,{full=false,label='independent split model'}={}){
 const expected=cut(a,pos),old=word(r.m,s.VROOT),doc=wide(r.m,s.VDOC),before=decode(r).bytes;watch(r,old,doc,expected);const x=r.split(id,pos);r.watch(null);assert.equal(x.error,0,JSON.stringify({pos,...x}));assert.equal(x.root,old);assert.equal(wide(r.m,s.VDOC),doc);assert.equal(x.result,0);assert.equal(x.flushes,x.nodeWrites);assert.equal(x.next-wordFromBefore(before),x.nodeWrites);assert.deepEqual(decode(r).bytes.subarray(0,before.length),before);assert.deepEqual(view(r,x.left),expected[0]);assert.deepEqual(view(r,x.right),expected[1]);assert.deepEqual(normalize([...view(r,x.left),...view(r,x.right)]),normalize(a));
 for(const[i,h]of[x.left,x.right].entries()){r.select(h);if(full||!expected[i].length)check(r,expected[i]);else{sample(r,expected[i]);assert.equal(r.seek(length(expected[i])).error,1);}}r.select(old);
 if(pos===0){assert.equal(x.left,0);assert.equal(x.right,id);assert.equal(x.nodeWrites,0);}if(pos===length(a)){assert.equal(x.left,id);assert.equal(x.right,0);assert.equal(x.nodeWrites,0);}
 rows.push({case:label,position:pos,logicalBytes:length(a),...x});return {x,expected};
}
// Successful fixture constructors allocate consecutive verified IDs.
const wordFromBefore=bytes=>bytes.length/128+1;
// Empty input while another root is public, then a legacy 64 KiB singleton.
const simple=rig(),current=simple.leaf({kind:1,offset:10,length:7});simple.select(current);one(simple,0,[],0,{full:true,label:'empty known input preserves unrelated active document'});
const legacy=[{kind:0,offset:65536,length:65537}],legacyRoot=simple.leaf(legacy[0]);for(const pos of [0,1,127,128,129,511,512,513,32767,32768,65535,65536,65537])one(simple,legacyRoot,legacy,pos,{full:true,label:'legacy reference split crosses native u32/record/page boundaries'});
// Every byte and boundary in a twelve-entry leaf, including thirteen references
// across the two results when the selected descriptor is split internally.
const small=Array.from({length:12},(_,i)=>({kind:i%2,offset:i*100,length:i+1})),smallRoot=simple.packed(small);for(let pos=0;pos<=length(small);pos++)one(simple,smallRoot,small,pos,{full:true,label:'every byte of twelve-slot packed leaf'});
const widths=[1,127,128,129,511,512,513,65535,65536,65537,131071,131073],wideSpans=widths.map((n,i)=>({kind:i%2,offset:500000+i*150000,length:n})),wideRoot=simple.packed(wideSpans),positions=new Set([0,length(wideSpans)]);let at=0;
for(const x of wideSpans){for(const d of [0,1,Math.floor(x.length/2),x.length-1,x.length])if(d<=x.length)positions.add(at+d);at+=x.length;}
for(const pos of [127,128,129,511,512,513,32767,32768,32769,65535,65536,65537,131071,131072,131073,262143,262144,262145])positions.add(pos);
for(const pos of positions)one(simple,wideRoot,wideSpans,pos,{full:true,label:'packed u32 references and totals beyond 256 KiB'});
console.log(`Leaf/endpoint splits passed: ${rows.length} cases`);
const multi=rig();multi.m.write(s.VBMODE,1);const original=Array.from({length:64},(_,i)=>({kind:i%2,offset:100000+i*10000,length:2048+i%7*137})),originalRoot=build(multi,original,4),other=multi.leaf({kind:0,offset:0,length:3});multi.select(other);
const boundaryPositions=new Set([0,length(original)]);at=0;for(let i=0;i<original.length;i++){if(i%4===0)for(const d of [-1,0,1])if(at+d>=0&&at+d<=length(original))boundaryPositions.add(at+d);at+=original[i].length;}
for(const pos of boundaryPositions)one(multi,originalRoot,original,pos,{label:'multi-leaf native boundary, both ancestor directions and old prefix'});
let seed=0x35db1,model=original.map(x=>({...x})),candidate=originalRoot;const retained=[];
for(let i=0;i<48;i++){
 seed^=seed<<13;seed^=seed>>>17;seed^=seed<<5;const pos=(seed>>>0)%(length(model)+1),{x,expected}=one(multi,candidate,model,pos,{full:i%16===0,label:'seeded split/rejoin with old roots and full decoded models'});const old=word(multi.m,s.VROOT),doc=wide(multi.m,s.VDOC);multi.watch(m=>{assert.equal(word(m,s.VROOT),old);assert.equal(wide(m,s.VDOC),doc);});const q=multi.join(x.left,x.right);multi.watch(null);assert.equal(q.error,0);assert.equal(q.flushes,q.nodeWrites);const next=[...expected[0],...expected[1]];assert.deepEqual(view(multi,q.result),next);assert.deepEqual(normalize(next),normalize(original));if(i%12===0)retained.push({id:candidate,spans:model});candidate=q.result;model=next;
}
for(const q of [...retained,{id:originalRoot,spans:original}]){assert.deepEqual(view(multi,q.id),q.spans);multi.select(q.id);sample(multi,q.spans);}multi.select(other);rows.push({case:'retained input roots after repeated byte splits/rejoins',snapshots:retained.length+1,logicalBytes:length(model),finalDescriptorCount:model.length});
console.log(`Multi-leaf split models passed: ${rows.length} cases`);
function setup(){const r=rig();r.m.write(s.VBMODE,1);const a=[{kind:0,offset:100,length:65537}],b=Array.from({length:8},(_,i)=>({kind:i%2,offset:100000+i*2000,length:1000+i})),id=r.branch(r.leaf(a[0]),r.branch(r.packed(b.slice(0,4)),r.packed(b.slice(4))));r.select(r.leaf({kind:1,offset:0,length:9}));return {r,id,a:[...a,...b]};}
for(const position of [1,65537+4006+1005]){
 const base=setup(),start=base.r.trace.length,ok=base.r.split(base.id,position);assert.equal(ok.error,0);const trace=base.r.trace.slice(start),configs=[];
 for(const fn of [34,48])for(let n=1;n<=trace.filter(e=>e.fn===fn).length;n++)for(const mode of ['before','after'])configs.push({fn,n,mode});
 for(const fn of [33,16]){const count=trace.filter(e=>e.fn===fn).length;for(const n of new Set([1,Math.ceil(count/2),count]))configs.push({fn,n,mode:'after'});}
 let read=0,wrote=false,firstReadback;for(const e of trace){if(e.fn===34)wrote=true;if(e.fn===33){read++;if(wrote&&firstReadback===undefined)firstReadback=read;}}
 for(const mode of ['damage','valid'])configs.push({fn:33,n:firstReadback,mode});
 for(const config of configs){const {r,id,a}=setup(),old=word(r.m,s.VROOT),doc=wide(r.m,s.VDOC),before=decode(r).bytes,n=word(r.m,s.VNEXT),stop=r.fault(config.fn,config.n,{mode:config.mode});watch(r,old,doc);const x=r.split(id,position);r.watch(null);stop();assert.notEqual(x.error,0,JSON.stringify({position,config,...x}));assert.equal(x.root,old);assert.equal(wide(r.m,s.VDOC),doc);assert.equal(x.left,0);assert.equal(x.right,0);assert.equal(x.result,0);assert.deepEqual(Buffer.from(volume(r.image,'B').read('VINDEX.VXP')).subarray(0,before.length),before);if(x.next!==n){assert.equal(x.ready,2);const retry=r.split(id,position);assert.equal(retry.error,7);assert.equal(retry.left,0);assert.equal(retry.right,0);}r.select(id);sample(r,a);r.select(old);rows.push({case:'selected split mutation/readback failure returns no pair and retains active root/prefix',position,...config,...x});}
}
function refuse(r,id,pos,error,label){const old=word(r.m,s.VROOT),doc=wide(r.m,s.VDOC),n=word(r.m,s.VNEXT),before=decode(r).bytes;watch(r,old,doc);const x=r.split(id,pos);r.watch(null);assert.equal(x.error,error,JSON.stringify(x));assert.equal(x.left,0);assert.equal(x.right,0);assert.equal(x.result,0);assert.equal(x.next,n);assert.equal(x.nodeWrites,0);assert.equal(x.flushes,0);assert.deepEqual(decode(r).bytes,before);rows.push({case:label,position:pos,...x});}
for(const p of [length(legacy)+1,0x1000000,0xffffffff])refuse(simple,legacyRoot,p,1,'out-of-range byte position refuses without allocation');refuse(simple,0,1,1,'nonzero byte position on empty input refuses');refuse(simple,65534,0,3,'unknown unallocated handle refuses');
const quota=setup();setword(quota.r.m,s.VNEXT,65535);for(const p of [0,length(quota.a)]){const x=quota.r.split(quota.id,p);assert.equal(x.error,0);assert.equal(x.nodeWrites,0);assert.equal(x.next,65535);assert.equal(p===0?x.right:x.left,quota.id);rows.push({case:'endpoints bypass ID reserve and reuse checked input even at exhausted cursor',position:p,...x});}refuse(quota.r,quota.id,1,1,'conservative interior split ID budget refuses before writes');
const full=rig({full:true});assert.equal(volume(full.image,'B').freeBytes(),0);const empty=full.split(0,0);assert.equal(empty.error,0);assert.equal(empty.nodeWrites,0);assert.equal(empty.flushes,0);rows.push({case:'empty split succeeds on genuinely preboot-full card without allocation',...empty});
const guarded=setup();guarded.r.m.write(s.VREADY,2);refuse(guarded.r,guarded.id,0,7,'frozen mutation guard also rejects no-write endpoint split');guarded.r.m.write(s.VREADY,1);guarded.r.m.write(s.VDISK,3);refuse(guarded.r,guarded.id,1,6,'changed workspace drive rejects before I/O');
{const {r,id}=setup(),old=word(r.m,s.VROOT),doc=wide(r.m,s.VDOC),n=word(r.m,s.VNEXT);r.m.write(s.VBPHASE,1);setword(r.m,s.VRESULT,0x1234);setword(r.m,s.VSLEFT,0x4321);setword(r.m,s.VSRIGHT,0x3456);setword(r.m,s.VSLWORK,0x2345);setword(r.m,s.VSRWORK,0x4567);const x=r.split(id,1);assert.equal(x.error,4);assert.equal(x.result,0x1234);assert.equal(x.left,0x4321);assert.equal(x.right,0x3456);assert.equal(word(r.m,s.VSLWORK),0x2345);assert.equal(word(r.m,s.VSRWORK),0x4567);assert.equal(x.root,old);assert.equal(wide(r.m,s.VDOC),doc);assert.equal(x.next,n);assert.equal(x.nodeWrites,0);assert.equal(x.nodeReads,0);rows.push({case:'busy guard preserves outer batch result and split scratch/output state',...x});}
for(const [f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vsplit.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Isolated native split of known immutable root at arbitrary byte offset, verified prefix/suffix with unchanged active root/length, endpoints and selected failures. Descriptor reference interval oracle only, no actual text backing/materialization, range replacement/deletion/coalescing, production ownership/undo/GC/source Save integration or full reset/hardware/review acceptance.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,stackBytes:512,maxObservedStackBytes:s.STACK-minSp,maxObservedJoinDepth:maxJoinDepth,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),comparison:'All new split nodes use verified per-node barriers irrespective of VBMODE; existing unrelated APIs retain prior barriers. Functional observations are not a paired engine benchmark or practical/hardware latency acceptance.',cases:rows.length,rows},null,2)+'\n');console.log(`Byte split: ${rows.length} candidate checks passed; ${out}`);
