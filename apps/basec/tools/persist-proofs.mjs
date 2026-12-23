// Persist the three native proof programs that npm test re-verifies without
// an emulator. Each comes from a qualification report row and the program
// file the same run wrote to build/. The expected proof is recomputed from
// the program bytes by the same verifiers the native run used.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {decodeImage} from './postfix-image.mjs';
import {verifyGeneratedNumeric} from './numeric-provenance.mjs';
import {verifyGeneratedExpression} from './expression-artifact.mjs';

const [reportPath,compilerPath]=process.argv.slice(2);
assert.ok(reportPath&&compilerPath,'usage: persist-proofs.mjs NATIVE_REPORT BAZC.COM');
const sha=b=>createHash('sha256').update(b).digest('hex'),rel=p=>new URL('../'+p,import.meta.url);
const report=JSON.parse(readFileSync(reportPath)),compiler=sha(readFileSync(compilerPath));
assert.equal(report.compilerSha256,compiler,'report names this compiler');
const json=p=>JSON.parse(readFileSync(rel(p))),numeric=json('test/numeric-binding.json'),arithmetic=json('test/arithmetic-binding.json'),floor=json('test/floor-binding.json'),logic=json('test/logic-binding.json');

function persist(id,file,out,proof){
 const row=report.rows.find(r=>r.id===id);assert.ok(row,'report row '+id);
 const bytes=readFileSync(rel('build/'+file));
 assert.equal(sha(bytes),row.generatedSha256,id+' program is the run\'s output');
 assert.equal(row.generatedSha256,row.executedSha256);assert.ok(row.compilerAbsent&&row.sourceAbsent);
 const L=decodeImage(bytes),selectors={display:row.numericSelected,mathFlags:row.mathFlags,depth:row.expressionDepth,...(row.expressionArtifactProof?.selectedGroups?.includes('wrd')?{wrds:true}:{})};
 const record={source:row.source,sourceFileSha256:row.sourceFileSha256,generatedSha256:row.generatedSha256,executedSha256:row.executedSha256,compilerAbsent:true,sourceAbsent:true,compilerSha256:compiler,selectors,layout:{consoleDelta:L.consoleDelta,transferDelta:L.transferDelta,applicationEnd:L.applicationEnd,entry:L.entry,numericBase:L.numericBase},expectedProof:proof(bytes,L,selectors),fileHex:bytes.toString('hex'),logicalBytes:row.logicalImageBytes,fileBytes:bytes.length,scope:'Postfix layout (BZ-25); persisted native output for drift checks, not new execution'};
 writeFileSync(rel('test/'+out),JSON.stringify(record,null,2)+'\n');
 console.log(JSON.stringify({id,out,bytes:bytes.length}));
}
persist('numeric-literal','NUMERIC-PROOF.COM','numeric-output.json',(b,L)=>verifyGeneratedNumeric(b,L,numeric));
persist('numeric-expr-precedence','EXPRESSION-PROOF.COM','expression-output.json',(b,L,s)=>verifyGeneratedExpression(b,L,numeric,arithmetic,s,floor,logic));
persist('numeric-expr-int-floor-negative','INT-PROOF.COM','int-output.json',(b,L,s)=>verifyGeneratedExpression(b,L,numeric,arithmetic,s,floor,logic));
