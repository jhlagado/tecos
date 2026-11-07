// Native INT output retained for binding, flags and zero-root drift checks.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {verifyGeneratedExpression} from '../tools/expression-artifact.mjs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url)),f=JSON.parse(read('test/int-output.json')),numeric=JSON.parse(read('test/numeric-binding.json')),arithmetic=JSON.parse(read('test/arithmetic-binding.json')),floor=JSON.parse(read('test/floor-binding.json'));
const bytes=Buffer.from(f.fileHex,'hex'),hash=b=>createHash('sha256').update(b).digest('hex');
const verify=(b=bytes,selectors=f.selectors,entry=f.entry)=>verifyGeneratedExpression(b,entry,f.control,f.templateAddresses,numeric,arithmetic,selectors,floor);
assert.equal(hash(read(process.argv[2]??'dist/BAZA.COM')),f.compilerSha256);assert.equal(hash(bytes),f.generatedSha256);assert.equal(f.generatedSha256,f.executedSha256);assert.equal(f.compilerAbsent,true);assert.equal(f.sourceAbsent,true);assert.deepEqual(verify(),f.expectedProof);
let controls=0;const a=f.expectedProof.addresses;
for(const address of [a.floor,a.floor+2,a.floor+6,a.floor+23,a.floor+109,a.floor+120,a.arena,a.app+4]){const bad=Buffer.from(bytes);bad[address-256]^=1;assert.throws(()=>verify(bad));controls++;}
for(const mathFlags of [0,8,16,6]){assert.throws(()=>verify(bytes,{...f.selectors,mathFlags}));controls++;}
assert.throws(()=>verify(bytes,{...f.selectors,depth:2}));controls++;
assert.throws(()=>verify(bytes,f.selectors,f.entry+1));controls++;
assert.throws(()=>verifyGeneratedExpression(bytes,f.entry,f.control,f.templateAddresses,numeric,arithmetic,f.selectors));controls++;
console.log(JSON.stringify({check:'persisted-native-INT-prefix',negativeControls:controls,result:'pass',newNativeExecutions:0}));
