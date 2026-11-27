// Turn each JP to a label that a JR can reach into a JR, one byte saved each.
// Native TAS assembles the compiler once; its debug file (format 2) gives
// every statement's part, line and address and every global's value. A JP,
// unconditional or on Z, NZ, C or NC, whose target lies within JR range of
// its own address becomes a JR. Removing bytes never lengthens another jump,
// so all of them can change at once. With --dry the counts are reported and
// no source changes.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness} from './tec-os-harness.mjs';
const [root,packet,...flags]=process.argv.slice(2);
assert.ok(root&&packet,'usage: shrink-jumps.mjs TECOS_ROOT PACKET_OUTPUT [--dry]');
const dry=flags.includes('--dry');
const h=await createHarness(root,packet);
const src=p=>readFileSync(new URL('../src/'+p,import.meta.url),'utf8');
const f32=['DECSTATE.ASM','DECWIDE.ASM','DECPARSE.ASM','DECF32.ASM'];
const path=n=>f32.includes(n)?'runtime/f32/'+n.toLowerCase():n.endsWith('.INC')?'generated/'+n.toLowerCase():n.toLowerCase();
const includes={};
(function collect(text){for(const m of text.matchAll(/^%include\s+"([^"]+)"/gim)){if(includes[m[1]]!==undefined)continue;includes[m[1]]=src(path(m[1]));collect(includes[m[1]]);}})(src('bazc.asm'));
const a=h.assemble(src('bazc.asm'),'BAZC',includes),dbg=Buffer.from(h.volume(a.image).read('BAZC.DBG'));
const RADIX=' ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_',word=(b,i)=>b[i]|b[i+1]<<8;
const head=dbg.subarray(dbg.length-128);assert.equal(head.toString('latin1',0,4),'TDBG');assert.equal(head[4],2,'debug format 2');
const globals=new Map();{const at=word(head,12)*128,n=word(head,14);for(let i=0;i<n;i++){const r=at+i*8,w=[word(dbg,r),word(dbg,r+2),word(dbg,r+4)&0x7ff],c=[Math.floor(w[0]/1600),Math.floor(w[0]/40)%40,w[0]%40,Math.floor(w[1]/1600),Math.floor(w[1]/40)%40,w[1]%40,Math.floor(w[2]/40),w[2]%40];const name=c.map(x=>RADIX[x]).join('').trim();if(dbg[r+5]&0x10)globals.set(name,word(dbg,r+6));}}
// The stream: statements, parts and their names.
const stmts=[],parts=[];let i=0,addr=0,line=0,part=0;
for(;;){const b=dbg[i++];if(b!==0){const hi=b>>4,lo=b&15;if(hi)addr+=hi;else{addr=word(dbg,i);i+=2;}if(lo)line+=lo;else{line=word(dbg,i);i+=2;}stmts.push({part,line,addr});continue;}
 const t=dbg[i++];if(t===0x01){addr=word(dbg,i);line=word(dbg,i+2);i+=4;stmts.push({part,line,addr});}
 else if(t===0x10){part=dbg[i];addr=word(dbg,i+1);line=word(dbg,i+3);i+=5;stmts.push({part,line,addr});}
 else if((t&0xf0)===0x20)i+=2;
 else if(t===0x30){const n=word(dbg,i);i+=2+n*8;}
 else if(t===0x50){const n=dbg[i++];for(let k=0;k<n;k++){parts.push(dbg.toString('latin1',i,i+8).trim()+'.'+dbg.toString('latin1',i+8,i+11).trim());i+=11;}}
 else if(t===0x60)i+=4;
 else if(t===0xff)break;
 else assert.fail('debug tag '+t);}
const at=new Map(stmts.map(s=>[s.part+':'+s.line,s.addr]));
const report={};let total=0;
parts.forEach((name,p)=>{
 if(!(name in includes)&&name!=='BAZC.ASM')return;
 const file=name==='BAZC.ASM'?'bazc.asm':path(name);if(file.startsWith('generated/'))return;
 const lines=src(file).split('\n');let n=0;
 lines.forEach((l,k)=>{const m=l.match(/^(  )jp (?:(z|nz|c|nc),)?([A-Z_][A-Z0-9_]*)(\s|$)/);if(!m)return;
  const from=at.get(p+':'+(k+1)),to=globals.get(m[3]);if(from===undefined||to===undefined)return;
  const d=to-(from+2);if(d<-128||d>127)return;
  // Keep the comment at column 18: JR is the same width as JP.
  lines[k]=l.replace(/^  jp /,'  jr ');n++;});
 if(n){report[file]=n;total+=n;if(!dry)writeFileSync(new URL('../src/'+file,import.meta.url),lines.join('\n'));}
});
console.log(JSON.stringify({total,files:report}));
