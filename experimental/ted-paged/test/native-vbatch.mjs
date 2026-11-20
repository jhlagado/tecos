// Same-binary/RAM per-node vs operation-wide immutable-index publication.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
import {dirname,resolve,join} from 'node:path';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {root,tecos,sha,sources,fixtureSha256,bin,s,word,wide,put,rig,decode,treeView,pathNodes,sample,check} from './vfixture.mjs';
const {volume}=await import(pathToFileURL(join(tecos,'test/lib/fixtures.mjs')));
const runnerSha256=sha(readFileSync(fileURLToPath(import.meta.url))),rows=[];
function tree(r,spans){if(spans.length===1)return r.leaf(spans[0]);const n=Math.floor(spans.length/2);return r.branch(tree(r,spans.slice(0,n)),tree(r,spans.slice(n)));}
const initial=Array.from({length:320},(_,i)=>({kind:i%2,offset:i*521,length:200+i%11}));
const machines=[0,1].map(mode=>{const r=rig();r.m.write(s.VBMODE,mode);r.select(tree(r,initial));return r;});
assert.equal(sha(decode(machines[0]).bytes),sha(decode(machines[1]).bytes));
const spans=initial.map(x=>({...x})),samples=[[],[]];let seed=0x51a7;
for(let i=0;i<32;i++){
 seed^=seed<<13;seed^=seed>>>17;seed^=seed<<5;const index=(seed>>>0)%spans.length,pos=spans.slice(0,index).reduce((n,x)=>n+x.length,0),span={kind:i%2,offset:300000+i*137,length:64+(seed>>>16&255)};
 const pair=[];
 for(const mode of [0,1]) {
  const r=machines[mode],old=word(r.m,s.VROOT),before=decode(r),depth=pathNodes(before.nodes,old,pos);let verifyReads=0,flushes=0,seenStage=false,seenVerify=false;
  r.watch(m=>{const phase=m.read(s.VBPHASE);if(mode&&phase){assert.equal(word(m,s.VROOT),old);if(phase===1)seenStage=true;if(phase===2)seenVerify=true;}
   if(mode&&m.pc===5){if(r.cpu.c===33&&phase===2)verifyReads++;if(r.cpu.c===48&&phase===1)flushes++;}});
  const x=r.replace(pos,span);r.watch(null);assert.equal(x.error,0,JSON.stringify({mode,...x}));assert.equal(x.nodeWrites,depth);assert.equal(x.flushes,mode?1:depth);
  if(mode){assert.ok(seenStage&&seenVerify);assert.equal(verifyReads,depth);assert.equal(flushes,1);assert.equal(r.m.read(s.VBACT),0);assert.equal(r.m.read(s.VBPHASE),0);}
  const after=decode(r);assert.deepEqual(after.bytes.subarray(0,before.bytes.length),before.bytes);
  const expected=spans.map(x=>({...x}));expected[index]=span;assert.deepEqual(treeView(after.nodes,x.root).spans,expected);sample(r,expected);
  pair.push({mode,...x,verifiedNewNodes:verifyReads,indexSha256:sha(after.bytes)});samples[mode].push(x);
 }
 assert.equal(pair[0].indexSha256,pair[1].indexSha256);assert.equal(pair[0].root,pair[1].root);spans[index]=span;
 rows.push({case:'same binary/declared RAM and initial setup; complete path publication and byte-identical index across strategies',index,position:pos,samples:pair});
}
for(const r of machines)check(r,spans);
const median=a=>{a.sort((a,b)=>a-b);return(a[15]+a[16])/2;};
const summary=samples.map((a,mode)=>({mode,medianSecondsAt4MHz:median(a.map(x=>x.secondsAt4MHz)),medianCycles:median(a.map(x=>x.cycles)),medianFlushes:median(a.map(x=>x.flushes)),medianNodeReads:median(a.map(x=>x.nodeReads)),medianNodeWrites:median(a.map(x=>x.nodeWrites))}));
console.log('Publication comparison:',JSON.stringify(summary));
function small(){const r=rig();r.m.write(s.VBMODE,1);const spans=Array.from({length:8},(_,i)=>({kind:0,offset:i*8200,length:8192+(i===7?1:0)}));r.select(tree(r,spans));return {r,spans};}
const configs=[{fn:15,target:'VWFCB',phase:0,mode:'after'},
 ...[1,4].flatMap(n=>['before','after'].map(mode=>({fn:34,target:'VWFCB',phase:1,n,mode}))),
 {fn:33,target:'VFCB',phase:1,mode:'after'},
 ...['before','after'].map(mode=>({fn:16,target:'VWFCB',phase:1,mode})),
 ...['before','after'].map(mode=>({fn:48,phase:1,mode})),
 ...[1,4].map(n=>({fn:33,target:'VFCB',phase:2,n,mode:'after'})),
 {fn:33,target:'VFCB',phase:2,mode:'damage'},
 {fn:33,target:'VFCB',phase:2,mode:'valid'}];
