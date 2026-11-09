// Measure the compiler's bytes by source file, for compression work. Native
// TAS assembles baza.asm once with a 4-byte marker after each included
// file's text; the gaps between markers are each file's own bytes, less the
// files it includes. The markers move code, so this build is for counting
// only and is never published.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness} from './tec-os-harness.mjs';
const [root,packet,out]=process.argv.slice(2);
assert.ok(root&&packet&&out,'usage: measure-sources.mjs TECOS_ROOT PACKET_OUTPUT OUT.json');
const h=await createHarness(root,packet);
const src=p=>readFileSync(new URL('../src/'+p,import.meta.url),'utf8');
const f32=['DECSTATE.ASM','DECWIDE.ASM','DECPARSE.ASM','DECF32.ASM'];
const names=[],includes={};
function path(name){return f32.includes(name)?'runtime/f32/'+name.toLowerCase():name.endsWith('.INC')?'generated/'+name.toLowerCase():name.toLowerCase();}
function marked(text){return text.replace(/^%include\s+"([^"]+)"\s*$/gim,(line,name)=>{if(!(name in includes)){includes[name]=null;const body=marked(src(path(name)));names.push(name);includes[name]=body+`\n  DB $ED,$FE,${names.length-1},$5A\n`;}return line;});}
const top=marked(src('baza.asm'));
const a=h.assemble(top,'BAZA',includes),bytes=Buffer.from(a.bytes);
const ends=names.map((n,i)=>{const at=bytes.indexOf(Buffer.from([0xED,0xFE,i,0x5A]));assert.ok(at>=0,'marker '+n);return {name:n,end:at};});
// A file's span runs from the previous marker in address order; files it
// includes are inside that span and are subtracted.
const order=[...ends].sort((x,y)=>x.end-y.end);let prev=0;const rows=[];
for(const e of order){rows.push({name:e.name,bytes:e.end-prev});prev=e.end+4;}
rows.push({name:'BAZA.ASM (rest)',bytes:bytes.length-prev});
rows.sort((x,y)=>y.bytes-x.bytes);
writeFileSync(out,JSON.stringify({totalWithMarkers:bytes.length,markers:names.length*4,rows},null,2)+'\n');
for(const r of rows)console.log(String(r.bytes).padStart(6),r.name);
