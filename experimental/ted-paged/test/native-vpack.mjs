// Same binary/RAM/logical edits: single-span vs packed immutable leaves.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {crc32} from 'node:zlib';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,setword,rig,decode,treeView,pathNodes,sample,check} from './vfixture.mjs';
const {volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
function tree(r,leaves){if(leaves.length===1)return leaves[0];const n=Math.floor(leaves.length/2);return r.branch(tree(r,leaves.slice(0,n)),tree(r,leaves.slice(n)));}
function build(r,spans,packed){const leaves=[];for(let i=0;i<spans.length;i+=packed?12:1)leaves.push(packed?r.packed(spans.slice(i,i+12)):r.leaf(spans[i]));return tree(r,leaves);}
const initial=Array.from({length:320},(_,i)=>({kind:i%2,offset:i*521,length:200+i%11}));
const machines=[false,true].map(packed=>{const r=rig();r.m.write(s.VBMODE,1);r.select(build(r,initial,packed));check(r,initial);return r;});
const allocations=r=>{const v=volume(r.image,'B'),f=v.find('VINDEX.VXP');return {logicalBytes:f.bytes,allocatedBytes:new Set(f.entries.flatMap(e=>e.blocks)).size*v.blockBytes,directoryEntries:f.entries.length,nodes:f.records};};
const before=machines.map(allocations),spans=initial.map(x=>({...x})),allSamples=[[],[]],snapshots=[[],[]];let seed=0x51a7;
assert.equal(before[0].nodes,639);assert.equal(before[1].nodes,53);rows.push({case:'native construction and complete seek oracle for identical 320-span/65,595-byte logical view',layouts:before});
for(let i=0;i<32;i++){
 seed^=seed<<13;seed^=seed>>>17;seed^=seed<<5;const index=(seed>>>0)%spans.length,pos=spans.slice(0,index).reduce((n,x)=>n+x.length,0),span={kind:i%2,offset:300000+i*137,length:64+(seed>>>16&255)},expected=spans.map(x=>({...x}));expected[index]=span;
 const pair=[];
 for(let mode=0;mode<2;mode++){
  const r=machines[mode],old=word(r.m,s.VROOT),oldSpans=spans.map(x=>({...x})),prev=decode(r),path=pathNodes(prev.nodes,old,pos);
  r.watch(m=>{if(m.read(s.VBPHASE))assert.equal(word(m,s.VROOT),old);});
  const x=r.replace(pos,span);r.watch(null);assert.equal(x.error,0,JSON.stringify({mode,...x}));assert.equal(x.nodeWrites,path);assert.equal(x.flushes,1);
  const now=decode(r);assert.deepEqual(now.bytes.subarray(0,prev.bytes.length),prev.bytes);assert.deepEqual(treeView(now.nodes,x.root).spans,expected);sample(r,expected);
  if(i%8===0)snapshots[mode].push({root:old,spans:oldSpans});
  allSamples[mode].push(x);pair.push({packed:!!mode,pathLength:path,...x});
 }
 spans[index]=span;rows.push({case:'identical seeded descriptor replacement, independent native mappings/prefixes and full decoded model',index,position:pos,samples:pair});
}
for(let mode=0;mode<2;mode++){const r=machines[mode],last=word(r.m,s.VROOT),d=decode(r);check(r,spans);for(const q of snapshots[mode]){assert.deepEqual(treeView(d.nodes,q.root).spans,q.spans);r.select(q.root);sample(r,q.spans);}r.select(last);}
const after=machines.map(allocations),median=a=>{a.sort((a,b)=>a-b);return(a[15]+a[16])/2;};
const summary=allSamples.map((a,i)=>({packed:!!i,medianSecondsAt4MHz:median(a.map(x=>x.secondsAt4MHz)),medianCycles:median(a.map(x=>x.cycles)),medianNodeReads:median(a.map(x=>x.nodeReads)),medianNodeWrites:median(a.map(x=>x.nodeWrites)),medianFlushes:median(a.map(x=>x.flushes)),before:before[i],after:after[i]}));
rows.push({case:'complete final seek checks and retained prior roots for both layouts',retainedRootsPerLayout:4,layouts:after});console.log('Packed comparison:',JSON.stringify(summary));
const wideCase=rig(),wideSpans=[{kind:0,offset:65536,length:65537},{kind:1,offset:262145,length:131073}];wideCase.m.write(s.VBMODE,1);wideCase.select(wideCase.packed(wideSpans));check(wideCase,wideSpans);
let x=wideCase.replace(65537,{kind:1,offset:400000,length:65539});assert.equal(x.error,0);wideSpans[1]={kind:1,offset:400000,length:65539};check(wideCase,wideSpans);assert.equal(x.nodeWrites,1);rows.push({case:'packed u32 descriptor boundary and variable length across 64/128 KiB',...x});
const mixed=rig(),left=[{kind:0,offset:0,length:8193}],right=[{kind:0,offset:16384,length:32768},{kind:1,offset:90000,length:65537}];mixed.select(mixed.branch(mixed.leaf(left[0]),mixed.packed(right)));check(mixed,[...left,...right]);rows.push({case:'single-span and packed leaf types coexist in one checked tree'});
const bounds=rig(),boundSpans=initial.slice(0,12);bounds.select(bounds.packed(boundSpans));const saved=word(bounds.m,s.VROOT);
for(let i=0,pos=0;i<12;pos+=boundSpans[i].length,i++){const spec={kind:i%2,offset:700000+i*400,length:130+i};const result=bounds.replace(pos,spec);assert.equal(result.error,0);boundSpans[i]=spec;const d=decode(bounds);assert.deepEqual(treeView(d.nodes,result.root).spans,boundSpans);sample(bounds,boundSpans);}
check(bounds,boundSpans);assert.equal(treeView(decode(bounds).nodes,saved).spans.length,12);rows.push({case:'all twelve packed descriptor slots replace at exact starts without touching neighbors'});
const invalid=rig(),oldNext=word(invalid.m,s.VNEXT);
for(const count of [0,13]){invalid.m.write(s.VPCOUNT,count);const q=invalid.call('VPLEAF');assert.equal(q.error,1);assert.equal(q.nodeWrites,0);assert.equal(q.next,oldNext);}
function input(list){for(let i=0;i<128;i++)invalid.m.write(s.VCHECK+i,0);list.forEach((x,i)=>{const p=s.VCHECK+i*9;invalid.m.write(p,x.kind??0);put(invalid.m,p+1,x.offset??0);put(invalid.m,p+5,x.length);});invalid.m.write(s.VPCOUNT,list.length);return invalid.call('VPLEAF');}
for(const list of [[{length:0}],[{kind:2,length:1}],[{offset:0xffffff,length:1}],Array.from({length:12},()=>({length:0x1fffff}))]){const q=input(list);assert.equal(q.error,1);assert.equal(q.nodeWrites,0);assert.equal(q.next,oldNext);}
rows.push({case:'packed count, per-reference and summed-length invalid inputs refuse before node allocation'});
const damaged=rig();damaged.select(damaged.packed(initial.slice(0,12)));const id=word(damaged.m,s.VROOT),original=Buffer.from(decode(damaged).nodes.get(id));
function raw(bytes){const bd=(fn,param=0)=>{damaged.m.write(s.FN,fn);setword(damaged.m,s.PARAM,param);damaged.call('INVOKE');return damaged.m.read(s.RESULT);};assert.ok(bd(15,s.VFCB)<4);setword(damaged.m,s.VFCB+33,id-1);damaged.m.write(s.VFCB+35,0);bytes.forEach((b,i)=>damaged.m.write(s.VCHECK+i,b));assert.equal(bd(26,s.VCHECK),0);assert.equal(bd(34,s.VFCB),0);assert.ok(bd(16,s.VFCB)<4);assert.equal(bd(48),0);}
for(const change of ['count','unselected kind','sum']){const n=Buffer.from(original);if(change==='count')n[8]=13;else if(change==='unselected kind')n[111]=2;else n.writeUInt32LE(n.readUInt32LE(4)+1,4);n.writeUInt32LE(crc32(n.subarray(0,124)),124);raw(n);assert.equal(damaged.seek(0).error,3);assert.equal(damaged.replace(0,{kind:1,offset:0,length:1}).error,3);assert.equal(word(damaged.m,s.VROOT),id);raw(original);rows.push({case:'checksum-valid malformed packed node refuses before use, including an unselected descriptor',change});}
for(const mode of ['after','valid']){const r=rig(),list=initial.slice(0,24);r.m.write(s.VBMODE,1);r.select(build(r,list,true));const old=word(r.m,s.VROOT),before=decode(r).bytes,stop=r.fault(mode==='after'?34:33,1,{target:mode==='after'?'VWFCB':'VFCB',phase:mode==='after'?1:2,mode});const result=r.replace(0,{kind:1,offset:0,length:201});stop();assert.notEqual(result.error,0);assert.equal(result.root,old);assert.equal(result.ready,2);assert.deepEqual(Buffer.from(volume(r.image,'B').read('VINDEX.VXP')).subarray(0,before.length),before);sample(r,list);rows.push({case:'packed mutation write/readback uncertainty retains accepted root and freezes',mode,...result});}
for(const[f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vpack.json'));mkdirSync(dirname(out),{recursive:true});writeFileSync(out,JSON.stringify({scope:'Same-binary/RAM isolated single-span vs 12-span leaf layouts, identical logical view/edits and selected packed-node boundary/integrity/error checks. No general splice/rebalance, text backing, production root/undo/GC/restart or hardware/review acceptance.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,stackBytes:512,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),comparison:'Independent native machines with identical binary/RAM/logical descriptors and edits, both using whole-path barrier. Physical tree shape/layout and warmed ROM cache state differ by design; cache capacity is unchanged, not independently cold-normalized. Setup/model checking excluded.',summary,cases:rows.length,rows},null,2)+'\n');console.log(`Packed leaves: ${rows.length} candidate checks passed; ${out}`);
