// Source/declaration/reference-class drift controls, no native execution.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {verifyNumericMetadata} from '../tools/numeric-provenance.mjs';
import {numericBindingInclude} from '../tools/numeric-binding-format.mjs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url)),manifest=JSON.parse(read('test/numeric-binding.json')),text=read('src/generated/numfix.inc').toString(),sources=Object.fromEntries(Object.keys(manifest.sourceHashes).map(p=>[p,read(p)])),hash=s=>createHash('sha256').update(s).digest('hex');
assert.equal(verifyNumericMetadata(text,sources,manifest,manifest.pins),true);let controls=0;
function reject(change,repack=true){const m=structuredClone(manifest);change(m);const t=repack?numericBindingInclude(m.groups):text;if(repack)m.payloadSha256=hash(t);assert.throws(()=>verifyNumericMetadata(t,sources,m,m.pins));controls++;}
reject(m=>{const f=m.groups[1].fixups.find(f=>f.kind===2);f.kind=3;});
reject(m=>{const f=m.groups[1].fixups.find(f=>f.kind===2);f.kind=3;f.class='quantity';});
reject(m=>m.groups[1].classes.reverse());
reject(m=>m.groups[1].bytes++);
reject(m=>m.groups[1].canonicalBytesHex=m.groups[1].canonicalBytesHex.replace(/^../,'00'));
reject(m=>m.sourceHashes['src/runtime/f32/f32fmt.asm']='stale');
reject(m=>m.nativeBuilds=0);
assert.throws(()=>verifyNumericMetadata(text.replace('NF_FIX:','NF_BAD:'),sources,manifest,manifest.pins));controls++;
console.log(JSON.stringify({check:'native-numeric-provenance-drift',negativeControls:controls,result:'pass',nativeExecutions:0}));
