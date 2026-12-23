import { compilerInputs } from './sources.mjs'
// Pure formatting proof: unchanged parsed fields, native bytes and every
// compiler symbol. Both sides assemble with native TAS under pinned Tecos.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,existsSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createHarness,sha} from './tecos-harness.mjs';
import {unpackFile} from './pack-com.mjs';
const [root,packet,baseline,out,baselineCommit='b7eca11fef3620501d1487f3b5a54485174bc565',mode='declarations']=process.argv.slice(2),h=await createHarness(root,packet);
assert.ok(['declarations','comments'].includes(mode));
const {parseLine}=await import(pathToFileURL(resolve(root,'tools/lib/style.mjs')));
const owned=JSON.parse(readFileSync(new URL('./assembly-routines.json',import.meta.url)));
const beforeRoot=resolve(baseline),afterRoot=resolve(new URL('../',import.meta.url).pathname);
function fields(line){const p=parseLine(line);return{kind:p.kind,label:p.label,mnemonic:p.mnemonic,operand:p.operand,comment:p.comment<0?null:line.slice(p.comment)};}
const normalise=text=>{const rows=text.split('\n').map(fields);return mode==='comments'?rows.filter(p=>p.kind!=='comment'&&p.kind!=='blank').map(({comment,...p})=>p):rows;};
// Earlier baselines keep compiler sources directly in src.
const original = !existsSync(resolve(beforeRoot,'src/compiler/bazc.asm'));
const priorPath = p => original ? p.replace('src/compiler/','src/').replace('oracle/baz/','src/baz/') : p;
const sourceRows=[];
for(const p of Object.keys(owned)){const before=readFileSync(resolve(beforeRoot,priorPath(p)),'latin1'),after=readFileSync(resolve(afterRoot,p),'latin1');assert.deepEqual(normalise(after),normalise(before),'parsed declarations/instructions/literals/comments '+p);sourceRows.push({path:p,beforeSha256:sha(Buffer.from(before,'latin1')),afterSha256:sha(Buffer.from(after,'latin1')),changed:before!==after,parsedFieldsEqual:true});}
// Resolve just the compiler's include tree. The runtime and editor
// may use the same filenames for different assembly units.
function input(base) {
  const compiler = existsSync(resolve(base,'src/compiler/bazc.asm')) ? 'src/compiler' : 'src';
  return compilerInputs(name => {
    if (name === 'generated/rt.inc') name = 'generated/runtime.inc';
    return readFileSync(resolve(base, name.includes('/') ? 'src' : compiler, name), 'utf8');
  });
}
const before=input(beforeRoot),after=input(afterRoot),a=h.assemble(before.source,'DFOLD',before.includes),b=h.assemble(after.source,'DFNEW',after.includes);assert.deepEqual(b.bytes,a.bytes,'whole compiler byte identity');assert.equal(sha(b.bytes),sha(unpackFile(readFileSync(new URL('../oracle/BAZC.COM',import.meta.url)))),'distributed compiler identity');
function expand(s,files){return s.replace(/^%include\s+"([^"]+)"[^\n]*/gim,(_,n)=>expand(files[n],files));}
function symbols(x){return[...new Set([...expand(x.source,x.includes).matchAll(/^([A-Za-z_][A-Za-z_0-9]*)(?::|\s+EQU\b)/gim)].map(m=>m[1].toUpperCase()))].sort();}
const names=symbols(before);assert.deepEqual(symbols(after),names);let receipt='\n  DB "DFSY"\n';for(let i=0;i<names.length;i+=4)receipt+='  DW '+names.slice(i,i+4).join(',')+'\n';
const oldProbe=Buffer.from(h.assemble(before.source+'\n%include "DFSYMS.INC"\n','DFSOLD',{...before.includes,'DFSYMS.INC':receipt}).bytes),newProbe=Buffer.from(h.assemble(after.source+'\n%include "DFSYMS.INC"\n','DFSNEW',{...after.includes,'DFSYMS.INC':receipt}).bytes),tag=oldProbe.lastIndexOf('DFSY');assert.ok(tag>=0);assert.equal(newProbe.lastIndexOf('DFSY'),tag);const values=oldProbe.subarray(tag+4,tag+4+names.length*2);assert.equal(values.length,names.length*2);assert.deepEqual(newProbe.subarray(tag+4,tag+4+values.length),values,'all symbol addresses');
const report={kind:mode==='comments'?'native-comment-revision-preservation':'native-declaration-column-preservation',pins:h.pins,baselineCommit,mode,commentTextCompared:mode!=='comments',columns:{label:1,directive:11,operand:17},sourceRows,ownedFiles:sourceRows.length,changedFiles:sourceRows.filter(x=>x.changed).length,nativeTASBuilds:4,compilerFileBytes:b.bytes.length,compilerSha256:sha(b.bytes),byteIdentical:true,symbolCount:names.length,symbolMapsEqual:true,symbols:Object.fromEntries(names.map((n,i)=>[n,values.readUInt16LE(i*2)])),scope:'Instruction/declaration preservation; comment text compared only in declaration mode. Prior native execution evidence reused by exact compiler-byte identity, not rerun here'};writeFileSync(out,JSON.stringify(report,null,2)+'\n');console.log(JSON.stringify({files:report.ownedFiles,changed:report.changedFiles,compilerBytes:report.compilerFileBytes,compilerSha256:report.compilerSha256,symbols:report.symbolCount,byteIdentical:true}));
