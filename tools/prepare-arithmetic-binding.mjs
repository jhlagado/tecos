// Native-TAS differential binding for compact arithmetic dependency groups.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {encodeFixups,decodeFixups} from './numeric-binding-format.mjs';
import {arithmeticBindingInclude,arithmeticTrials} from './arithmetic-binding-format.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
const [root,packet,out,report]=process.argv.slice(2);
await checkAssemblyStyle(root);
const h=await createHarness(root,packet),includes={},sourceHashes={};
const modules=['f037','f038','f039','f03a','f03b','f03c','f03d'];
for(const n of [...modules,'f32load','f32una','f32oper']){const p='src/runtime/f32/'+n+'.asm',s=readFileSync(new URL('../'+p,import.meta.url),'utf8');includes[n.toUpperCase()+'.ASM']=s;sourceHashes[p]=sha(Buffer.from(s));}
const canon={loader:0x400,unary:0x500,core:0x1000,binary:0x1400,work:0x6000,quantity:0x70,division:0x80,overflow:0x90};
const schemas={loader:{bytes:34,classes:['quantity'],names:['F32LOAD','F32CAN'],prefix:'AL',body:'%include "F32LOAD.ASM"\n'},unary:{bytes:65,classes:['loader','quantity'],names:['F32UNA'],prefix:'AU',body:'%include "F32UNA.ASM"\n'},core:{bytes:646,classes:['core','work','division','overflow'],names:['FP_UNPK','FP_SHR','FP_PACK','FADD','FSUB','FMUL','FDIV'],prefix:'AC',body:modules.map(n=>`%include "${n.toUpperCase()}.ASM"\n`).join('')},binary:{bytes:75,classes:['loader','core','quantity'],names:['F32BIN'],prefix:'AB',body:'%include "F32OPER.ASM"\n'}};
const exports={},groups=[];let nativeBuilds=0;
function build(group,bases){const g=schemas[group],equ={GBASE:bases[group],TRAP_IQ:bases.quantity,TRAP_DIV:bases.division,TRAP_FOV:bases.overflow,FP_VAR:bases.work};
 if(group==='unary'||group==='binary')for(const n of schemas.loader.names)equ[n]=bases.loader+exports[n];
 if(group==='binary')for(const n of ['FADD','FSUB','FMUL','FDIV'])equ[n]=bases.core+exports[n];
 const bindings=Object.entries(equ).map(([n,v])=>`${n} EQU $${v.toString(16)}`).join('\n')+'\n';
 const source='%include "ABADDR.INC"\n  ORG $0100\n  DS GBASE-$0100\nABSTART:\n'+g.body+'\nABEND:\n  DB "ARBD"\n  DW ABSTART,ABEND,'+g.names.join(',')+'\n';
 const r=h.assemble(source,'AR'+g.prefix,{...includes,'ABADDR.INC':bindings});nativeBuilds++;const all=Buffer.from(r.bytes),tag=all.lastIndexOf('ARBD');assert.ok(tag>=0);const word=i=>all.readUInt16LE(tag+4+i*2);assert.equal(word(0),bases[group]);assert.equal(word(1),tag+256);assert.ok(all.subarray(0,bases[group]-256).every(x=>x===0));
 return{bytes:all.subarray(bases[group]-256,tag),exports:Object.fromEntries(g.names.map((n,i)=>[n,word(i+2)-bases[group]])),fixtureSha256:sha(all)};}
const trials=arithmeticTrials;
for(const [name,g]of Object.entries(schemas)){const baseline=build(name,canon),repeat=build(name,canon);assert.deepEqual(baseline.bytes,repeat.bytes);assert.deepEqual(baseline.exports,repeat.exports);assert.equal(baseline.bytes.length,g.bytes);Object.assign(exports,baseline.exports);const fixups=[];
 for(let kind=0;kind<g.classes.length;kind++){const cls=g.classes[kind],variant=build(name,{...canon,[cls]:canon[cls]+256});assert.equal(variant.bytes.length,g.bytes);for(let i=0;i<g.bytes;i++)if(variant.bytes[i]!==baseline.bytes[i]){assert.ok(i>0);const offset=i-1;assert.equal(variant.bytes.readUInt16LE(offset),(baseline.bytes.readUInt16LE(offset)+256)&65535);fixups.push({offset,kind,class:cls});}}
 fixups.sort((a,b)=>a.offset-b.offset);for(let i=0;i<fixups.length;i++){const f=fixups[i],extent=schemas[f.class]?.bytes??(f.class==='work'?24:1),value=baseline.bytes.readUInt16LE(f.offset);if(i)assert.ok(f.offset>fixups[i-1].offset+1,'disjoint words');assert.ok(value>=canon[f.class]&&value<canon[f.class]+extent,'word in bound address class');}
 const validations=[];for(const bases of trials){const native=build(name,bases),bound=Buffer.from(baseline.bytes);for(const f of fixups)bound.writeUInt16LE((bound.readUInt16LE(f.offset)+bases[f.class]-canon[f.class])&65535,f.offset);assert.deepEqual(bound,native.bytes,'complete independent native-origin identity '+name);assert.deepEqual(native.exports,baseline.exports);validations.push({bases,sha256:sha(native.bytes),fixtureSha256:native.fixtureSha256});}
 const packed=encodeFixups(fixups,g.bytes,g.classes.length);assert.deepEqual(decodeFixups(packed,g.bytes,g.classes.length),fixups.map(({offset,kind})=>({offset,kind})));
 groups.push({name,prefix:g.prefix,canonicalBase:canon[name],bytes:g.bytes,classes:g.classes,exports:baseline.exports,sha256:sha(baseline.bytes),canonicalBytesHex:baseline.bytes.toString('hex'),fixups,fixupBytes:packed.length,validations});}
const text=arithmeticBindingInclude(groups);
const payloadSha256=sha(Buffer.from(text));writeFileSync(out,text);const sourceManifest=readFileSync(new URL('../test/f32-source.json',import.meta.url));writeFileSync(report,JSON.stringify({pins:h.pins,veaCommit:JSON.parse(sourceManifest).veaCommit,sourceManifestSha256:sha(sourceManifest),sourceHashes,canonicalBindings:canon,nativeBuilds,groups,payloadSha256,coreWorkspaceBytes:24,profiles:{unaryCodeBytes:99,binaryCodeBytes:755,binaryPlusUnaryCodeBytes:820,fullPriorCoreCodeBytes:851,unusedCoreCodeBytesOmitted:205},scope:'Native TAS-derived sparse binding and complete byte identity at three independent origin/binding layouts. No native compiler emitter or BASIC expression integration claim.'},null,2)+'\n');console.log(JSON.stringify({result:'pass',nativeBuilds,groups:groups.map(g=>({name:g.name,bytes:g.bytes,fixupBytes:g.fixupBytes})),coreWorkspaceBytes:24}));
