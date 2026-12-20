// Build BAZ.COM, the interpreter, with native TAS under the Tecos
// harness. Usage: build-baz.mjs TECOS_ROOT PACKET OUT.COM [TAS.COM]
// With TAS.COM, that assembler replaces the harness card's own, so
// BAZ.COM can be built with the TAS the Tecos card carries.
// The source is oracle/baz/baz.asm. Its includes come from oracle/baz,
// then src/compiler, then src/generated for .INC files.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,existsSync} from 'node:fs';
import {createHarness,sha} from './tecos-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
import {bindGroup} from './expression-artifact.mjs';

const [root,packet,out,tasPath]=process.argv.slice(2);
assert.ok(out,'usage: build-baz.mjs TECOS_ROOT PACKET OUT.COM');
const src=p=>new URL('../'+p,import.meta.url);
const read=p=>readFileSync(src(p),'utf8');
const main=read('oracle/baz/baz.asm');

// Gather every %include, recursively, from the three places.
const includes={};
function gather(text){
 for(const m of text.matchAll(/^%include "([^"]+)"/gm)){
  const name=m[1];if(includes[name]!==undefined)continue;
  const lower=name.toLowerCase();
  const path=[`oracle/baz/${lower}`,`src/compiler/${lower}`,`src/generated/${lower}`].find(p=>existsSync(src(p)));
  assert.ok(path,'include not found: '+name);
  includes[name]=read(path);gather(includes[name]);
 }
}
gather(main);

// The maths module is the last thing in BAZ.COM, at MFBASE, so that a
// program that uses none of it can have its tokens moved down over it.
// Its bytes are bound for that address with the bases the runtime
// image gives, MFBINARY, MFFLOOR and MFI16, from the native manifest.
const logic=JSON.parse(readFileSync(new URL('../test/logic-binding.json',import.meta.url)));
const mf=logic.groups.find(g=>g.name==='mf');
const rt=includes['BAZRT.INC'],equ=n=>parseInt(rt.match(new RegExp('^'+n+' +EQU +\\$([0-9A-F]+)$','m'))[1],16);
const zero={...logic.canonicalBindings,console:0,transfer:0,control:0};
const hex=n=>'$'+n.toString(16).toUpperCase().padStart(4,'0');
function mfText(base){
 const b=bindGroup(mf,{mf:base,console:0,transfer:0,binary:equ('MFBINARY'),floor:equ('MFFLOOR'),i16:equ('MFI16')},zero);
 let t='; The maths module, bound for MFBASE\n; by tools/build-baz.mjs from the\n; native manifest. Edit those sources,\n; not these bytes.\n\n';
 t+=`MF_FN     EQU   ${hex(base+mf.exports.MF_FN)}\nMF_POW    EQU   ${hex(base+mf.exports.MF_POW)}\nMFLEN     EQU   ${mf.bytes}\n\nBZMFIMG:\n`;
 for(let i=0;i<b.length;i+=8)t+='  DB '+[...b.subarray(i,i+8)].map(x=>'$'+x.toString(16).padStart(2,'0').toUpperCase()).join(',')+'\n';
 return t;
}
const mfPath=new URL('../src/generated/bazmf.inc',import.meta.url);
const committed=includes['BAZMF.INC'],at=t=>parseInt(t.match(/^MF_FN +EQU +\$([0-9A-F]+)$/m)[1],16)-mf.exports.MF_FN;

await checkAssemblyStyle(root);   // every owned source keeps the rules
const h=await createHarness(root,packet);
const tas=tasPath?readFileSync(tasPath):undefined;
const build=(text=main)=>Buffer.from(h.assemble(text,'BAZ',includes,{tas}).bytes);
// TAS pads a COM to whole records, so MFBASE is found from a marker put
// just before it in a build made only to measure: the marker's offset
// is where MFBASE falls without it.
// The label may be in any case, as the assembler takes it.
const mfLabel=(main.match(/\n(MFBASE):\n/i)||[])[1];assert.ok(mfLabel,'baz.asm has MFBASE');
const where=()=>{const b=build(main.replace('\n'+mfLabel+':\n','\n  DB "BZMFAT"\n'+mfLabel+':\n')),i=b.indexOf('BZMFAT');assert.ok(i>0,'the MFBASE marker');return 0x100+i;};
let base=where();
if(base!==at(committed)){includes['BAZMF.INC']=mfText(base);assert.equal(where(),base,'the maths module stays at MFBASE');writeFileSync(mfPath,includes['BAZMF.INC']);console.log('bazmf.inc rebound at '+hex(base));}
assert.equal(includes['BAZMF.INC'],mfText(base),'bazmf.inc is bound for its address');
const bytes=build();
assert.deepEqual(build(),bytes,'a repeat build gives the same bytes');
writeFileSync(out,bytes);
// BAZ_TBG names a file for TAS's symbols, the .TBG that TBUG reads.
if(process.env.BAZ_TBG){const r=h.assemble(main,'BAZ',includes,{tas});writeFileSync(process.env.BAZ_TBG,h.volume(r.image).read('BAZ.TBG'));}
console.log(JSON.stringify({file:out,bytes:bytes.length,sha256:sha(bytes),...(tas?{tasSha256:sha(tas)}:{})}));
