// Column-layout units; integration uses the actual pinned TEC-OS parser.
import assert from 'node:assert/strict';
import {declarationCode,declarationFaults} from '../tools/declaration-columns.mjs';
const parsed=(label,mnemonic,operand,code)=>({label,mnemonic,operand,code:code??label+' '+mnemonic+' '+operand});
let positive=0,negative=0;
for(const [label,op,arg]of [['BASTYPE:','DB','"BAS"'],['TEMPNAME:','DB','"BZ000000$$$"'],['MAGIC:','DB','"B;Z01"'],['COUNT','EQU','16'],['VALUE:','DW','TARGET+2'],['SPACE:','DS','128'],['BYTES:','DEFB',"';',' '"]]){const p=parsed(label,op,arg),line=declarationCode(p);assert.equal(line.indexOf(op),10);assert.equal(line.indexOf(arg,16),16);assert.equal(declarationFaults(line,{...p,code:line}).length,0);assert.equal(line.slice(16),arg);positive++;for(const code of [p.code,' '+line,line.replace(/ +/, '\t')]){assert.equal(declarationFaults(code,{...p,code}).length,1);negative++;}}
assert.equal(declarationCode({label:'CODEEND:',mnemonic:null}),null);positive++;
assert.equal(declarationCode({label:null,mnemonic:'DB',operand:'0'}),null);positive++;
assert.equal(declarationCode({label:'ENTRY:',mnemonic:'ld',operand:'a,1'}),null);positive++;
assert.throws(()=>declarationCode(parsed('VERYLONGNM:','DB','0')));negative++;
assert.throws(()=>declarationCode(parsed('EMPTY:','DB',null)));negative++;
{const p=parsed('VALUE:','db','0'),line=declarationCode(p);assert.equal(declarationFaults(line,{...p,code:line})[0].rule,'declaration-case');negative++;}
assert.equal(declarationFaults('  COUNT EQU 16',{label:null,mnemonic:'COUNT',operand:'EQU 16',kind:'directive',code:'  COUNT EQU 16'}).length,1);negative++;
console.log(JSON.stringify({check:'shared-declaration-columns',positive,negative,result:'pass',nativeExecutions:0}));
if(process.argv[2]){
 const {pathToFileURL}=await import('node:url'),{resolve}=await import('node:path');
 const {parseLine}=await import(pathToFileURL(resolve(process.argv[2],'tools/lib/style.mjs')));
 let fixtures=0;
 for(const [line,fault]of [['BASTYPE:  DB    "BAS"',false],['NAME      EQU   16',false],['VALUE:    DEFB  "; X"',false],['  DB 13,10',false],['CODEEND:',false],['  ld a,1',false],['  COUNT EQU 16',true],['COUNT EQU 16',true],['NAME:\tDB\t0',true],['VALUE:    db    0',true]]){
  assert.equal(declarationFaults(line,parseLine(line)).length>0,fault,line);fixtures++;
 }
 console.log(JSON.stringify({check:'declaration-columns-pinned-parser',fixtures,result:'pass',nativeExecutions:0}));
}
