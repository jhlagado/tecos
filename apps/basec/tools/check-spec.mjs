import {readFileSync,existsSync} from 'node:fs';
import {digest,validateControlOracles,validateNativeCorpus} from './corpus-evidence.mjs';
import {fileURLToPath} from 'node:url';
import {resolve} from 'node:path';
const canonical=JSON.parse(readFileSync(new URL('../test/token-spellings.json',import.meta.url)));
export function validate(matrix,cases){
 const errors=[];const ids=new Set();const byId=new Map();
 for(const c of cases){if(ids.has(c.id))errors.push('duplicate case '+c.id);ids.add(c.id);byId.set(c.id,c);if(!/^\d+ /.test(c.source)||!c.expected||c.status!=='unexecuted'||!c.assert||!['compile','runtime','qualification'].includes(c.assert.phase))errors.push('invalid/unjustified result '+c.id);}
 const codes=matrix.map(r=>r.code);const wanted=[...Array(76)].map((_,i)=>(i+128).toString(16).toUpperCase()).concat('FF');
 if(codes.length!==wanted.length||new Set(codes).size!==wanted.length||wanted.some(c=>!codes.includes(c)))errors.push('token coverage');
 for(const r of matrix){if(!r.referenceBehaviour||!r.proposedBazaBehaviour||!r.compatibilityClassification||!r.implementationImplications||!Array.isArray(r.unresolvedDecisions))errors.push('incomplete feature record '+r.code);if(canonical[r.code]!==r.token)errors.push('wrong token spelling '+r.code);if(!['supported-proposal','unsupported-platform','unsupported-interactive','unsupported-input-format'].includes(r.status)||!r.reference||!r.contract)errors.push('missing contract '+r.code);for(const kind of ['positive','negative','boundary']){const c=byId.get('T'+r.code+'-'+kind);if(!c||!r.cases.includes(c.id)||c.token!==r.token||c.kind!==kind)errors.push('missing/wrong case '+r.code+' '+kind);}}
 return errors;
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
 const root=fileURLToPath(new URL('../',import.meta.url));
 const matrix=JSON.parse(readFileSync(resolve(root,'test/matrix.json')));const cases=JSON.parse(readFileSync(resolve(root,'test/cases.json')));
 const errors=validate(matrix,cases);
 for(const f of ['language','runtime','architecture','platform','qualification','compatibility'])if(!readFileSync(resolve(root,'docs/'+f+'.md'),'utf8').trim())errors.push('empty '+f);
 let oracleQualified=0,execution={attempted:0,runtimeExecutions:0,passed:0,blockedUnimplemented:0};
 const oraclePath=resolve(root,'test/oracles-control.json'),evidencePath=resolve(root,'test/native-control-evidence.json');
 try{if(existsSync(oraclePath)){const manifest=JSON.parse(readFileSync(oraclePath));oracleQualified=validateControlOracles(manifest,cases).qualifiedOracles;if(existsSync(evidencePath))execution=validateNativeCorpus(JSON.parse(readFileSync(evidencePath)),manifest,cases,digest(readFileSync(resolve(root,'oracle/BAZC.COM'))));}else if(existsSync(evidencePath))errors.push('native corpus evidence has no qualified oracles');}catch(error){errors.push('invalid corpus evidence: '+error.message);}
 if(errors.length){console.error(errors.join('\n'));process.exitCode=1;}else console.log(JSON.stringify({check:'spec-structure-and-stored-evidence',tokens:matrix.length,cases:cases.length,legacyQualificationPhaseCases:cases.filter(c=>c.assert.phase==='qualification').length,oracleQualified,activeOracleUnqualified:233-oracleQualified,inventoryCasesAttempted:execution.attempted,inventoryNativeCasesExecuted:execution.runtimeExecutions,inventoryNativeCasesPassed:execution.passed,inventoryCasesBlocked:execution.blockedUnimplemented,activeInventory:execution.activeInventory??233,scope:'Frozen definitions unchanged; validated stored native control evidence only, not a fresh emulator execution or full compatibility claim',result:'pass'}));
}
