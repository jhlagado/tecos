// Prepare the BZ5 library modules: F32CMP, the signed 16-bit conversions
// and F32LOG. Native TAS assembles each at its canonical base and again with
// its own base or one import class moved by 100h; the words that follow are
// its fixups. The conversions are the F32I16/I16F32 text of f32int.asm,
// which the floor module already supplies the rest of. The manifest has the
// same form as the other binding manifests, so build-rtl.mjs packs it.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tecos-harness.mjs';
import {logicSourceHashes} from './logic-provenance.mjs';

const [root,packet,out]=process.argv.slice(2);
assert.ok(root&&packet&&out,'usage: prepare-logic-binding.mjs TECOS_ROOT PACKET_OUTPUT test/logic-binding.json');
const h=await createHarness(root,packet);
const f32=n=>readFileSync(new URL('../src/runtime/f32/'+n,import.meta.url),'utf8');
const floor=JSON.parse(readFileSync(new URL('../test/floor-binding.json',import.meta.url))),arith=JSON.parse(readFileSync(new URL('../test/arithmetic-binding.json',import.meta.url))),numeric=JSON.parse(readFileSync(new URL('../test/numeric-binding.json',import.meta.url)));
const hex=v=>'$'+v.toString(16).toUpperCase();

// The conversions, without the floor entry and operations they share.
const int=f32('f32int.asm'),from=int.indexOf('%include "FLOORENT.ASM"\n'),to=int.indexOf('%include "FLOOROPS.ASM"\n');
assert.ok(from>=0&&to>from,'f32int.asm layout');
const i16text=int.slice(from+'%include "FLOORENT.ASM"\n'.length,to);