for(const config of configs){
 const {r,spans}=small(),old=word(r.m,s.VROOT),before=decode(r).bytes,next=word(r.m,s.VNEXT);let finishedReads=0;
 r.watch(m=>{if(m.read(s.VBPHASE))assert.equal(word(m,s.VROOT),old);if(m.pc===5&&r.cpu.c===33&&m.read(s.VBPHASE)===2)finishedReads++;});
 const stop=r.fault(config.fn,config.n??1,config),x=r.replace(0,{kind:1,offset:0,length:8193});stop();r.watch(null);
 assert.notEqual(x.error,0);assert.equal(word(r.m,s.VROOT),old);assert.equal(r.m.read(s.VBACT),0);assert.equal(r.m.read(s.VBPHASE),0);assert.ok(word(r.m,s.VNEXT)>=next);
 assert.deepEqual(Buffer.from(volume(r.image,'B').read('VINDEX.VXP')).subarray(0,before.length),before);sample(r,spans);
 assert.equal(r.replace(0,{kind:1,offset:0,length:8193}).error,7);
 rows.push({case:config.mode==='valid'?'valid individual checksum cannot substitute for expected operation-wide data digest':'staging/barrier/verification failure retains accepted root and freezes uncertain mutation',config,finishedReads,...x});
}
// A data-sector cut is not a restart/ownership protocol. Check only preserved
// accepted physical prefix and unpublished RAM root; no guessed new-root import.
class Cut extends Error {}
for(const prefix of [0,31,128,255,511,512]){
 const {r}=small(),old=word(r.m,s.VROOT),v=volume(r.image,'B'),before=Buffer.from(v.read('VINDEX.VXP')),blocks=v.find('VINDEX.VXP').entries.flatMap(e=>e.blocks);
 const lbas=new Set(blocks.flatMap(block=>Array.from({length:v.blockBytes/512},(_,i)=>(v.data.byteOffset-r.image.byteOffset+block*v.blockBytes)/512+i)));
 const shadow=Buffer.from(r.image),sourceHash=sha(Buffer.from(volume(r.image,'A').read('SOURCE.TXT')));let hit=false;
 r.m.sd.onWrite=image=>{const cmd=r.m.sd.getLastCommand(),off=cmd.arg*512;if(r.m.read(s.VBPHASE)===1&&lbas.has(cmd.arg)){const next=Buffer.from(image.subarray(off,off+512));for(let i=prefix;i<512;i++)next[i]=shadow[off+i];image.set(next,off);hit=true;throw new Cut();}shadow.set(image.subarray(off,off+512),off);};
 assert.throws(()=>r.replace(0,{kind:1,offset:0,length:8193}),Cut);assert.ok(hit);r.m.sd.onWrite=undefined;assert.equal(word(r.m,s.VROOT),old);
 assert.deepEqual(Buffer.from(volume(r.image,'B').read('VINDEX.VXP')).subarray(0,before.length),before);assert.equal(sha(Buffer.from(volume(r.image,'A').read('SOURCE.TXT'))),sourceHash);
 rows.push({case:'selected persisted data-sector old/new prefix cut preserves prior physical nodes and unpublished root; no restart claim',prefix});
}
const quota=small(),old=word(quota.r.m,s.VROOT);quota.r.m.write(s.VNEXT,255);quota.r.m.write(s.VNEXT+1,255);const q=quota.r.replace(0,{kind:1,length:1});assert.equal(q.error,1);assert.equal(q.nodeWrites,0);assert.equal(q.flushes,0);assert.equal(q.root,old);rows.push({case:'complete path ID budget refused before writer opens or root changes',...q});
for(const[f,h]of Object.entries(sources))assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/src',f))),h);assert.equal(sha(readFileSync(fileURLToPath(import.meta.url))),runnerSha256);assert.equal(sha(readFileSync(join(root,'experimental/ted-paged/test/vfixture.mjs'))),fixtureSha256);
const out=resolve(process.argv[2]??join(root,'build/ted-paged/vbatch.json'));mkdirSync(dirname(out),{recursive:true});
writeFileSync(out,JSON.stringify({scope:'Same-binary/declared RAM candidate per-node vs whole-path barrier plus selected API/physical-data cut preservation. Exact-leaf replacement only; no source text integration, arbitrary directory/controller reset, root discovery, undo/GC, hardware or review acceptance.',node:process.version,binaryBytes:bin.bytes.length,binarySha256:sha(bin.bytes),externalNodeBuffersBytes:256,externalPathBytes:96,externalStructuralBytes:117,externalCrcTableBytes:1024,stackBytes:512,sources,runnerSha256,fixtureSha256,romSha256:sha(readFileSync(join(tecos,'build/tecos/tecos.rom'))),comparison:'Independent machines, same native binary/RAM/card shape and deterministic initial tree; only VBMODE differs. Lower ROM caches not independently normalized. Initial native construction and oracle checking excluded from samples.',summary,cases:rows.length,rows},null,2)+'\n');
console.log(`Batched index: ${rows.length} candidate checks passed; ${out}`);
