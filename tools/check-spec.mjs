import {readFileSync} from 'node:fs';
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
 if(errors.length){console.error(errors.join('\n'));process.exitCode=1;}else console.log(JSON.stringify({check:'spec-structure',tokens:matrix.length,cases:cases.length,oraclePending:cases.filter(c=>c.assert.phase==='qualification').length,oracleQualified:0,inventoryNativeCasesExecuted:0,scope:'260-case inventory only;separate BZ2 native slice evidence in Origo',result:'pass'}));
}
