import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {qualifyControlOracles} from '../tools/qualify-control-oracles.mjs';
import {historicalPin,digest,validateControlOracles,validateNativeCorpus} from '../tools/corpus-evidence.mjs';
const read=p=>readFileSync(new URL('../'+p,import.meta.url)),cases=JSON.parse(read('test/cases.json')),oracles=JSON.parse(read('test/oracles-control.json')),evidence=JSON.parse(read('test/native-control-evidence.json')),compilerSha=digest(read('dist/BAZA.COM'));
const validate=(r=evidence,o=oracles,c=cases)=>validateNativeCorpus(r,o,c,compilerSha),result=validate();assert.equal(result.qualifiedOracles,24);assert.equal(result.activeInventory,233);assert.equal(result.passed,22);assert.equal(result.blockedUnimplemented,2);
let controls=0;function reject(change){const r=structuredClone(evidence);change(r);assert.throws(()=>validate(r));controls++;}const passed=r=>r.rows.find(x=>x.corpusCaseId&&!x.blockedUnimplemented),blocked=r=>r.rows.find(x=>x.blockedUnimplemented);
reject(r=>passed(r).compiler.entries=0);
reject(r=>passed(r).compiler.loadedImageSha256='host-compiler');
reject(r=>passed(r).compilerCalls=[]);
reject(r=>passed(r).compiler.guardIntact=false);
reject(r=>passed(r).sourceFileHex='00');
reject(r=>passed(r).source='10 PRINT"SUBSTITUTE"\n');
reject(r=>passed(r).sourceAbsent=false);
reject(r=>passed(r).compilerAbsent=false);
reject(r=>passed(r).fresh.entries=0);
reject(r=>passed(r).fresh.faultInjected=true);
reject(r=>passed(r).fresh.loadedImageSha256='host-built');
reject(r=>passed(r).executedSha256='substitute');
reject(r=>passed(r).fresh.programOutput='wrong');
reject(r=>passed(r).fresh.exitCode=9);
reject(r=>passed(r).fresh.ownWritesOutside=[{address:0}]);
reject(r=>blocked(r).blockedUnimplemented=false);
reject(r=>blocked(r).outputAbsent=false);
reject(r=>{const a=r.rows.filter(x=>x.corpusCaseId);a[1].corpusCaseId=a[0].corpusCaseId;});
reject(r=>r.rows.splice(r.rows.findIndex(x=>x.corpusCaseId),1));
reject(r=>r.corpusQualification.passed=24);
reject(r=>r.pins.romSha256='BDOS-stub');
{const o=structuredClone(oracles);o.rows[0].target.stdoutHex='41';assert.throws(()=>validate(evidence,o));controls++;}
{const o=structuredClone(oracles);o.rows[0].sourceSha256='changed';assert.throws(()=>validate(evidence,o));controls++;}
{const c=structuredClone(cases);c[0].profile='prior-D1-fake-exclusion';assert.throws(()=>validateControlOracles(oracles,c));controls++;}
const historicalRows=oracles.rows.map(q=>{const c=cases.find(c=>c.id===q.id);return {id:c.id,source:c.source,expected:c.assert,match:true,exitCode:0,stdoutHex:q.referenceStdoutHex};});
const historicalInputs={reference:historicalPin.repository,commit:historicalPin.commit,executableSha256:historicalPin.binarySha256};
const qualify=rows=>qualifyControlOracles(Buffer.from(JSON.stringify(rows)),Buffer.from(JSON.stringify(historicalInputs)),cases);
assert.equal(qualify(historicalRows).rows.length,24);
for(const change of [r=>r[0].exitCode=42,r=>delete r[0].exitCode,r=>r[0].timeout=true,r=>r[0].match=false,r=>r[0].source='changed']){const rows=structuredClone(historicalRows);change(rows);assert.throws(()=>qualify(rows));controls++;}
console.log(JSON.stringify({check:'stored-native-control-corpus-evidence',qualifiedOracles:24,nativeCaseMatches:result.passed,blockedCases:result.blockedUnimplemented,negativeControls:controls,newNativeExecutions:0,scope:'Validates retained attested execution; npm test does not run emulator'}));
