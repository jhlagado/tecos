// Requalify a fixed subset against pinned, already observed historical facts.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {fileURLToPath} from 'node:url';
import {resolve} from 'node:path';
import {historicalPin,qualifiedCoreCases,digest,assertionDigest,projectedTarget,validateControlOracles} from './corpus-evidence.mjs';

export function qualifyControlOracles(auditBytes,inputBytes,cases) {
 const audit=JSON.parse(auditBytes),inputs=JSON.parse(inputBytes);
 assert.equal(inputs.reference,historicalPin.repository);
 assert.equal(inputs.commit,historicalPin.commit);
 assert.equal(inputs.executableSha256,historicalPin.binarySha256);
 const rows=qualifiedCoreCases(cases).map(c=>{
  const facts=audit.filter(r=>r.id===c.id);
  assert.equal(facts.length,1);
  const r=facts[0];
  assert.equal(r.source,c.source);
  assert.deepEqual(r.expected,c.assert);
  assert.equal(r.match,true);
  assert.equal(r.timeout,undefined);
  assert.equal(r.exitCode,0,'historical process must complete successfully');
  return {id:c.id,sourceSha256:digest(Buffer.from(c.source)),assertionSha256:assertionDigest(c.assert),referenceStdoutHex:r.stdoutHex,target:projectedTarget(c,r.stdoutHex)};
 });
 const result={kind:'qualified-control-corpus-oracles',reference:historicalPin,decision:'BZ-14',auditSha256:digest(auditBytes),historicalInputsSha256:digest(inputBytes),rows,scope:'49 unchanged approved case definitions (24 control/assignment,16 arithmetic/grammar and9 SGN/INT/ABS witnesses); historical observations plus explicit selected console/error/f32 profile mapping. Oracle qualification is not native execution.'};
 validateControlOracles(result,cases);
 return result;
}

if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)) {
 const [auditPath,inputsPath,out]=process.argv.slice(2);
 const cases=JSON.parse(readFileSync(new URL('../test/cases.json',import.meta.url)));
 const result=qualifyControlOracles(readFileSync(auditPath),readFileSync(inputsPath),cases);
 writeFileSync(out,JSON.stringify(result,null,2)+'\n');
 console.log(JSON.stringify({qualifiedOracles:result.rows.length,nativeBazaExecutions:0}));
}
