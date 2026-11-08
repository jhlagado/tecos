// Inactive pure host-control runner. No compiler, emulator, Git or child API.
import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath, pathToFileURL} from 'node:url';
import {sha, need, canon, bytes64, prepareOracle, amendedPreservation,
  PreservationRejection, mutate, verifyUnifiedPatch} from './compare.mjs';

const began = process.hrtime.bigint(), here = path.dirname(fileURLToPath(import.meta.url));
const offer = JSON.parse(fs.readFileSync(path.join(here,'command.json'),'utf8'));
const work = offer.work;
const rows = [], results = [];
function deadline() { need(process.hrtime.bigint()-began < 105000000000n, 'judge deadline held'); }
function read(name, limit=524288) {
  const file=path.join(here,name), stat=fs.lstatSync(file);
  need(stat.isFile() && stat.size<=limit, 'bounded regular input: '+name);
  return fs.readFileSync(file);
}
function json(name, limit) { return JSON.parse(read(name,limit).toString('utf8')); }
function write(name, value, limit=524288) {
  deadline(); const file=path.join(work,name), bytes=Buffer.isBuffer(value)?value:Buffer.from(JSON.stringify(value,null,2)+'\n');
  need(bytes.length<=limit, 'output cap: '+name);
  const fd=fs.openSync(file,'wx',0o644);
  try { fs.writeFileSync(fd,bytes); fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
  rows.push({path:name,bytes:bytes.length,mode:'0o644',sha256:sha(bytes)});
  return rows.at(-1);
}
let journal;
function event(value) {
  const bytes=Buffer.from(JSON.stringify(value)+'\n'); need(bytes.length<=4096,'bounded event');
  fs.writeFileSync(journal,bytes); fs.fsyncSync(journal);
}
function verifyControls(controls, policy) {
  need(controls.runtimeAuthority===false && controls.noGenericExceptionCredit===true &&
    controls.positive.length===2 && controls.negative.length===321 &&
    controls.positive[0].id==='PASS-SELECTED' && controls.positive[1].id==='PASS-COMNAME', 'sealed 2/321 selection');
  const all=[...controls.positive,...controls.negative];
  need(new Set(all.map(c=>c.id)).size===323 && all.every(c=>/^[A-Z0-9-]+$/.test(c.id)),'unique finite IDs');
  const counts={};
  for(const c of controls.negative) { need(c.expected==='REJECT' && typeof c.expectedReason==='string' && !c.expectedReason.includes('ERROR'),'specific negative declaration'); const category=c.id.startsWith('SAVE-')?'SAVE':c.id.split('-')[0];counts[category]=(counts[category]??0)+1; }
  need(canon(counts)===canon({SAVE:1,SOURCE:24,RETIRED:4,ALIAS:4,FIXTURE:18,RAW:20,STORAGE:240,SCOPE:10}),'exact control families');
  const storage=controls.negative.filter(c=>c.id.startsWith('STORAGE-')).map(c=>c.mutation);
  need(storage.every(m=>m.kind==='raw-set' && m.value===policy.fixedStorage[m.name]+1) &&
    canon(storage.map(m=>m.name).sort())===canon(Object.keys(policy.fixedStorage).sort()),'each fixed value covered once');
  return all;
}

async function main() {
  need(process.argv.length===2 && /^[1-9][0-9]*$/.test(process.env.ORIGO_GUARD??''),'exact guarded no-argument invocation');
  need(!fs.existsSync(work),'fresh complete output tree'); fs.mkdirSync(work,{mode:0o755});
  for(const name of ['inputs','readings','reference']) fs.mkdirSync(path.join(work,name),{mode:0o755});
  journal=fs.openSync(path.join(work,'events.jsonl'),'wx',0o644);
  event({event:'BEGIN',selector:'ALL_323_EXACT_HOST_CONTROLS',nativeExecution:false});
  const baseline=json('reference/baseline.json'), selected=json('reference/selected.json'), policy=json('reference/policy.json');
  const oracle=prepareOracle(baseline,selected,policy), controls=json('controls.json'), alternate=json('reference/trim0-alternative.json');
  const selection=verifyControls(controls,policy);
  // Bind only the original pure reading. No t4-gates.mjs import or test module.
  const original=await import(pathToFileURL(path.join(here,'legacy/tools/qualread.mjs')).href);
  need(typeof original.preservationEdits==='function' && typeof original.approvedCommandFile==='function','original pure exports');
  const legacy={};
  for(const [name,stem] of [['editor-save.asm','save'],['editor-command.asm','command']]) {
    const old=read('reference/'+(stem==='save'?'origsave.asm':'origcmd.asm')).toString('utf8');
    const current=bytes64(selected.sources[name]).toString('utf8');
    const diff=read('reference/selected-'+stem+'.diff').toString('utf8');
    legacy[stem]={patch:verifyUnifiedPatch(old,current,diff),outsideOriginalScope:original.preservationEdits(name,diff,old,Buffer.from(current))};
  }
  // preservationEdits' current argument is bytes; its original argument is text.
  need(legacy.save.outsideOriginalScope.includes(controls.legacyScopeProof.expectedOriginalReadingOutsideIncludes), 'original revision3 must refuse exact SAVE scope');
  need(original.approvedCommandFile(bytes64(selected.sources['editor-command.asm']))===true && legacy.command.outsideOriginalScope.length===0,'unchanged exact COMNAME exception');
  legacy.countsAsAdditionalNegative=false; legacy.nativeOrGateCredit=false;
  write('legacy-scope-reading.json',legacy,32768);event({event:'LEGACY_SCOPE',saveRefused:true,commandExact:true});
  for(const name of ['baseline.json','selected.json','policy.json']) write('reference/'+name,read('reference/'+name));
  for(const control of selection) {
    deadline(); const input=control.mutation?mutate(selected,baseline,alternate,control.mutation):structuredClone(selected);
    const inputRow=write('inputs/'+control.id+'.json',input);
    let reading;
    try { reading=amendedPreservation(input,oracle); }
    catch(error) {
      if(!(error instanceof PreservationRejection)) throw error;
      reading={accepted:false,reason:error.code};
    }
    const positive=!control.mutation;
    const matches=positive?reading.accepted===true:reading.accepted===false && reading.reason===control.expectedReason;
    if(control.id==='PASS-COMNAME') need(original.approvedCommandFile(bytes64(input.sources['editor-command.asm'])) && legacy.command.outsideOriginalScope.length===0,'positive original command conjunction');
    const row={id:control.id,expected:control.expected,expectedReason:control.expectedReason??'EXACT_KD249_CONJUNCTION',actual:reading,
      matches,input:inputRow,originalCommandConjoined:control.id==='PASS-COMNAME',genericErrorCredited:false};
    write('readings/'+control.id+'.json',row,16384); results.push({id:row.id,accepted:reading.accepted,reason:reading.reason,matches});
    event({event:'CONTROL',id:row.id,matches,reason:reading.reason});
    need(matches,'first control mismatch held: '+control.id); // no retry or automatic continuation
  }
  need(results.length===323 && results.filter(r=>r.accepted).length===2 && results.filter(r=>!r.accepted).length===321 && results.every(r=>r.matches),'all exact outcomes');
  write('result.json',{state:'PURE_HOST_CONTROLS_COMPLETED_PENDING_INDEPENDENT_REVIEW',selection:'ALL_323_EXACT_HOST_CONTROLS',
    positives:2,negatives:321,skipped:0,results,legacyScopeProof:'legacy-scope-reading.json',
    sourceOnly:true,nativeExecution:false,productQualified:false,gateRegistered:false,executionAuthorityTransferred:false},131072);
  event({event:'END',controls:323,positive:2,negative:321,skipped:0});
  fs.closeSync(journal);journal=undefined;
  const journalBytes=fs.readFileSync(path.join(work,'events.jsonl'));
  need(journalBytes.length<=131072,'bounded complete journal');
  rows.push({path:'events.jsonl',bytes:journalBytes.length,mode:'0o644',sha256:sha(journalBytes)});
  need(rows.length===652,'complete finite pre-manifest inventory');
  rows.sort((a,b)=>a.path<b.path?-1:a.path>b.path?1:0);
  write('retained-files.json',{kind:'COMPLETE_PURE_CONTROL_OUTPUT',files:rows.slice(),directories:['inputs','readings','reference'],
    excludesOnlySelf:true,regularFilesIncludingSelf:653,outputMode:'0o644'},262144);
  for(const name of ['inputs','readings','reference','']) {const fd=fs.openSync(path.join(work,name),'r');try{fs.fsyncSync(fd);}finally{fs.closeSync(fd);}}
  deadline();console.log(JSON.stringify({state:'PURE_HOST_CONTROLS_COMPLETED_PENDING_INDEPENDENT_REVIEW',controls:323,positive:2,negative:321,skips:0,files:653,elapsedNs:String(process.hrtime.bigint()-began),nativeExecution:false}));
}
try { await main(); }
catch(error) {
  if(journal!==undefined) {try{event({event:'HELD',name:error.name,message:String(error.message).slice(0,2048)});fs.closeSync(journal);}catch{}}
  console.error(JSON.stringify({state:'HELD_FIRST_FAILURE',name:error.name,message:String(error.message),noRetry:true}));process.exitCode=70;
}
