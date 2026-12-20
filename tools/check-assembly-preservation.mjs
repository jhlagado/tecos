import { compilerSource } from './sources.mjs'
// Compare native bytes and every defined symbol against the corrected,
// unformatted baseline. Append address receipts only to probe assemblies;
// neither production executable contains this extra metadata.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {createHarness,sha} from './tecos-harness.mjs';
const [root,packet,baseline,out]=process.argv.slice(2);
if(!out)throw Error('usage: check-assembly-preservation.mjs TECOS_ROOT PACKET BASELINE_DIR REPORT');
const h=await createHarness(root,packet),read=p=>readFileSync(p,'utf8');
const base=read(resolve(baseline,'baza.asm')),oldRuntime=read(resolve(baseline,'console.asm'));
const source=read(new URL('../src/compiler/bazc.asm',import.meta.url)),runtime=read(new URL('../src/runtime/console.asm',import.meta.url));
const includes={};
function collect(s){for(const m of s.matchAll(/^%include\s+"([^"]+)"/gim)){const n=m[1];assert.match(n,/^[A-Z0-9_]{1,8}\.(ASM|INC)$/);if(n in includes)continue;includes[n]=read(compilerSource(n==='RT.INC'?'generated/runtime.inc':n.toLowerCase()));collect(includes[n]);}}
collect(source);
function expand(s,files){return s.replace(/^%include\s+"([^"]+)"[^\n]*/gim,(_,n)=>expand(files[n],files));}
// Names are taken in any case, as the assembler takes them.
function symbols(s){return [...new Set([...s.matchAll(/^([A-Za-z_][A-Za-z_0-9]*)(?::|\s+EQU\b)/gim)].map(m=>m[1].toUpperCase()))].sort();}
function receipt(names){let s='\n  DB "BZSY"\n';for(let i=0;i<names.length;i+=4)s+='  DW '+names.slice(i,i+4).join(',')+'\n';return s;}
function compare(name,oldText,newText,oldIncludes,newIncludes){
 const names=symbols(expand(oldText,oldIncludes));assert.deepEqual(symbols(expand(newText,newIncludes)),names,name+' symbol inventory');
 const bytes=h.assemble(oldText,name+'OLD',oldIncludes).bytes,after=h.assemble(newText,name+'NEW',newIncludes).bytes;
 assert.deepEqual(after,bytes,name+' production bytes');
 const marker=receipt(names),beforeProbe=h.assemble(oldText+marker,name+'A',oldIncludes).bytes,afterProbe=h.assemble(newText+marker,name+'B',newIncludes).bytes;
 const tag=Buffer.from(beforeProbe).lastIndexOf('BZSY');assert.ok(tag>=0);assert.equal(Buffer.from(afterProbe).lastIndexOf('BZSY'),tag);
 const values=Buffer.from(beforeProbe).subarray(tag+4,tag+4+names.length*2);assert.equal(values.length,names.length*2);assert.deepEqual(Buffer.from(afterProbe).subarray(tag+4,tag+4+values.length),values,name+' every symbol value');
 return {name,productionBytes:bytes.length,sha256:sha(bytes),symbolCount:names.length,symbols:Object.fromEntries(names.map((n,i)=>[n,values.readUInt16LE(i*2)])),bytesEqual:true,symbolMapsEqual:true};
}
const rows=[compare('COMP',base,source,{'RT.INC':read(resolve(baseline,'runtime.inc'))},includes),compare('RT',oldRuntime,runtime,{}, {})];
writeFileSync(out,JSON.stringify({kind:'native-TAS-style-preservation',baseline:'corrected pre-style commit 6049a21f723bd05182a7b92240a800e5c0c12f56',pins:h.pins,rows},null,2)+'\n');
console.log(JSON.stringify(rows.map(({symbols,...r})=>r)));
