import { debugMap, globals as readGlobals } from './debug-map.mjs'
import { compilerInputs, compilerSource, includePath } from './sources.mjs'
// Turn each JP to a label that a JR can reach into a JR, one byte saved each.
// Native TAS assembles the compiler once; its debug file (format 2) gives
// every statement's part, line and address and every global's value. A JP,
// unconditional or on Z, NZ, C or NC, whose target lies within JR range of
// its own address becomes a JR. Removing bytes never lengthens another jump,
// so all of them can change at once. With --dry the counts are reported and
// no source changes.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {createHarness} from './tecos-harness.mjs';
const [root,packet,...flags]=process.argv.slice(2);
assert.ok(root&&packet,'usage: shrink-jumps.mjs TECOS_ROOT PACKET_OUTPUT [--dry]');
const dry=flags.includes('--dry');
const h=await createHarness(root,packet);
const {source,includes}=compilerInputs();
const a=h.assemble(source,'BAZC',includes),dbg=Buffer.from(h.volume(a.image).read('BAZC.DBG'));
const {stmts,parts}=debugMap(dbg);
const globals=new Map(readGlobals(dbg).map(l=>[l.name,l.addr]));
const at=new Map(stmts.map(s=>[s.part+':'+s.line,s.addr]));
const report={};let total=0;
parts.forEach((name,p)=>{
 if(!(name in includes)&&name!=='BAZC.ASM')return;
 const file=includePath(name);if(file.startsWith('generated/'))return;
 const lines=(name==='BAZC.ASM'?source:includes[name]).split('\n');let n=0;
 lines.forEach((l,k)=>{const m=l.match(/^(  )jp (?:(z|nz|c|nc),)?([A-Z_][A-Z0-9_]*)(\s|$)/);if(!m)return;
  const from=at.get(p+':'+(k+1)),to=globals.get(m[3]);if(from===undefined||to===undefined)return;
  const d=to-(from+2);if(d<-128||d>127)return;
  // Keep the comment at column 18: JR is the same width as JP.
  lines[k]=l.replace(/^  jp /,'  jr ');n++;});
 if(n){report[file]=n;total+=n;if(!dry)writeFileSync(compilerSource(file),lines.join('\n'));}
});
console.log(JSON.stringify({total,files:report}));
