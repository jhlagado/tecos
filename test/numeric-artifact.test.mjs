// Drift controls on retained native output; no new emulator execution.
// Postfix layout (BZ-25).
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {verifyGeneratedNumeric} from '../tools/numeric-provenance.mjs';
import {decodeImage,templates} from '../tools/postfix-image.mjs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url)),f=JSON.parse(read('test/numeric-output.json')),m=JSON.parse(read('test/numeric-binding.json')),bytes=Buffer.from(f.fileHex,'hex'),hash=b=>createHash('sha256').update(b).digest('hex'),verify=b=>verifyGeneratedNumeric(b,decodeImage(b),m);
assert.equal(hash(read('oracle/BAZC.COM')),f.compilerSha256);assert.equal(hash(bytes),f.generatedSha256);assert.equal(f.generatedSha256,f.executedSha256);assert.equal(f.compilerAbsent,true);assert.equal(f.sourceAbsent,true);assert.deepEqual(verify(bytes),f.expectedProof);
let controls=0;for(const address of [f.expectedProof.addresses.work,f.expectedProof.addresses.work+127,f.expectedProof.addresses.wide,f.expectedProof.addresses.formatter,f.expectedProof.addresses.quantity+1,f.expectedProof.addresses.quantity+4]){const bad=Buffer.from(bytes);bad[address-256]^=1;assert.throws(()=>verify(bad));controls++;}
{const bad=Buffer.from(bytes);bad[decodeImage(bytes).consoleDelta+templates.console.RTENTRY]^=1;assert.throws(()=>verify(bad));controls++;}
console.log(JSON.stringify({check:'persisted-native-numeric-artifact',negativeControls:controls,result:'pass',newNativeExecutions:0}));
