// Write src/generated/rtfix.inc: the relocation tables that let the compiler
// copy the console, transfer and control templates after the application
// (BZ-25). Native TAS assembles each template at its inherited origin and
// again with one class of addresses moved by 100h. Class 0 words follow the
// console, class 1 the transfer module and class 2 the control module. The
// tables use the packed form NMSTREAM reads: class in bits 7-6 and the gap
// from the previous word in bits 5-0, 40h escapes to an offset word and a
// class byte, and zero ends the table. The console span starts at offset 3,
// after its JP, which the compiler writes at 0100h itself.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';

const [root,packet,out,report]=process.argv.slice(2);
assert.ok(root&&packet&&out&&report,'usage: prepare-template-fixups.mjs TECOS_ROOT PACKET_OUTPUT OUT.inc REPORT.json');
const h=await createHarness(root,packet);
const src=p=>readFileSync(new URL('../src/'+p,import.meta.url),'utf8');

function template(file,label){
 const text=src('generated/'+file),symbols={};
 for(const m of text.matchAll(/^(\w+) EQU \$([0-9A-F]+)$/gm))symbols[m[1]]=parseInt(m[2],16);
 const body=text.slice(text.indexOf(label+':')),bytes=[];
 for(const line of body.split('\n').slice(1)){if(!line.startsWith('  DB '))break;for(const b of line.slice(5).split(','))bytes.push(parseInt(b.slice(1),16));}
 return{symbols,bytes:Uint8Array.from(bytes),payload:sha(Buffer.from(text))};
}
function moved(a,b){
 assert.equal(a.length,b.length,'same template length at both origins');
 const words=[];
 for(let i=0;i<a.length;i++){
  if(a[i]===b[i])continue;
  assert.ok(i>0&&b[i]===((a[i]+1)&255)&&a[i-1]===b[i-1],'only whole address words move, at offset '+i);
  words.push(i-1);
 }
 return words;
}
const hex=v=>'$'+v.toString(16).toUpperCase();
const con=template('runtime.inc','RTDATA'),go=template('goto.inc','GODATA'),ct=template('control.inc','CTDATA');
const rt=con.symbols,gs=go.symbols;

const consoleSource=src('runtime/console.asm');
function consoleAt(shift){
 const text=shift?consoleSource.replace('  ORG $0100\n','  ORG $0100\n  DS $'+shift.toString(16)+'\n'):consoleSource;
 const a=h.assemble(text,'RTCON'),marker=Buffer.from(a.bytes).indexOf('BZRT');
 return Uint8Array.from(a.bytes.slice(shift,marker));
}
function moduleAt(name,body,base,imports,marker,files){
 const inc=Object.entries({...imports,[base[0]]:base[1]}).map(([n,v])=>`${n} EQU ${hex(v)}`).join('\n')+'\n';
 const wrapper=`%include "${name}.INC"\n  ORG $0100\n  DS ${base[0]}-$0100\n%include "${body}"\n`;
 const a=h.assemble(wrapper,'RT'+name,{[name+'.INC']:inc,...files}),start=base[1]-0x100,end=Buffer.from(a.bytes).indexOf(marker,start);
 assert.ok(end>start&&a.bytes.slice(0,start).every(x=>x===0));
 return Uint8Array.from(a.bytes.slice(start,end));
}
const plus=(o,names)=>Object.fromEntries(Object.entries(o).map(([n,v])=>[n,names.includes(n)?v+0x100:v]));

// Words of each class, by template offset.
const c0=consoleAt(0);assert.equal(sha(c0),sha(con.bytes),'console matches its template');
const consoleWords=moved(c0,consoleAt(0x100)).map(o=>[o,0]);

