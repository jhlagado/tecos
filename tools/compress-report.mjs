// Compression analysis of the native compiler, from one TAS assembly and its
// debug file (format 2). It reports, without changing anything:
//   routines  each global label's span, largest first;
//   dead      labels no source line names but their own definition;
//   tails     identical instruction sequences ending in RET or JP nn that
//             several routines finish with, so all but one could jump to a
//             single copy, with the bytes each merge would save;
//   repeats   identical runs of statements, four or more bytes long, that
//             occur several times anywhere, as candidates for shared code.
// Statement bytes come from the image, so the figures are exact for this
// build.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness} from './tec-os-harness.mjs';
const [root,packet,out]=process.argv.slice(2);
assert.ok(root&&packet&&out,'usage: compress-report.mjs TECOS_ROOT PACKET_OUTPUT OUT.json');
const h=await createHarness(root,packet);
const src=p=>readFileSync(new URL('../src/'+p,import.meta.url),'utf8');
const f32=['DECSTATE.ASM','DECWIDE.ASM','DECPARSE.ASM','DECF32.ASM'];
const path=n=>f32.includes(n)?'runtime/f32/'+n.toLowerCase():n.endsWith('.INC')?'generated/'+n.toLowerCase():n.toLowerCase();
const includes={};
(function collect(text){for(const m of text.matchAll(/^%include\s+"([^"]+)"/gim)){if(includes[m[1]]!==undefined)continue;includes[m[1]]=src(path(m[1]));collect(includes[m[1]]);}})(src('bazc.asm'));
const a=h.assemble(src('bazc.asm'),'BAZC',includes),image=Buffer.from(a.bytes),dbg=Buffer.from(h.volume(a.image).read('BAZC.DBG'));
const RADIX=' ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_',word=(b,i)=>b[i]|b[i+1]<<8;
const head=dbg.subarray(dbg.length-128);assert.equal(head.toString('latin1',0,4),'TDBG');assert.equal(head[4],2);
const labels=[];{const at=word(head,12)*128,n=word(head,14);for(let i=0;i<n;i++){const r=at+i*8,w=[word(dbg,r),word(dbg,r+2),word(dbg,r+4)&0x7ff],c=[Math.floor(w[0]/1600),Math.floor(w[0]/40)%40,w[0]%40,Math.floor(w[1]/1600),Math.floor(w[1]/40)%40,w[1]%40,Math.floor(w[2]/40),w[2]%40];if(dbg[r+5]&0x10)labels.push({name:c.map(x=>RADIX[x]).join('').trim(),addr:word(dbg,r+6)});}}
labels.sort((x,y)=>x.addr-y.addr);
const stmts=[],parts=[],regions=[];let i=0,addr=0,line=0,part=0;
for(;;){const b=dbg[i++];if(b!==0){const hi=b>>4,lo=b&15;if(hi)addr+=hi;else{addr=word(dbg,i);i+=2;}if(lo)line+=lo;else{line=word(dbg,i);i+=2;}stmts.push({part,line,addr});continue;}
 const t=dbg[i++];if(t===0x01){addr=word(dbg,i);line=word(dbg,i+2);i+=4;stmts.push({part,line,addr});}
 else if(t===0x10){part=dbg[i];addr=word(dbg,i+1);line=word(dbg,i+3);i+=5;stmts.push({part,line,addr});}
 else if((t&0xf0)===0x20){regions.push({addr:word(dbg,i),kind:t&15});i+=2;}
 else if(t===0x30){const n=word(dbg,i);i+=2+n*8;}
 else if(t===0x50){const n=dbg[i++];for(let k=0;k<n;k++){parts.push(dbg.toString('latin1',i,i+8).trim()+'.'+dbg.toString('latin1',i+8,i+11).trim());i+=11;}}
 else if(t===0x60)i+=4;else if(t===0xff)break;else assert.fail('tag '+t);}
const end=0x100+image.length,kindAt=ad=>{let k=1;for(const r of regions){if(r.addr>ad)break;k=r.kind;}return k;};
const code=stmts.filter(s=>kindAt(s.addr)===0).sort((x,y)=>x.addr-y.addr);
code.forEach((s,k)=>{const next=k+1<code.length?code[k+1].addr:end;s.bytes=image.subarray(s.addr-0x100,Math.min(next,s.addr+4)-0x100);s.file=parts[s.part];s.text=(src(s.file==='BAZC.ASM'?'bazc.asm':path(s.file)).split('\n')[s.line-1]||'').split(';')[0].trim();});
const labelAt=new Map();for(const l of labels){if(!labelAt.has(l.addr))labelAt.set(l.addr,[]);labelAt.get(l.addr).push(l.name);}
// Routine spans.
const routines=labels.map((l,k)=>({name:l.name,addr:l.addr,bytes:(k+1<labels.length?labels[k+1].addr:end)-l.addr})).filter(r=>r.addr>=0x100&&r.addr<end).sort((x,y)=>y.bytes-x.bytes);
// Dead labels: named nowhere but their definition.
const all=[src('bazc.asm'),...Object.values(includes)].join('\n');
const dead=labels.filter(l=>l.addr>=0x100&&l.addr<end).map(l=>l.name).filter(n=>{const re=new RegExp('\\b'+n+'\\b','g');return (all.match(re)||[]).length<=1;});
// Tails: for each RET or JP nn, the statements before it back to a label.
const enders=code.map((s,k)=>({s,k})).filter(({s})=>s.bytes.length&&(s.bytes[0]===0xc9&&s.bytes.length===1||s.bytes[0]===0xc3&&s.bytes.length===3));
const tails=new Map();
for(const {k}of enders){let key='',len=0,texts=[];for(let n=0;n<8&&k-n>=0;n++){const s=code[k-n];key=s.bytes.toString('hex')+'|'+key;len+=s.bytes.length;texts.unshift(s.text);if(n>0&&labelAt.has(code[k-n+1]?.addr)&&n>1)break;
  if(n>=1&&len>=4){if(!tails.has(key))tails.set(key,{len,stmts:n+1,texts:[...texts],at:[]});tails.get(key).at.push(code[k-n].file+':'+code[k-n].line);}}}
const tailRows=[...tails.values()].filter(t=>t.at.length>1).map(t=>({...t,saving:(t.at.length-1)*(t.len-2)})).sort((x,y)=>y.saving-x.saving);
// Keep the longest tail per site.
const seen=new Set(),tailBest=[];for(const t of tailRows){if(t.at.some(x=>seen.has(x)))continue;t.at.forEach(x=>seen.add(x));tailBest.push(t);}
// Repeats: identical runs of 2 to 6 statements, 4 bytes or more.
const reps=new Map();
for(let k=0;k<code.length;k++){let key='',len=0,texts=[];for(let n=0;n<6&&k+n<code.length;n++){const s=code[k+n];if(n>0&&labelAt.has(s.addr))break;key+=s.bytes.toString('hex')+'|';len+=s.bytes.length;texts.push(s.text);if(n>=1&&len>=4){if(!reps.has(key))reps.set(key,{len,texts:[...texts],at:[]});reps.get(key).at.push(code[k].file+':'+code[k].line);}}}
const repRows=[...reps.values()].filter(r=>r.at.length>2).map(r=>({...r,saving:(r.at.length)*(r.len-3)-(r.len+1)})).filter(r=>r.saving>0).sort((x,y)=>y.saving-x.saving);
const seen2=new Set(),repBest=[];for(const r of repRows){if(r.at.some(x=>seen2.has(x)))continue;r.at.forEach(x=>seen2.add(x));repBest.push(r);}
const report={fileBytes:image.length,routines:routines.slice(0,60),dead,tails:tailBest.slice(0,60),repeats:repBest.slice(0,60)};
writeFileSync(out,JSON.stringify(report,null,1)+'\n');
console.log(JSON.stringify({fileBytes:image.length,dead:dead.length,tailSaving:tailBest.reduce((s,t)=>s+t.saving,0),repeatSaving:repBest.reduce((s,r)=>s+r.saving,0)}));
