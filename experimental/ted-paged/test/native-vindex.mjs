// Isolated native immutable-node and path-replacement reference checks.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {crc32} from 'node:zlib';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig,decode,treeView,pathNodes,expectedAt,sample,check} from './vfixture.mjs';
const {volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
const single=rig(),one={kind:0,offset:65536,length:65537};const first=single.leaf(one);single.select(first);check(single,[one]);const oldRoot=word(single.m,s.VROOT),before=Buffer.from(volume(single.image,'B').read('VINDEX.VXP'));
let result=single.replace(0,{kind:1,offset:128,length:131073});assert.equal(result.error,0,JSON.stringify(result));assert.equal(result.nodeWrites,1);check(single,[{kind:1,offset:128,length:131073}]);const saved=word(single.m,s.VROOT);single.select(oldRoot);check(single,[one]);single.select(saved);assert.deepEqual(Buffer.from(volume(single.image,'B').read('VINDEX.VXP')).subarray(0,before.length),before);
rows.push({case:'u32 positions/lengths beyond 64 KiB and growth beyond 128 KiB; immutable old root retained',...result});
const r=rig(),spans=Array.from({length:320},(_,i)=>({kind:i%2,offset:i*521,length:200+i%11}));
function build(list){if(list.length===1)return r.leaf(list[0]);const middle=Math.floor(list.length/2);return r.branch(build(list.slice(0,middle)),build(list.slice(middle)));}
const handle=build(spans);r.select(handle);assert.ok(check(r,spans)>65536);const initial=decode(r);assert.equal(initial.nodes.size,639);
rows.push({case:'native balanced 320-fragment tree, every span start/middle/end and EOF checked against independent model',nodes:initial.nodes.size,bytes:wide(r.m,s.VDOC),height:initial.nodes.get(handle)[1]});
let seed=0x51a7;const snapshots=[];
for(let i=0;i<32;i++){
 seed^=seed<<13;seed^=seed>>>17;seed^=seed<<5;const index=(seed>>>0)%spans.length,pos=spans.slice(0,index).reduce((n,x)=>n+x.length,0),old=word(r.m,s.VROOT),oldSpans=spans.map(x=>({...x})),oldBytes=Buffer.from(volume(r.image,'B').read('VINDEX.VXP'));
 const span={kind:i%2,offset:300000+i*137,length:64+(seed>>>16&255)},height=pathNodes(decode(r).nodes,old,pos);
 const x=r.replace(pos,span);assert.equal(x.error,0,JSON.stringify(x));assert.equal(x.nodeWrites,height);assert.equal(x.flushes,height);assert.notEqual(x.root,old);spans[index]=span;
 assert.deepEqual(Buffer.from(volume(r.image,'B').read('VINDEX.VXP')).subarray(0,oldBytes.length),oldBytes);
 assert.deepEqual(treeView(decode(r).nodes,x.root).spans,spans);
 if(i%8===0){r.select(old);sample(r,oldSpans);r.select(x.root);snapshots.push({root:old,spans:oldSpans});}sample(r,spans);
 rows.push({case:'localized exact-leaf replace clones only root path, variable lengths and prior snapshots preserved',index,position:pos,height,...x});
}
const final=decode(r),finalRoot=word(r.m,s.VROOT);check(r,spans);for(const snap of snapshots){assert.deepEqual(treeView(final.nodes,snap.root).spans,snap.spans);r.select(snap.root);sample(r,snap.spans);}r.select(finalRoot);
rows.push({case:'all recorded prior roots remain readable after later mutations; node CRC/self IDs validate',retainedRoots:snapshots.length,nodes:final.nodes.size,indexBytes:final.bytes.length});
const invalid=rig();invalid.select(invalid.leaf({kind:0,offset:0,length:256}));const rootBefore=word(invalid.m,s.VROOT),nextBefore=word(invalid.m,s.VNEXT);
for(const [pos,span]of [[1,{length:1}],[256,{length:1}],[0,{length:0}],[0,{kind:2,length:1}],[0,{offset:0xffffff,length:1}]]){const x=invalid.replace(pos,span);assert.equal(x.error,1);assert.equal(x.nodeWrites,0);assert.equal(word(invalid.m,s.VROOT),rootBefore);assert.equal(word(invalid.m,s.VNEXT),nextBefore);}
rows.push({case:'non-boundary/EOF/zero/invalid-kind/overflow input refuses before allocation or root mutation'});
for(const fn of [34,16,48,33]) {
 const f=rig();f.select(f.leaf({kind:0,offset:0,length:65537}));const old=word(f.m,s.VROOT),oldNext=word(f.m,s.VNEXT),stop=f.fault(fn,fn===16?2:fn===33?2:1);
 const x=f.replace(0,{kind:1,offset:0,length:65538});stop();assert.notEqual(x.error,0);assert.equal(word(f.m,s.VROOT),old);assert.ok(word(f.m,s.VNEXT)>=oldNext);check(f,[{kind:0,offset:0,length:65537}]);
 if(x.ready===2){assert.equal(f.replace(0,{length:1}).error,7);}
 rows.push({case:'returned I/O error after effects never publishes new root; accepted mapping stays readable',fn,...x});
}
const foreign=rig({foreign:true});assert.equal(foreign.init.error,4);assert.match(Buffer.from(volume(foreign.image,'B').read('VINDEX.VXP')).toString(),/^foreign/);rows.push({case:'foreign workspace refused without ownership-by-name reclamation'});
const full=rig({full:true});const fullResult=full.call('VLEAF'); // Zero specification must not allocate.
assert.equal(fullResult.error,1);full.spec({kind:0,length:1});const noSpace=full.call('VLEAF');assert.notEqual(noSpace.error,0);assert.equal(word(full.m,s.VROOT),0);rows.push({case:'actual full data area refuses new node without publishing a root',...noSpace});
const intact=rig();intact.select(intact.leaf({kind:0,offset:128,length:65537}));const actual=decode(intact),rootId=word(intact.m,s.VROOT),savedNode=Buffer.from(actual.nodes.get(rootId));
const bd=(fn,param=0)=>{intact.m.write(s.FN,fn);setword(intact.m,s.PARAM,param);intact.call('INVOKE');return intact.m.read(s.RESULT);};
function rawNode(bytes){assert.ok(bd(15,s.VFCB)<4);setword(intact.m,s.VFCB+33,rootId-1);intact.m.write(s.VFCB+35,0);bytes.forEach((b,i)=>intact.m.write(s.VCHECK+i,b));assert.equal(bd(26,s.VCHECK),0);assert.equal(bd(34,s.VFCB),0);assert.ok(bd(16,s.VFCB)<4);assert.equal(bd(48),0);}
const corrupted=Buffer.from(savedNode);corrupted[17]^=1;rawNode(corrupted);const beforeBad=word(intact.m,s.VNEXT);assert.equal(intact.seek(0).error,3);assert.equal(intact.replace(0,{length:1}).error,3);assert.equal(word(intact.m,s.VROOT),rootId);assert.equal(word(intact.m,s.VNEXT),beforeBad);rawNode(savedNode);check(intact,[{kind:0,offset:128,length:65537}]);
rows.push({case:'real-ROM private-node damage is detected before mutation; explicit fixture restoration recovers the old mapping'});
const malformed=Buffer.from(savedNode);malformed.writeUInt32LE(0xffffffff,12);malformed.writeUInt32LE(crc32(malformed.subarray(0,124)),124);rawNode(malformed);assert.equal(intact.seek(0).error,3);rawNode(savedNode);rows.push({case:'checksum-valid out-of-domain leaf reference is refused before use'});
for(const context of ['configured drive','FCB drive','user']){
 if(context==='configured drive')intact.m.write(s.VDISK,1);else if(context==='FCB drive')intact.m.write(s.VFCB,1);else assert.equal(bd(32,1),0);
 const x=intact.replace(0,{length:1});assert.equal(x.error,6);assert.equal(x.nodeWrites,0);assert.equal(x.nodeReads,0);assert.equal(word(intact.m,s.VROOT),rootId);
 if(context==='configured drive')intact.m.write(s.VDISK,2);else if(context==='FCB drive')intact.m.write(s.VFCB,2);else assert.equal(bd(32,0),0);
 rows.push({case:'workfile context mismatch refused before node I/O',context,...x});
}
for(const [f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vindex.json'));mkdirSync(dirname(out),{recursive:true});
writeFileSync(out,JSON.stringify({scope:'Isolated immutable chunk-tree node store, balanced construction, u32 seek and exact-leaf path-copy replacement only. General splicing/rebalancing, byte backing, live editor integration, GC/undo policy, restart ownership and hardware/review acceptance remain unimplemented.',node:process.version,fixtureSha256,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,stackBytes:512,sources,runnerSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),cases:rows.length,rows},null,2)+'\n');
console.log(`Localized index: ${rows.length} native candidate checks passed; ${out}`);
