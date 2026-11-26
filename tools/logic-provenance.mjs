// Provenance for test/logic-binding.json, the manifest build-rtl.mjs packs
// the comparison, conversion, Boolean, FOR, array, string, VAL and DATA
// modules from. Every source a module is assembled from, and every input
// its imports come from, is hashed into the manifest, and the build refuses
// a manifest whose sources have changed since it was made.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';

export const logicSources=[
 'src/runtime/f32/f32cmp.asm','src/runtime/f32/f32int.asm','src/runtime/f32/f32log.asm',
 'src/runtime/f32/decwide.asm','src/runtime/f32/decstate.asm','src/runtime/f32/decparse.asm','src/runtime/f32/decf32.asm',
 'src/runtime/intpub.asm','src/runtime/fornext.asm','src/runtime/arrays.asm','src/runtime/strings.asm','src/runtime/valtrap.asm','src/runtime/rtdata.asm','src/runtime/input.asm','src/runtime/fncall.asm','src/runtime/mathfn.asm','src/runtime/mathfn2.asm','src/runtime/rnd.asm','src/runtime/words.asm',
 'src/generated/runtime.inc','src/generated/goto.inc','src/generated/control.inc',
 'test/arithmetic-binding.json','test/floor-binding.json','test/numeric-binding.json'];
const sha=b=>createHash('sha256').update(b).digest('hex');

// read(path) returns the bytes of a repository-relative path.
export const logicSourceHashes=read=>Object.fromEntries(logicSources.map(p=>[p,sha(read(p))]));

export function verifyLogicSources(manifest,read){
 assert.deepEqual(Object.keys(manifest.sourceHashes).sort(),[...logicSources].sort(),'the logic manifest names every contributing source');
 for(const p of logicSources)assert.equal(sha(read(p)),manifest.sourceHashes[p],'test/logic-binding.json is current for '+p+': run tools/prepare-logic-binding.mjs');
 return {sources:logicSources.length};
}