const canon={cmp:0x2000,i16:0x2400,log:0x2800,for:0x2C00,arr:0x3400,str:0x3C00,dec:0x4400,dwork:0x6400,dt:0x5000,in:0x5400,fn:0x5800,mf:0x5C00,rnd:0x6800,wrd:0x7000,work:0x6100,loader:arith.canonicalBindings.loader,quantity:numeric.canonicalBindings.quantity,floor:floor.canonicalBindings.floor};
const floorExports=floor.group.exports;
function assemble(name,text,base,imports){
 const inc=Object.entries(imports).map(([n,v])=>`${n} EQU ${hex(v)}`).join('\n')+'\n';
 const wrapper=`%include "IMPORTS.INC"\n  ORG $0100\n  DS ${hex(base)}-$0100\n%include "MODULE.ASM"\nMODEND:\n  DB "BZMK"\n`;
 const a=h.assemble(wrapper,'LM'+name.toUpperCase(),{'IMPORTS.INC':inc,'MODULE.ASM':text});
 const start=base-0x100,end=Buffer.from(a.bytes).indexOf('BZMK',start);assert.ok(end>start&&a.bytes.slice(0,start).every(x=>x===0));
 return Buffer.from(a.bytes.slice(start,end));
}
function moved(a,b){assert.equal(a.length,b.length);const w=[];for(let i=0;i<a.length;i++){if(a[i]===b[i])continue;assert.ok(i>0&&b[i]===((a[i]+1)&255)&&a[i-1]===b[i-1],'whole words only at '+i);w.push(i-1);}return w;}
function exportsOf(text,base,imports,name){
 // Offsets of each public entry, from the assembler's own symbol values.
 const labels=[...text.matchAll(/^([A-Z][A-Z0-9_]*):/gm)].map(m=>m[1]).filter(l=>/^(F32CMP|F32LOG|F32I16|F32ADR|I16F32|I16PUB|I16MUL|I16DIV|I16IDV|I16MOD|F32IDM|F32HEX|FORLIM|FORCONST|FORPUSH|FORPUSHI|FORPUSHW|FORNEXT|AR_DIM|AR_GET|AR_ADR|AR_ONE|AR_TWO|AR_SUB|ST_INIT|ST_CAT|ST_CMP|ST_LEN|ST_ASC|ST_CHR|ST_STG|ST_KEY|ST_SUB|ST_MAKE|F32DEC|DT_INIT|DT_REST|DT_READ|ST_BYTE|IN_START|IN_ITEM|IN_END|IN_GET|FN_CALL|MF_FN|MF_POW|RN_FN|WD_OP|WD_F32|WD_INT|WD_NEG|WD_NOT|WD_PUB|WD_LIT|WD_SUB|WD_ELM)$/.test(l));
 const inc=Object.entries(imports).map(([n,v])=>`${n} EQU ${hex(v)}`).join('\n')+'\n';
 const wrapper=`%include "IMPORTS.INC"\n  ORG $0100\n  DS ${hex(base)}-$0100\n%include "MODULE.ASM"\n  DB "BZEX"\n`+labels.map(l=>`  DW ${l}`).join('\n')+'\n';
 const a=h.assemble(wrapper,'LX'+name.toUpperCase(),{'IMPORTS.INC':inc,'MODULE.ASM':text}),at=Buffer.from(a.bytes).indexOf('BZEX');
 return Object.fromEntries(labels.map((l,i)=>[l,(a.bytes[at+4+i*2]|a.bytes[at+5+i*2]<<8)-base]));
}
function group(name,text,classes){
 // classes[0] is the module itself; the rest name import classes.
 const imports={};for(const c of classes.slice(1))Object.assign(imports,c.symbols);
 const shifted=names=>Object.fromEntries(Object.entries(imports).map(([n,v])=>[n,names.includes(n)?v+0x100:v]));
 const base=canon[classes[0].name],home=assemble(name,text,base,imports),fixups=[];
 for(const o of moved(home,assemble(name,text,base+0x100,imports)))fixups.push({offset:o,kind:0,class:classes[0].name});
 classes.slice(1).forEach((c,k)=>{for(const o of moved(home,assemble(name,text,base,shifted(Object.keys(c.symbols)))))fixups.push({offset:o,kind:k+1,class:c.name});});
 fixups.sort((a,b)=>a.offset-b.offset);
 for(let i=1;i<fixups.length;i++)assert.ok(fixups[i].offset>=fixups[i-1].offset+2,'disjoint fixup words in '+name);
 assert.ok(fixups.length===0||fixups.at(-1).offset+2<=home.length);
 const again=assemble(name,text,base,imports);assert.deepEqual(again,home,'repeatable native build of '+name);
 return{name,classes:classes.map(c=>c.name),bytes:home.length,canonicalBytesHex:home.toString('hex'),sha256:sha(home),fixups,exports:exportsOf(text,base,imports,name)};
}
const qty={name:'quantity',symbols:{TRAP_IQ:canon.quantity}};
const cmp=group('cmp',f32('f32cmp.asm'),[{name:'cmp'},{name:'loader',symbols:{F32LOAD:canon.loader+arith.groups.find(g=>g.name==='loader').exports.F32LOAD}},qty]);
// FOR/NEXT, the conversions and others import the templates at their
// own origins, so their console, transfer and control deltas are the
// template module deltas.
const tpl=f=>Object.fromEntries([...readFileSync(new URL('../src/generated/'+f,import.meta.url),'utf8').matchAll(/^(\w+) EQU \$([0-9A-F]+)$/gm)].map(m=>[m[1],parseInt(m[2],16)]));
const con=tpl('runtime.inc'),go=tpl('goto.inc'),ct=tpl('control.inc');
const i16=group('i16',i16text+readFileSync(new URL('../src/runtime/intpub.asm',import.meta.url),'utf8'),[{name:'i16'},{name:'floor',symbols:{FLCALC:canon.floor+floorExports.FLCALC,FLSTORE:canon.floor+floorExports.FLSTORE}},qty,{name:'console',symbols:{RT_CTX:con.RT_CTX}}]);
const log=group('log',f32('f32log.asm'),[{name:'log'},{name:'i16',symbols:{F32I16:canon.i16+i16.exports.F32I16,I16F32:canon.i16+i16.exports.I16F32}},{name:'work',symbols:{LOGWORK:canon.work}},qty]);
canon.binary=arith.canonicalBindings.binary;
canon.unary=arith.canonicalBindings.unary;
const forText=readFileSync(new URL('../src/runtime/fornext.asm',import.meta.url),'utf8');
const fornext=group('for',forText,[{name:'for'},{name:'console',symbols:{RT_CTX:con.RT_CTX}},{name:'transfer',symbols:{GORAIS:go.GORAIS}},{name:'control',symbols:{CT_NEXT:ct.CT_NEXT}},{name:'binary',symbols:{F32BIN:canon.binary+arith.groups.find(g=>g.name==='binary').exports.F32BIN}},{name:'cmp',symbols:{F32CMP:canon.cmp+cmp.exports.F32CMP}},{name:'i16',symbols:{F32I16:canon.i16+i16.exports.F32I16,I16F32:canon.i16+i16.exports.I16F32}}]);
// Arrays import the same templates and the conversions.
const arrText=readFileSync(new URL('../src/runtime/arrays.asm',import.meta.url),'utf8');
const arrays=group('arr',arrText,[{name:'arr'},{name:'console',symbols:{RT_CTX:con.RT_CTX}},{name:'transfer',symbols:{GORAIS:go.GORAIS}},{name:'i16',symbols:{F32I16:canon.i16+i16.exports.F32I16,I16F32:canon.i16+i16.exports.I16F32}}]);
const strText=readFileSync(new URL('../src/runtime/strings.asm',import.meta.url),'utf8');
const strings=group('str',strText,[{name:'str'},{name:'console',symbols:{RT_CTX:con.RT_CTX}},{name:'transfer',symbols:{GORAIS:go.GORAIS}}]);
// VAL's parser: the compiler's decimal kernel with its wide helpers,
// work map and the run-time traps.
const decText=['decwide.asm','decstate.asm','decparse.asm','decf32.asm'].map(f32).join('\n')+'\n'+readFileSync(new URL('../src/runtime/valtrap.asm',import.meta.url),'utf8');
const dec=group('dec',decText,[{name:'dec'},{name:'dwork',symbols:{DWORK:canon.dwork}},{name:'console',symbols:{RT_CTX:con.RT_CTX}},{name:'transfer',symbols:{GORAIS:go.GORAIS}}]);
const dtText=readFileSync(new URL('../src/runtime/rtdata.asm',import.meta.url),'utf8');
const dt=group('dt',dtText,[{name:'dt'},{name:'console',symbols:{RT_CTX:con.RT_CTX}},{name:'transfer',symbols:{GORAIS:go.GORAIS}}]);
const inputSource=readFileSync(new URL('../src/runtime/input.asm',import.meta.url),'utf8');
const inText='INNUMS EQU 1\n'+inputSource;
const input=group('in',inText,[{name:'in'},{name:'console',symbols:{RT_PRINT:con.RT_PRINT,RT_CTX:con.RT_CTX,RT_BDS:con.RT_BDS}},{name:'transfer',symbols:{GORAIS:go.GORAIS}},{name:'str',symbols:{ST_MAKE:canon.str+strings.exports.ST_MAKE,ST_BYTE:canon.str+strings.exports.ST_BYTE}},{name:'dec',symbols:{F32DEC:canon.dec+dec.exports.F32DEC}}]);
// Public INPUT offsets are identical even when its parser is absent.
const inputString=group('ins','INNUMS EQU 0\n'+inputSource,[{name:'in'},{name:'console',symbols:{RT_PRINT:con.RT_PRINT,RT_CTX:con.RT_CTX,RT_BDS:con.RT_BDS}},{name:'transfer',symbols:{GORAIS:go.GORAIS}},{name:'str',symbols:{ST_MAKE:canon.str+strings.exports.ST_MAKE,ST_BYTE:canon.str+strings.exports.ST_BYTE}}]);
assert.deepEqual(inputString.exports,input.exports,'fixed INPUT entry offsets');
const rndText=readFileSync(new URL('../src/runtime/rnd.asm',import.meta.url),'utf8');
const rnd=group('rnd',rndText,[{name:'rnd'},{name:'console',symbols:{RT_CTX:con.RT_CTX}},{name:'binary',symbols:{F32BIN:canon.binary+arith.groups.find(g=>g.name==='binary').exports.F32BIN}},{name:'floor',symbols:{F32FLO:canon.floor+floorExports.F32FLO}}]);
const fnText=readFileSync(new URL('../src/runtime/fncall.asm',import.meta.url),'utf8');
const fncall=group('fn',fnText,[{name:'fn'},{name:'console',symbols:{RT_CTX:con.RT_CTX}},{name:'transfer',symbols:{GORAIS:go.GORAIS}}]);
const mfText=['mathfn.asm','mathfn2.asm'].map(n=>readFileSync(new URL('../src/runtime/'+n,import.meta.url),'utf8')).join('\n');
const mathfn=group('mf',mfText,[{name:'mf'},{name:'console',symbols:{RT_CTX:con.RT_CTX}},{name:'transfer',symbols:{GORAIS:go.GORAIS}},{name:'binary',symbols:{F32BIN:canon.binary+arith.groups.find(g=>g.name==='binary').exports.F32BIN}},{name:'floor',symbols:{F32FLO:canon.floor+floorExports.F32FLO}},{name:'i16',symbols:{F32I16:canon.i16+i16.exports.F32I16,I16F32:canon.i16+i16.exports.I16F32}}]);
// Integer values: the words module, with the f32 operations it falls
// back to and the conversions.
const wrdText=readFileSync(new URL('../src/runtime/words.asm',import.meta.url),'utf8');
const words=group('wrd',wrdText,[{name:'wrd'},{name:'console',symbols:{RT_CTX:con.RT_CTX}},{name:'binary',symbols:{F32BIN:canon.binary+arith.groups.find(g=>g.name==='binary').exports.F32BIN}},{name:'unary',symbols:{F32UNA:canon.unary+arith.groups.find(g=>g.name==='unary').exports.F32UNA}},{name:'cmp',symbols:{F32CMP:canon.cmp+cmp.exports.F32CMP}},{name:'log',symbols:{F32LOG:canon.log+log.exports.F32LOG}},{name:'i16',symbols:{F32I16:canon.i16+i16.exports.F32I16,I16F32:canon.i16+i16.exports.I16F32,I16IDV:canon.i16+i16.exports.I16IDV,I16MOD:canon.i16+i16.exports.I16MOD,F32IDM:canon.i16+i16.exports.F32IDM}}]);
const sources=['f32cmp.asm','f32int.asm','f32log.asm'];
const manifest={pins:h.pins,sourceHashes:logicSourceHashes(p=>readFileSync(new URL('../'+p,import.meta.url))),canonicalBindings:canon,groups:[cmp,i16,log,fornext,arrays,strings,dec,dt,input,inputString,fncall,mathfn,rnd,words],workBytes:4,scope:'Native TAS-derived canonical bytes and fixups for comparison, signed16 conversion and Boolean library modules'};
writeFileSync(out,JSON.stringify(manifest,null,2)+'\n');
console.log(JSON.stringify(manifest.groups.map(g=>({name:g.name,bytes:g.bytes,fixups:g.fixups.length,exports:g.exports}))));
