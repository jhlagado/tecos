import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {verifyArithmeticMetadata,arithmeticBindingInclude,boundArithmeticGroup} from '../tools/arithmetic-binding-format.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex');
const base=JSON.parse(readFileSync(new URL('./arithmetic-binding.json',import.meta.url))),text=readFileSync(new URL('../src/generated/arfix.inc',import.meta.url),'utf8'),sourceManifest=JSON.parse(readFileSync(new URL('./f32-source.json',import.meta.url))),sources=Object.fromEntries(Object.keys(base.sourceHashes).map(p=>[p,readFileSync(new URL('../'+p,import.meta.url))]));
assert.equal(verifyArithmeticMetadata(text,sources,base,base.pins,sourceManifest),true);
let rejected=0;
function reject(edit,{rebuild=false,sourceEdit,includeEdit}={}){const m=structuredClone(base),s={...sources};edit(m);sourceEdit?.(s);let t=text;if(rebuild){t=arithmeticBindingInclude(m.groups);m.payloadSha256=sha(Buffer.from(t));}if(includeEdit)t=includeEdit(t);assert.throws(()=>verifyArithmeticMetadata(t,s,m,base.pins,sourceManifest));rejected++;}
reject(m=>m.pins.tecOS='0'.repeat(40));

reject(m=>m.sourceManifestSha256='0'.repeat(64));
reject(m=>delete m.sourceHashes['src/runtime/f32/f32load.asm']);
reject(()=>{},{sourceEdit:s=>s['src/runtime/f32/f32load.asm']=Buffer.from('changed')});
reject(()=>{},{includeEdit:t=>t.replace('$18,$00','$19,$00')});
reject(m=>m.groups[2].fixups[0].kind=0,{rebuild:true});
reject(m=>m.groups[2].fixups[0].class='core');
reject(m=>m.groups[0].exports.F32CAN=8,{rebuild:true});
reject(m=>{const g=m.groups[2],b=Buffer.from(g.canonicalBytesHex,'hex');b.writeUInt16LE(0x5fff,g.fixups[0].offset);g.canonicalBytesHex=b.toString('hex');g.sha256=sha(b);});
reject(m=>{const g=m.groups[0],b=Buffer.from(g.canonicalBytesHex,'hex');b[0]^=1;g.canonicalBytesHex=b.toString('hex');g.sha256=sha(b);});
reject(m=>m.groups[1].validations.pop());
reject(m=>m.coreWorkspaceBytes=0);
reject(m=>m.groups[0].validations[1]=structuredClone(m.groups[0].validations[0]));
reject(m=>{const g=m.groups[0],v=g.validations[0];v.bases.loader++;v.sha256=sha(boundArithmeticGroup(g,v.bases,m));});
reject(m=>delete m.groups[0].validations[0].bases.binary);
reject(m=>delete m.groups[0].validations[0].fixtureSha256);
reject(m=>m.groups[0].validations[0].fixtureSha256='not-a-hash');
const overlap=structuredClone(base.groups);overlap[2].fixups[1].offset=overlap[2].fixups[0].offset;assert.throws(()=>arithmeticBindingInclude(overlap));rejected++;
console.log(JSON.stringify({check:'arithmetic-native-binding-admission',positive:true,rejectedControls:rejected}));
