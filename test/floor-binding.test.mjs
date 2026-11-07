// Stored native floor-binding provenance and malformed-metadata controls.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {verifyFloorMetadata,floorBindingInclude,boundFloor} from '../tools/floor-binding-format.mjs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url));
const m=JSON.parse(read('test/floor-binding.json')),text=read('src/generated/ifbase.inc').toString(),sources=Object.fromEntries(Object.keys(m.sourceHashes).map(p=>[p,read(p)]));
const sha=b=>createHash('sha256').update(b).digest('hex');
assert.equal(verifyFloorMetadata(text,sources,m,m.pins),true);
let rejected=0;
function reject(edit,options={}){const bad=structuredClone(m),s={...sources};edit(bad);options.sources?.(s);let t=options.text??text;assert.throws(()=>{if(options.rebuild){t=floorBindingInclude(bad.group);bad.payloadSha256=sha(Buffer.from(t));}verifyFloorMetadata(t,s,bad,m.pins);});rejected++;}
reject(x=>x.pins.tecOS='0'.repeat(40));
reject(x=>x.nativeBuilds--);
reject(x=>delete x.sourceHashes['src/runtime/f32/floorent.asm']);
reject(()=>{},{sources:s=>s['src/runtime/f32/floorops.asm']=Buffer.from('changed')});
reject(()=>{},{text:text+'; drift\n'});
reject(x=>x.payloadSha256='0'.repeat(64));
reject(x=>x.group.exports.FLCALC++);
reject(x=>x.group.fixups[0].class='quantity');
reject(x=>x.group.fixups[0].kind=1,{rebuild:true});
reject(x=>x.group.fixups[1].offset=x.group.fixups[0].offset,{rebuild:true});
reject(x=>x.group.canonicalBytesHex='00');
reject(x=>x.group.fixupBytes++);
reject(x=>x.group.validations.pop());
reject(x=>x.group.validations[1]=structuredClone(x.group.validations[0]));
reject(x=>{const v=x.group.validations[0];v.bases.floor++;v.sha256=sha(boundFloor(x.group,v.bases,x));});
reject(x=>delete x.group.validations[0].fixtureSha256);
reject(x=>x.workspaceBytes=1);
console.log(JSON.stringify({check:'native-floor-binding-admission',negativeControls:rejected,result:'pass',nativeExecutions:0}));
