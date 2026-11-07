// Discover sparse module address references through native TAS builds only.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {encodeFixups,numericBindingInclude} from './numeric-binding-format.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
const [root,packet,out,report]=process.argv.slice(2);
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),includes={},sourceHashes={};
for(const n of ['decwide','fmtstate','f32fmt']){const p='src/runtime/f32/'+n+'.asm',s=readFileSync(new URL('../'+p,import.meta.url),'utf8');includes[n.toUpperCase()+'.ASM']=s;sourceHashes[p]=sha(Buffer.from(s));}
const wideNames=['DZ128','DC128','DM128','DMCOUNT','DL128','DLSPAN','DR128','DRSPAN','DG128','DGSPAN','DS128','DSSPAN','DB128'];
const canon={wide:0x400,formatter:0x1000,work:0x6000,quantity:0x70},exports={};let nativeBuilds=0;
function build(group,bases){const origin=bases[group],names=group==='wide'?wideNames:['F32FMT','FTABLE','FMTEND'],equ={BBASE:origin};
 if(group==='formatter'){equ.FWORK=bases.work;equ.TRAP_IQ=bases.quantity;for(const n of wideNames)equ[n]=bases.wide+exports[n];}
 const addr=Object.entries(equ).map(([n,v])=>n+' EQU $'+v.toString(16)).join('\n')+'\n',body=group==='wide'?'%include "DECWIDE.ASM"\n':'%include "FMTSTATE.ASM"\n%include "F32FMT.ASM"\n';
 const source='%include "NBADDR.INC"\n  ORG $0100\n  DS BBASE-$0100\nNBSTART:\n'+body+'\nNBEND:\n  DB "NBND"\n  DW NBSTART,NBEND,'+names.join(',')+'\n';
 const a=h.assemble(source,'NB'+(group==='wide'?'WIDE':'FMT'),{...includes,'NBADDR.INC':addr});nativeBuilds++;const all=Buffer.from(a.bytes),tag=all.lastIndexOf('NBND');assert.ok(tag>=origin-256);const word=i=>all.readUInt16LE(tag+4+i*2);assert.equal(word(0),origin);assert.equal(word(1),tag+256);assert.ok(all.subarray(0,origin-256).every(x=>x===0));
 return {bytes:all.subarray(origin-256,tag),exports:Object.fromEntries(names.map((n,i)=>[n,word(i+2)-origin])),origin,fixtureSha256:sha(all)};}
const groups=[];
for(const group of ['wide','formatter']){const baseline=build(group,canon),repeat=build(group,canon);assert.deepEqual(baseline.bytes,repeat.bytes);assert.deepEqual(baseline.exports,repeat.exports);if(group==='wide')Object.assign(exports,baseline.exports);const kinds=group==='wide'?['wide']:['formatter','wide','work','quantity'],fixups=[];
 for(let kind=0;kind<kinds.length;kind++){const cls=kinds[kind],variant=build(group,{...canon,[cls]:canon[cls]+256});assert.equal(variant.bytes.length,baseline.bytes.length);const changed=[];for(let i=0;i<baseline.bytes.length;i++)if(baseline.bytes[i]!==variant.bytes[i])changed.push(i);for(const hi of changed){assert.ok(hi>0);const offset=hi-1;assert.equal(variant.bytes.readUInt16LE(offset),(baseline.bytes.readUInt16LE(offset)+256)&65535);fixups.push({offset,kind,class:cls});}}
 fixups.sort((a,b)=>a.offset-b.offset);for(let i=0;i<fixups.length;i++){const f=fixups[i];assert.ok(f.offset>=0&&f.offset+1<baseline.bytes.length);if(i)assert.ok(f.offset>fixups[i-1].offset+1,'disjoint words');const value=baseline.bytes.readUInt16LE(f.offset),length=f.class===group?baseline.bytes.length:f.class==='wide'?147:f.class==='work'?128:1;assert.ok(value>=canon[f.class]&&value<canon[f.class]+length,'reference in its declared class');}
 const apply=bases=>{const b=Buffer.from(baseline.bytes);for(const f of fixups)b.writeUInt16LE((b.readUInt16LE(f.offset)+bases[f.class]-canon[f.class])&65535,f.offset);return b;};
 const trials=[{wide:0x733,formatter:0x13f7,work:0x64c5,quantity:0xa7},{wide:0x4b29,formatter:0x85e1,work:0xa02b,quantity:0xb3},{wide:0x301,formatter:0x9e3,work:0x50f9,quantity:0x43}];const validations=[];
 for(const bases of trials){const native=build(group,bases);assert.deepEqual(apply(bases),native.bytes,'complete native byte identity '+group);assert.deepEqual(native.exports,baseline.exports);validations.push({bases,sha256:sha(native.bytes),fixtureSha256:native.fixtureSha256});}
 groups.push({name:group,canonicalBase:canon[group],bytes:baseline.bytes.length,sha256:sha(baseline.bytes),exports:baseline.exports,classes:kinds,fixups,fixupBytes:encodeFixups(fixups,baseline.bytes.length,kinds.length).length,validations,canonicalBytesHex:baseline.bytes.toString('hex')});}
const text=numericBindingInclude(groups);
const payloadSha256=sha(Buffer.from(text));writeFileSync(out,text);writeFileSync(report,JSON.stringify({pins:h.pins,sourceHashes,fixupEncoding:'class2-gap6 with zero terminator and40h absolute u16/class escape',canonicalBindings:canon,nativeBuilds,groups,payloadSha256,scope:'Native TAS differential sparse ABS16 metadata for selective wide/formatter groups; complete independent-origin byte identity, not native emitter or BASIC integration qualification'},null,2)+'\n');console.log(JSON.stringify({nativeBuilds,groups:groups.map(g=>({name:g.name,bytes:g.bytes,fixups:g.fixups.length,fixupBytes:g.fixupBytes})),result:'pass'}));
