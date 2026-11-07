// Independent native TAS origins identify every selected INT address word.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {encodeFixups} from './numeric-binding-format.mjs';
import {floorCanonical,floorTrials,floorSources,floorBindingInclude,verifyFloorMetadata} from './floor-binding-format.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
const [root,packet,out,report]=process.argv.slice(2);await checkAssemblyStyle(root);
const h=await createHarness(root,packet),includes={},sources={},sourceHashes={};
for(const p of floorSources){const b=readFileSync(new URL('../'+p,import.meta.url));sources[p]=b;sourceHashes[p]=sha(b);includes[p.split('/').at(-1).toUpperCase()]=b.toString();}
let nativeBuilds=0;
function build(bases){const source=`  ORG $0100\nTRAP_IQ EQU $${bases.quantity.toString(16)}\n  DS $${bases.floor.toString(16)}-$0100\n%include "F32FLOOR.ASM"\n  DB "IFBD"\n  DW F32FLO,FLCALC,FLSTORE,FLOREND\n`,r=h.assemble(source,'IFBIND',includes),all=Buffer.from(r.bytes),tag=all.lastIndexOf('IFBD');nativeBuilds++;assert.ok(tag>=0);const addresses=Array.from({length:4},(_,i)=>all.readUInt16LE(tag+4+i*2));assert.equal(addresses[0],bases.floor);assert.equal(addresses[3],tag+256);return{bytes:all.subarray(bases.floor-256,tag),exports:Object.fromEntries(['F32FLO','FLCALC','FLSTORE'].map((n,i)=>[n,addresses[i]-bases.floor])),fixtureSha256:sha(all)};}
const baseline=build(floorCanonical),repeat=build(floorCanonical);assert.deepEqual(baseline,repeat);assert.equal(baseline.bytes.length,121);const classes=['floor','quantity'],fixups=[];
for(const [kind,cls]of classes.entries()){const other=build({...floorCanonical,[cls]:floorCanonical[cls]+256});assert.equal(other.bytes.length,121);for(let i=0;i<121;i++)if(other.bytes[i]!==baseline.bytes[i]){assert.ok(i>0);const offset=i-1;assert.equal(other.bytes.readUInt16LE(offset),(baseline.bytes.readUInt16LE(offset)+256)&65535);fixups.push({offset,kind,class:cls});}}
fixups.sort((a,b)=>a.offset-b.offset);const validations=[];
for(const bases of floorTrials){const native=build(bases),bound=Buffer.from(baseline.bytes);for(const f of fixups)bound.writeUInt16LE((bound.readUInt16LE(f.offset)+bases[f.class]-floorCanonical[f.class])&65535,f.offset);assert.deepEqual(bound,native.bytes);assert.deepEqual(native.exports,baseline.exports);validations.push({bases,sha256:sha(native.bytes),fixtureSha256:native.fixtureSha256});}
const group={bytes:121,classes,exports:baseline.exports,canonicalBytesHex:baseline.bytes.toString('hex'),sha256:sha(baseline.bytes),fixups,fixupBytes:encodeFixups(fixups,121,2).length,validations},text=floorBindingInclude(group),manifest={pins:h.pins,sourceHashes,canonicalBindings:floorCanonical,nativeBuilds,group,payloadSha256:sha(Buffer.from(text)),workspaceBytes:0,scope:'Native TAS 121-byte floor-only closure, complete byte identity at three independent origins; not BASIC compilation'};
verifyFloorMetadata(text,sources,manifest,h.pins);writeFileSync(out,text);writeFileSync(report,JSON.stringify(manifest,null,2)+'\n');console.log(JSON.stringify({nativeBuilds,bytes:121,fixupBytes:group.fixupBytes,workspaceBytes:0}));
