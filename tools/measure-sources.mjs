// Measure the compiler's bytes by source file, for compression work. Native
// TAS assembles bazc.asm once; its debug file (format 2) gives each
// statement's file and address, and a statement's bytes run to the next
// statement or the end of the image.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness} from './tec-os-harness.mjs';
const [root,packet,out]=process.argv.slice(2);
assert.ok(root&&packet&&out,'usage: measure-sources.mjs TECOS_ROOT PACKET_OUTPUT OUT.json');
const h=await createHarness(root,packet);
const src=p=>readFileSync(new URL('../src/'+p,import.meta.url),'utf8');
const f32=['DECSTATE.ASM','DECWIDE.ASM','DECPARSE.ASM','DECF32.ASM'];
const path=n=>f32.includes(n)?'runtime/f32/'+n.toLowerCase():n.endsWith('.INC')?'generated/'+n.toLowerCase():n.toLowerCase();
const includes={};
(function collect(text){for(const m of text.matchAll(/^%include\s+"([^"]+)"/gim)){if(includes[m[1]]!==undefined)continue;includes[m[1]]=src(path(m[1]));collect(includes[m[1]]);}})(src('bazc.asm'));
const a=h.assemble(src('bazc.asm'),'BAZC',includes),image=Buffer.from(a.bytes),dbg=Buffer.from(h.volume(a.image).read('BAZC.DBG'));
const word=(b,i)=>b[i]|b[i+1]<<8;
const stmts=[],parts=[];let i=0,addr=0,line=0,part=0;
for(;;){const b=dbg[i++];if(b!==0){const hi=b>>4,lo=b&15;if(hi)addr+=hi;else{addr=word(dbg,i);i+=2;}if(lo)line+=lo;else{line=word(dbg,i);i+=2;}stmts.push({part,addr});continue;}
 const t=dbg[i++];if(t===0x01){addr=word(dbg,i);line=word(dbg,i+2);i+=4;stmts.push({part,addr});}
 else if(t===0x10){part=dbg[i];addr=word(dbg,i+1);line=word(dbg,i+3);i+=5;stmts.push({part,addr});}
 else if((t&0xf0)===0x20)i+=2;else if(t===0x30){const n=word(dbg,i);i+=2+n*8;}
 else if(t===0x50){const n=dbg[i++];for(let k=0;k<n;k++){parts.push(dbg.toString('latin1',i,i+8).trim()+'.'+dbg.toString('latin1',i+8,i+11).trim());i+=11;}}
 else if(t===0x60)i+=4;else if(t===0xff)break;else assert.fail('tag '+t);}
const end=0x100+image.length;stmts.sort((x,y)=>x.addr-y.addr);
const bytes={};stmts.forEach((s,k)=>{const next=k+1<stmts.length?stmts[k+1].addr:end;const n=Math.max(0,Math.min(next,end)-s.addr);bytes[parts[s.part]]=(bytes[parts[s.part]]||0)+n;});
const rows=Object.entries(bytes).map(([name,n])=>({name,bytes:n})).sort((x,y)=>y.bytes-x.bytes);
writeFileSync(out,JSON.stringify({fileBytes:image.length,rows},null,2)+'\n');
for(const r of rows)console.log(String(r.bytes).padStart(6),r.name);
