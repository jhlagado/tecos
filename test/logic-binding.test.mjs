// The logic manifest must match its sources, and a changed source must be
// refused rather than silently packaged.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {verifyLogicSources,logicSources} from '../tools/logic-provenance.mjs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url));
const manifest=JSON.parse(read('test/logic-binding.json'));
const ok=verifyLogicSources(manifest,read);
let rejected=0;
for(const p of logicSources){
 const edited=q=>q===p?Buffer.concat([read(q),Buffer.from('; unbuilt edit\n')]):read(q);
 assert.throws(()=>verifyLogicSources(manifest,edited),/is current for/);rejected++;
}
const flipped=q=>q==='src/runtime/arrays.asm'?Buffer.from(read(q).toString().replace('jp nz,ARIQ','jp z,ARIQ')):read(q);
assert.throws(()=>verifyLogicSources(manifest,flipped),/is current for src\/runtime\/arrays.asm/);rejected++;
const missing={...manifest,sourceHashes:{...manifest.sourceHashes}};delete missing.sourceHashes['src/runtime/fornext.asm'];
assert.throws(()=>verifyLogicSources(missing,read),/names every contributing source/);rejected++;
console.log(JSON.stringify({check:'logic-manifest-provenance',sources:ok.sources,negativeControls:rejected,result:'pass'}));