const goFiles={'GOTO.ASM':src('runtime/goto.asm')},goImports={RT_PRINT:rt.RT_PRINT,RT_FAIL:rt.RT_FAIL,RT_COL:rt.RT_COL,RT_CTX:rt.RT_CTX};
const goAt=(base,imports)=>moduleAt('GO','GOTO.ASM',['GOBASE',base],imports,'BZGO',goFiles);
const g0=goAt(rt.RT_APP,goImports);assert.equal(sha(g0),sha(go.bytes),'transfer matches its template');
const goWords=[...moved(g0,goAt(rt.RT_APP+0x100,goImports)).map(o=>[o,1]),...moved(g0,goAt(rt.RT_APP,plus(goImports,Object.keys(goImports)))).map(o=>[o,0])];

const ctFiles={'CTRLBOOT.ASM':src('runtime/ctrlboot.asm'),'CONTROL.ASM':src('runtime/control.asm')},ctImports={RT_CTX:rt.RT_CTX,CTERROR:gs.GORAIS,RT_FAIL:rt.RT_FAIL};
const ctAt=(base,imports)=>moduleAt('CT','CTRLBOOT.ASM',['CTLINK',base],imports,'BZCT',ctFiles);
const t0=ctAt(gs.GOAPP,ctImports);assert.equal(sha(t0),sha(ct.bytes),'control matches its template');
const ctWords=[...moved(t0,ctAt(gs.GOAPP+0x100,ctImports)).map(o=>[o,2]),...moved(t0,ctAt(gs.GOAPP,plus(ctImports,['RT_CTX','RT_FAIL']))).map(o=>[o,0]),...moved(t0,ctAt(gs.GOAPP,plus(ctImports,['CTERROR']))).map(o=>[o,1])];

function encode(words,start=0){
 const list=words.filter(([o])=>o>=start).map(([o,c])=>[o-start,c]).sort((a,b)=>a[0]-b[0]);
 const offsets=list.map(([o])=>o);assert.equal(new Set(offsets).size,offsets.length,'each word has one class');
 for(let i=1;i<offsets.length;i++)assert.ok(offsets[i]>=offsets[i-1]+2,'fixup words are disjoint');
 const bytes=[];let prev=0;
 for(const [o,c] of list){const gap=o-prev;if(gap>=1&&gap<=63)bytes.push(c<<6|gap);else bytes.push(0x40,o&255,o>>8,c);prev=o;}
 bytes.push(0);return{bytes,words:list.length};
}
// The console's JP at offset 0 is replaced by the compiler's own at 0100h.
assert.ok(consoleWords.some(([o])=>o===1),'console JP target is relocatable');
const tables={RT_FIX:encode(consoleWords,3),GO_FIX:encode(goWords),CT_FIX:encode(ctWords)};

let text='; Relocation tables for the console,\n; transfer and control templates.\n; Generated by prepare-template-fixups.\n; Edit runtime sources, not these bytes.\n\n';
for(const [n,v] of Object.entries({'Console SHA256':con.payload,'Transfer SHA256':go.payload,'Control SHA256':ct.payload}))text+='; '+n+' (include file):\n; '+v.slice(0,32)+'\n; '+v.slice(32)+'\n\n';
for(const [name,t] of Object.entries(tables)){text+=name+':\n';for(let i=0;i<t.bytes.length;i+=8)text+='  DB '+t.bytes.slice(i,i+8).map(x=>'$'+x.toString(16).padStart(2,'0').toUpperCase()).join(',')+'\n';text+='\n';}
writeFileSync(out,text.replace(/\n+$/,'\n'));
writeFileSync(report,JSON.stringify({kind:'native-template-relocation-tables',pins:h.pins,classes:['console','transfer','control'],tables:Object.fromEntries(Object.entries(tables).map(([n,t])=>[n,{words:t.words,bytes:t.bytes.length}])),scope:'Relocation metadata for compiler-copied templates; not BASIC qualification'},null,2)+'\n');
console.log(JSON.stringify(Object.fromEntries(Object.entries(tables).map(([n,t])=>[n,{words:t.words,bytes:t.bytes.length}]))));
