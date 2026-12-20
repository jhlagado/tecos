// Census of the general path: compile each program with BAZC and record
// every expression that reaches the expression compiler, xpParse entered
// outside range recording, with its line, the text it consumed and a
// class from its statement and content. The count is the progress gauge
// for retiring the general path: the goal is none.
//
//   node tools/census-general-path.mjs TECOS_ROOT PACKET REPORT.json PROGRAM.BAS...
//
// It watches the program counter, so BAZC.COM is the shipped compiler,
// unchanged. Each expression is counted once, however many passes see it.
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness} from './tecos-harness.mjs';
const [root,packet,out,...programs]=process.argv.slice(2);
const h=await createHarness(root,packet);
const build=JSON.parse(readFileSync(new URL('../base/compiler/compiler-build.json',import.meta.url)));
const PARSER=build.arithmeticAddresses.parser,ATOM=build.arithmeticAddresses.atomCallback,LINEBUF=build.addresses.lineBuffer;
const tokens=JSON.parse(readFileSync(new URL('../test/token-spellings.json',import.meta.url)));
const detok=bytes=>bytes.map(b=>b>=0x80?(tokens[b.toString(16).toUpperCase()]??'{'+b.toString(16)+'}'):String.fromCharCode(b)).join('');
const rows=[],compiled=[];
// The statement that holds the expression, from the text before it, and
// what it contains.
function classify(before,expr){
 const stmt=before.split(/:| THEN | ELSE /).pop();
 const where=/^\s*\d*\s*DIM\b/.test(stmt)?'DIM':/\bFOR\b[^=]*=$|\bTO\s*$|\bSTEP\s*$/.test(stmt)?'FOR':/\bIF\s*$/.test(stmt)?'IF':
  /\bPRINT\b/.test(stmt)?'PRINT':/\bREAD\b/.test(stmt)?'READ':/\bON\s*$/.test(stmt)?'ON':/\bDEF\b/.test(stmt)?'DEF':
  /\b(POKE|OUT|WAIT|CALL)\b/.test(stmt)?'PORT':/%(\([^)]*\))?\s*=\s*$/.test(stmt)?'LET%':/\$(\([^)]*\))?\s*=\s*$/.test(stmt)?'LET$':/=\s*$/.test(stmt)?'LET':'OTHER';
 const has=[];
 if(/\$|"/.test(expr))has.push('string');
 if(/\b(AND|OR|NOT)\b/.test(expr))has.push('logic');
 if(/[<>=]/.test(expr))has.push('relation');
 if(/[A-Z]+\$?\(/.test(expr.replace(/[A-Z][A-Z0-9]*[%$]?\((?=[^(]*\))/g,m=>/^(LEN|ASC|MID|LEFT|RIGHT|CHR|STR|VAL|INT|RND|ABS|SGN|SQR|SIN|COS|TAN|ATN|LOG|EXP|PEEK|INSTR|FRE|POS|TAB|SPC|INP|USR|REG)/.test(m)?m:'A[')))has.push('function');
 if(/[A-Z][A-Z0-9]*[%$]?\(/.test(expr))has.push('array or call');
 if(/\.\d|\b[A-Z][A-Z0-9]*\b(?![%$(])/.test(expr.replace(/"[^"]*"/g,'').replace(/\b(AND|OR|NOT|MOD|TO|STEP|THEN|ELSE|GOTO|GOSUB)\b/g,'')))has.push('f32');
 if(/\//.test(expr))has.push('divide');
 return {where,has};
}
for(const prog of programs){
 const card=h.card(),v=h.volume(card);
 v.write('BAZC.COM',readFileSync(new URL('../oracle/BAZC.COM',import.meta.url)));v.write('BAZC.RTL',readFileSync(new URL('../oracle/BAZC.RTL',import.meta.url)));
 v.write('P.BAS',readFileSync(prog),{text:true});
 const m=h.boot(card),step=m.step.bind(m);let rgon=null;const seen=new Set();
 let pending=null;
 m.step=()=>{
  const cpu=m.cpu.cpu;
  if(pending&&m.pc===pending.ret&&cpu.sp===pending.sp+2){
   const hl=cpu.h<<8|cpu.l,used=detok(Array.from({length:Math.max(0,hl-pending.hl)},(_,i)=>m.read(pending.hl+i)));
   const {line,offset}=pending;
   const key=line+'|'+offset;
   if(!seen.has(key)){seen.add(key);rows.push({prog,line,offset,expr:used,status:cpu.a,...classify(line.slice(0,offset),used)});}
   pending=null;
  }
  if(m.pc===PARSER){
   if(rgon===null){for(let a=ATOM;a<ATOM+40;a++)if(m.read(a)===0x3A&&m.read(a+3)===0xB7){rgon=m.read(a+1)|m.read(a+2)<<8;break;}}
   if(!m.read(rgon)){
    const hl=cpu.h<<8|cpu.l,sp=cpu.sp,ret=m.read(sp)|m.read(sp+1)<<8;
    let raw=[];for(let i=0;i<255;i++){const c=m.read(LINEBUF+i);if(c===0||c===13)break;raw.push(c);}
    pending={hl,sp,ret,line:detok(raw),offset:detok(raw.slice(0,Math.max(0,hl-LINEBUF))).length};
   }
  }
  return step();
 };
 const o=m.command('BAZC P',{maxCycles:4000000000});
 const ok=/COM written/.test(o);compiled.push({prog,ok,general:rows.filter(r=>r.prog===prog).length,...(ok?{}:{tail:o.slice(-80)})});
 console.error(prog,ok?'ok':'not compiled',rows.filter(r=>r.prog===prog).length);
}
const tally=k=>Object.entries(rows.reduce((t,r)=>{const x=k(r);t[x]=(t[x]||0)+1;return t;},{})).sort((a,b)=>b[1]-a[1]);
const summary={programs:programs.length,compiled:compiled.filter(c=>c.ok).length,generalPathExpressions:rows.length,
 byStatement:Object.fromEntries(tally(r=>r.where)),byContent:Object.fromEntries(tally(r=>r.has.join('+')||'integer scalars and literals'))};
writeFileSync(out,JSON.stringify({kind:'general-path-census',compilerSha256:build.compilerSha256,summary,compiled,rows},null,1)+'\n');
console.log(JSON.stringify(summary));
