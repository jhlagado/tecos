import { extensions } from './sources.mjs'
// Build BASEC.RTL, the runtime library the compiler copies modules from
// (BZ-22, BZ-25), and src/generated/rtl.inc, the directory the compiler is
// assembled with. Module bytes come only from natively assembled sources:
// the console, transfer and control templates and their native fixup
// tables, and the canonical bytes and fixups in the native numeric,
// arithmetic and floor binding manifests. This tool only packages them.
//
// Library format, version 1: record 0 holds "BZRL", the version byte and
// a 16-bit identity, the first two bytes of the SHA-256 of everything from
// record 1 on. Each module follows as its bytes then its packed fixups
// (the NMSTREAM form). The compiler checks magic, version and identity and
// takes offsets and lengths from rtl.inc, so a library built from other
// sources is refused.
//
// This is the standalone compiler's library, which its receipt holds by hash.
// compiler.mjs takes the same modules from here and adds those of BASEC, then
// writes its own library over this one.
import assert from 'node:assert/strict';
import {readFileSync,realpathSync,writeFileSync,readdirSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {encodeFixups} from './numeric-binding-format.mjs';
import {verifyLogicSources} from './logic-provenance.mjs';

// A stale logic manifest would package old module bytes: refuse it.
verifyLogicSources(JSON.parse(readFileSync(new URL('../test/logic-binding.json',import.meta.url))),p=>readFileSync(new URL('../'+p,import.meta.url)));
const sha=b=>createHash('sha256').update(b).digest('hex');
const gen=f=>readFileSync(new URL('../src/generated/'+f,import.meta.url),'utf8');
const json=f=>JSON.parse(readFileSync(new URL('../test/'+f,import.meta.url)));
function include(file,label){
 const text=gen(file),symbols={};
 for(const m of text.matchAll(/^(\w+) EQU \$([0-9A-F]+)$/gm))symbols[m[1]]=parseInt(m[2],16);
 const at=text.indexOf(label+':');assert.ok(at>=0,file+' '+label);
 const bytes=[];for(const line of text.slice(at).split('\n').slice(1)){if(!line.startsWith('  DB '))break;for(const b of line.slice(5).split(','))bytes.push(parseInt(b.slice(1),16));}
 return{symbols,bytes:Buffer.from(bytes)};
}
const con=include('runtime.inc','RTDATA'),go=include('goto.inc','GODATA'),ct=include('control.inc','CTDATA');
const fix=n=>include('rtfix.inc',n).bytes;
const numeric=json('numeric-binding.json'),arithmetic=json('arithmetic-binding.json'),floor=json('floor-binding.json'),logic=json('logic-binding.json');
const group=(m,n)=>{const g=m.groups.find(g=>g.name===n);assert.ok(g,n);return g;};
const packed=g=>encodeFixups(g.fixups,g.bytes,g.classes.length);
const canon=g=>{const b=Buffer.from(g.canonicalBytesHex,'hex');assert.equal(b.length,g.bytes);assert.equal(sha(b),g.sha256);return b;};

// Emission order; the compiler copies a selected subset in this order.
export const modules=[
 ['CON','console after its leading JP',con.bytes.subarray(3),fix('RT_FIX')],
 ['GO','transfer and error raising',go.bytes,fix('GO_FIX')],
 ['CT','GOSUB and RETURN control',ct.bytes,fix('CT_FIX')],
 ['NF','decimal display formatter',canon(group(numeric,'formatter')),packed(group(numeric,'formatter'))],
 ['AL','checked f32 loader',canon(group(arithmetic,'loader')),packed(group(arithmetic,'loader'))],
 ['AU','unary arithmetic',canon(group(arithmetic,'unary')),packed(group(arithmetic,'unary'))],
 ['AC','arithmetic core',canon(group(arithmetic,'core')),packed(group(arithmetic,'core'))],
 ['AB','binary arithmetic adapter',canon(group(arithmetic,'binary')),packed(group(arithmetic,'binary'))],
 ['IF','INT floor',canon(floor.group),encodeFixups(floor.group.fixups,floor.group.bytes,floor.group.classes.length)],
 ['CM','numeric relations',canon(group(logic,'cmp')),packed(group(logic,'cmp'))],
 ['I6','signed 16-bit conversions',canon(group(logic,'i16')),packed(group(logic,'i16'))],
 ['LG','NOT, AND and OR',canon(group(logic,'log')),packed(group(logic,'log'))],
 ['FR','FOR and NEXT frames',canon(group(logic,'for')),packed(group(logic,'for'))],
 ['AR','arrays',canon(group(logic,'arr')),packed(group(logic,'arr'))],
 ['SR','strings',canon(group(logic,'str')),packed(group(logic,'str'))],
 ['DV','VAL decimal parser',canon(group(logic,'dec')),packed(group(logic,'dec'))],
 ['DT','DATA and READ',canon(group(logic,'dt')),packed(group(logic,'dt'))],
 ['IN','numeric INPUT and GET',canon(group(logic,'in')),packed(group(logic,'in'))],
 ['IS','string INPUT and GET',canon(group(logic,'ins')),packed(group(logic,'ins'))],
 ['FN','DEF FN calls',canon(group(logic,'fn')),packed(group(logic,'fn'))],
 ['MF','maths functions except RND',canon(group(logic,'mf')),packed(group(logic,'mf'))],
 ['RN','RND alone',canon(group(logic,'rnd')),packed(group(logic,'rnd'))],
 ['WD','integer values in expressions',canon(group(logic,'wrd')),packed(group(logic,'wrd'))],
];
// Pack modules: an identifier, what it is, its bytes and its fixups, which end
// with a zero. After those a module may have a list of changes, whose last byte
// is their count, so that the last byte of a module without one is 0.
export function pack(modules){
 const parts=[],dir=[];let offset=128;
 for(const [id,what,bytes,fixups,changes=Buffer.alloc(0)] of modules){assert.equal(fixups.at(-1),0,id+' fixups end');const total=bytes.length+fixups.length+changes.length;dir.push({id,what,offset,bytes:bytes.length,total});parts.push(bytes,fixups,changes);offset+=total;}
 const body=Buffer.concat(parts);assert.ok(128+body.length<32768,'library offsets fit 15 bits');
 const identity=parseInt(sha(body).slice(0,4),16);
 const header=Buffer.alloc(128);header.write('BZRL',0,'ascii');header[4]=1;header.writeUInt16LE(identity,5);
 const library=Buffer.concat([header,body]),records=Buffer.alloc(Math.ceil(library.length/128)*128,0x1a);library.copy(records);
 return{records,identity,dir,logicalBytes:library.length};
}
const {records,identity,dir,logicalBytes}=pack(modules);

export const hex=v=>'$'+v.toString(16).toUpperCase();
let text='; Runtime library directory for BAZC.RTL.\n; Generated by build-rtl.mjs. Edit the\n; runtime sources, not these lines.\n\n';
text+='; Library SHA256:\n; '+sha(records).slice(0,32)+'\n; '+sha(records).slice(32)+'\n\n';
text+=`RL_ID     EQU   ${hex(identity)}\n\n`;
// Template symbols the compiler emits addresses from, at template origins.
for(const [n,v] of Object.entries(con.symbols))text+=`${n} EQU ${hex(v)}\n`;
for(const [n,v] of Object.entries(go.symbols))text+=`${n} EQU ${hex(v)}\n`;
for(const [n,v] of Object.entries(ct.symbols))text+=`${n} EQU ${hex(v)}\n`;
const lens={RN_LEN:group(logic,'rnd').bytes,RN_ENT:group(logic,'rnd').exports.RN_FN,IS_LEN:group(logic,'ins').bytes,MF_LEN:group(logic,'mf').bytes,MF_ENT:group(logic,'mf').exports.MF_FN,MF_PWR:group(logic,'mf').exports.MF_POW,FN_LEN:group(logic,'fn').bytes,FN_ENT:group(logic,'fn').exports.FN_CALL,IN_LEN:group(logic,'in').bytes,IN_BEG:group(logic,'in').exports.IN_START,IN_ITM:group(logic,'in').exports.IN_ITEM,IN_FIN:group(logic,'in').exports.IN_END,IN_KEY:group(logic,'in').exports.IN_GET,DT_LEN:group(logic,'dt').bytes,DT_INIT:group(logic,'dt').exports.DT_INIT,DT_REST:group(logic,'dt').exports.DT_REST,DT_READ:group(logic,'dt').exports.DT_READ,DV_LEN:group(logic,'dec').bytes,DV_DEC:group(logic,'dec').exports.F32DEC,SR_MAKE:group(logic,'str').exports.ST_MAKE,SR_LEN:group(logic,'str').bytes,SR_INIT:group(logic,'str').exports.ST_INIT,SR_CAT:group(logic,'str').exports.ST_CAT,SR_CMP:group(logic,'str').exports.ST_CMP,SR_SLN:group(logic,'str').exports.ST_LEN,SR_ASC:group(logic,'str').exports.ST_ASC,SR_CHR:group(logic,'str').exports.ST_CHR,SR_STG:group(logic,'str').exports.ST_STG,SR_KEY:group(logic,'str').exports.ST_KEY,SR_BYT:group(logic,'str').exports.ST_BYTE,SR_SUB:group(logic,'str').exports.ST_SUB,AR_LEN:group(logic,'arr').bytes,AR_DIM:group(logic,'arr').exports.AR_DIM,AR_GET:group(logic,'arr').exports.AR_GET,AR_ADR:group(logic,'arr').exports.AR_ADR,AR_ONE:group(logic,'arr').exports.AR_ONE,AR_TWO:group(logic,'arr').exports.AR_TWO,AR_SBS:group(logic,'arr').exports.AR_SUB,FR_LEN:group(logic,'for').bytes,FR_LIM:group(logic,'for').exports.FORLIM,FR_CON:group(logic,'for').exports.FORCONST,FR_PSH:group(logic,'for').exports.FORPUSH,FR_PSI:group(logic,'for').exports.FORPUSHI,FR_PSW:group(logic,'for').exports.FORPUSHW,FR_NXT:group(logic,'for').exports.FORNEXT,CM_LEN:group(logic,'cmp').bytes,I6_LEN:group(logic,'i16').bytes,LG_LEN:group(logic,'log').bytes,I6_TOI:group(logic,'i16').exports.F32I16,I6_ADR:group(logic,'i16').exports.F32ADR,I6_TOF:group(logic,'i16').exports.I16F32,I6_PUB:group(logic,'i16').exports.I16PUB,I6_MUL:group(logic,'i16').exports.I16MUL,I6_DIV:group(logic,'i16').exports.I16DIV,I6_IDV:group(logic,'i16').exports.I16IDV,I6_MOD:group(logic,'i16').exports.I16MOD,I6_IDM:group(logic,'i16').exports.F32IDM,I6_HEX:group(logic,'i16').exports.F32HEX,AL_LEN:group(arithmetic,'loader').bytes,AU_LEN:group(arithmetic,'unary').bytes,AC_LEN:group(arithmetic,'core').bytes,AB_LEN:group(arithmetic,'binary').bytes,IF_LEN:floor.group.bytes};
{const w=group(logic,'wrd');Object.assign(lens,{WO_OP:w.exports.WD_OP,WO_F32:w.exports.WD_F32,WO_INT:w.exports.WD_INT,WO_NEG:w.exports.WD_NEG,WO_NOT:w.exports.WD_NOT,WO_PUB:w.exports.WD_PUB,WO_LIT:w.exports.WD_LIT,WO_SUB:w.exports.WD_SUB,WO_ELM:w.exports.WD_ELM});}
for(const [n,v] of Object.entries(lens))text+=`${n} EQU ${hex(v)}\n`;
// Canonical class bases: library code is bound to these addresses.
const cb={CB_WIDE:numeric.canonicalBindings.wide,CB_FMT:numeric.canonicalBindings.formatter,CB_WORK:numeric.canonicalBindings.work,CB_QTY:numeric.canonicalBindings.quantity,CB_LOAD:arithmetic.canonicalBindings.loader,CB_CORE:arithmetic.canonicalBindings.core,CB_DIV:arithmetic.canonicalBindings.division,CB_OV:arithmetic.canonicalBindings.overflow,CB_FLOOR:floor.canonicalBindings.floor,CB_CMP:logic.canonicalBindings.cmp,CB_I16:logic.canonicalBindings.i16,CB_LOG:logic.canonicalBindings.log,CB_LWORK:logic.canonicalBindings.work,CB_FOR:logic.canonicalBindings.for,CB_ARR:logic.canonicalBindings.arr,CB_STR:logic.canonicalBindings.str,CB_DEC:logic.canonicalBindings.dec,CB_DWORK:logic.canonicalBindings.dwork,CB_DT:logic.canonicalBindings.dt,CB_IN:logic.canonicalBindings.in,CB_FN:logic.canonicalBindings.fn,CB_MF:logic.canonicalBindings.mf,CB_RND:logic.canonicalBindings.rnd,CB_BIN:arithmetic.canonicalBindings.binary};
assert.equal(logic.canonicalBindings.loader,arithmetic.canonicalBindings.loader);assert.equal(logic.canonicalBindings.quantity,numeric.canonicalBindings.quantity);assert.equal(logic.canonicalBindings.floor,floor.canonicalBindings.floor);
assert.equal(arithmetic.canonicalBindings.work,numeric.canonicalBindings.work);assert.equal(arithmetic.canonicalBindings.quantity,numeric.canonicalBindings.quantity);assert.equal(floor.canonicalBindings.quantity,numeric.canonicalBindings.quantity);
cb.CB_UNA=arithmetic.canonicalBindings.unary;cb.CB_WRD=logic.canonicalBindings.wrd;
for(const [n,v] of Object.entries(cb))text+=`${n} EQU ${hex(v)}\n`;
text+='\n; Each module: library offset, bytes plus\n; fixups, then bytes alone.\n\n';
export const directory=dir=>dir.map(d=>`RL_${d.id}:\n  DW ${hex(d.offset)},${hex(d.total)},${hex(d.bytes)}\n`).join('');
text+=directory(dir);
// A symbol no compiler source names is written as a comment, which the
// build tools still read, so TAS spends no symbol space on it.
const srcDir=new URL('../src/compiler/',import.meta.url),used=readdirSync(srcDir).filter(f=>f.endsWith('.asm')&&!extensions.includes(f)).map(f=>readFileSync(new URL(f,srcDir),'latin1')).join('\n');
text=text.replace(/^([A-Z][A-Z0-9_]*) EQU /gm,(line,name)=>new RegExp('\\b'+name+'\\b').test(used)?line:'; '+line);
if(realpathSync(process.argv[1])===fileURLToPath(import.meta.url)){
 const [libraryOut,includeOut=new URL('../src/generated/rtl.inc',import.meta.url)]=process.argv.slice(2);
 assert.ok(libraryOut,'usage: build-rtl.mjs BASEC.RTL [rtl.inc]');
 writeFileSync(libraryOut,records);writeFileSync(includeOut,text);
 console.log(JSON.stringify({libraryBytes:records.length,logicalBytes,identity:hex(identity),modules:dir.map(d=>({id:d.id,bytes:d.bytes,fixupBytes:d.total-d.bytes}))}));
}
