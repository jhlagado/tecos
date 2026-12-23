// Native INT output retained for binding, flags and zero-root drift checks.
// Postfix layout (BZ-25); no new emulator execution.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {verifyGeneratedExpression} from '../tools/expression-artifact.mjs';
import {decodeImage,templates} from '../tools/postfix-image.mjs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url)),f=JSON.parse(read('test/int-output.json')),numeric=JSON.parse(read('test/numeric-binding.json')),arithmetic=JSON.parse(read('test/arithmetic-binding.json')),floor=JSON.parse(read('test/floor-binding.json'));
const bytes=Buffer.from(f.fileHex,'hex'),hash=b=>createHash('sha256').update(b).digest('hex');
const verify=(b=bytes,selectors=f.selectors)=>verifyGeneratedExpression(b,decodeImage(b),numeric,arithmetic,selectors,floor);
const entryWord=b=>decodeImage(b).consoleDelta+templates.console.RTENTRY;
assert.equal(hash(read(process.argv[2]??'oracle/BAZC.COM')),f.compilerSha256);assert.equal(hash(bytes),f.generatedSha256);assert.equal(f.generatedSha256,f.executedSha256);assert.equal(f.compilerAbsent,true);assert.equal(f.sourceAbsent,true);assert.deepEqual(verify(),f.expectedProof);
let controls=0;const a=f.expectedProof.addresses;
for(const address of [a.floor,a.floor+2,a.floor+6,a.floor+23,a.floor+109,a.floor+120,a.arena,a.app+4,a.user+1]){const bad=Buffer.from(bytes);bad[address-256]^=1;assert.throws(()=>verify(bad));controls++;}
for(const mathFlags of [0,8,16,6]){assert.throws(()=>verify(bytes,{...f.selectors,mathFlags}));controls++;}
assert.throws(()=>verify(bytes,{...f.selectors,depth:2}));controls++;
{const bad=Buffer.from(bytes);bad[entryWord(bytes)]^=1;assert.throws(()=>verify(bad));controls++;}
assert.throws(()=>verifyGeneratedExpression(bytes,decodeImage(bytes),numeric,arithmetic,f.selectors));controls++;
console.log(JSON.stringify({check:'persisted-native-INT-postfix',negativeControls:controls,result:'pass',newNativeExecutions:0}));
