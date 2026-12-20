// Drift controls on persisted native expression output, not new execution.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {verifyGeneratedExpression} from '../tools/expression-artifact.mjs';
import {decodeImage,templates} from '../tools/postfix-image.mjs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url));
const f=JSON.parse(read('test/expression-output.json'));
const numeric=JSON.parse(read('test/numeric-binding.json'));
const arithmetic=JSON.parse(read('test/arithmetic-binding.json'));
const floor=JSON.parse(read('test/floor-binding.json')),logic=JSON.parse(read('test/logic-binding.json'));
const bytes=Buffer.from(f.fileHex,'hex');
const hash=b=>createHash('sha256').update(b).digest('hex');
const verify=(b=bytes,selectors=f.selectors)=>verifyGeneratedExpression(b,decodeImage(b),numeric,arithmetic,selectors,floor,logic);
assert.equal(hash(read('oracle/BAZC.COM')),f.compilerSha256);
// CP/M text records contain CRLF, EOF and EOF-filled record padding.
const source=Buffer.from(f.source.replace(/\r?\n/g,'\r\n')+'\x1a','latin1');
const sourceRecord=Buffer.alloc(Math.ceil(source.length/128)*128,26);
source.copy(sourceRecord);assert.equal(hash(sourceRecord),f.sourceFileSha256);
assert.equal(hash(bytes),f.generatedSha256);
assert.equal(f.generatedSha256,f.executedSha256);
assert.equal(f.compilerAbsent,true);assert.equal(f.sourceAbsent,true);
assert.deepEqual(verify(),f.expectedProof);
let controls=0;
const a=f.expectedProof.addresses;
for(const address of [a.quantity,a.division+1,a.overflow+4,a.loader,a.core,a.binary,a.work,a.work+23,a.arena,a.arena+14,a.app,a.app+4,a.user+1]){
 const bad=Buffer.from(bytes);bad[address-256]^=1;
 assert.throws(()=>verify(bad));controls++;
}
{const bad=Buffer.from(bytes);bad[decodeImage(bytes).consoleDelta+templates.console.RTENTRY]^=1;assert.throws(()=>verify(bad));controls++;}
for(const selectors of [{...f.selectors,depth:129},{...f.selectors,depth:2},{...f.selectors,mathFlags:4}]){
 assert.throws(()=>verify(bytes,selectors));controls++;
}
console.log(JSON.stringify({check:'persisted-native-expression-postfix',negativeControls:controls,result:'pass',newNativeExecutions:0,scope:'Postfix binding and startup only; application semantics require native execution receipts'}));
