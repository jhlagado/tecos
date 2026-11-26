// Generate src/generated/bazrt.inc: the runtime image BAZ, the
// interpreter, runs its programs with. It is the compiled runtime,
// bound as BAZA binds it into a program, so a program means the same
// under both: the console template and the transfer module at their
// own origins from 0100h, then the error hooks and the numeric modules,
// in the order and with the bindings tools/expression-artifact.mjs
// checks for a compiled program. Only bytes are placed here; every one
// comes from a native template or a native binding manifest.
// Usage: prepare-baz-runtime.mjs [OUT.inc]
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {bindGroup} from './expression-artifact.mjs';
import {boundArithmeticGroup} from './arithmetic-binding-format.mjs';
import {boundFloor} from './floor-binding-format.mjs';

const out=process.argv[2]||new URL('../src/generated/bazrt.inc',import.meta.url);
const gen=f=>readFileSync(new URL('../src/generated/'+f,import.meta.url),'utf8');
const json=f=>JSON.parse(readFileSync(new URL('../test/'+f,import.meta.url)));
const sha=b=>createHash('sha256').update(b).digest('hex');

// A generated template: its EQUs and the bytes after its label.
function template(file,label){
 const text=gen(file),symbols={};
 for(const m of text.matchAll(/^(\w+) EQU \$([0-9A-F]+)$/gm))symbols[m[1]]=parseInt(m[2],16);
 const at=text.indexOf(label+':');assert.ok(at>=0,file+' '+label);
 const bytes=[];for(const line of text.slice(at).split('\n').slice(1)){if(!line.startsWith('  DB '))break;for(const b of line.slice(5).split(','))bytes.push(parseInt(b.slice(1),16));}
 return{symbols,bytes:Buffer.from(bytes)};
}
const con=template('runtime.inc','RTDATA'),go=template('goto.inc','GODATA'),ct=template('control.inc','CTDATA');
const numeric=json('numeric-binding.json'),arithmetic=json('arithmetic-binding.json'),floor=json('floor-binding.json'),logic=json('logic-binding.json');
const C=con.symbols,G=go.symbols,T=ct.symbols;

// The image from 0100h: the console template, then the transfer module
// at its own origin, each with delta 0, so neither needs relocating.
const image=Buffer.alloc(0x10000);let top=0x100;
const put=(at,bytes)=>{bytes.copy(image,at);top=Math.max(top,at+bytes.length);};
put(0x100,con.bytes);
assert.equal(0x100+C.RTLEN,G.GOTOADDR,'the transfer module follows the console');
put(G.GOTOADDR,go.bytes);
// The control module, for GOSUB and FOR frames, at its own origin too.
// Its startup ends by jumping to CTAPP, the program's code in a compiled
// program: here a RET, so BAZ can call CT_BOOT and come back.
assert.equal(G.GOAPP,T.CT_BOOT,'the control module follows the transfer module');
put(T.CT_BOOT,ct.bytes);
assert.equal(T.CT_BOOT+T.CTLEN,T.CT_APP,'CTAPP ends the control module');
put(T.CT_APP,Buffer.from([0xc9]));
let next=T.CT_APP+1;
const word=n=>[n&255,n>>8];

// The error hooks, as BAZA emits them: LD HL,(line), LD DE,message,
// LD B,length, JP GORAIS, then the message.
const a={};
const hook=(name,message)=>{a[name]=next;const text=Buffer.from(message,'ascii');put(next,Buffer.concat([Buffer.from([0x2a,...word(C.RT_CTX),0x11,...word(next+11),0x06,text.length,0xc3,...word(G.GORAIS)]),text]));next+=11+text.length;};
hook('quantity','?ILLEGAL QUANTITY ERROR IN ');
hook('division','?DIVISION BY ZERO ERROR IN ');
hook('overflow','?OVERFLOW ERROR IN ');

// The numeric display: the wide arithmetic, the formatter and its work.
a.wide=next;next+=147;a.formatter=next;next+=769;a.formatterWork=next;next+=128;
for(const g of numeric.groups){const bases={wide:a.wide,formatter:a.formatter,work:a.formatterWork,quantity:a.quantity};const b=Buffer.from(g.canonicalBytesHex,'hex');for(const f of g.fixups)b.writeUInt16LE((b.readUInt16LE(f.offset)+bases[f.class]-numeric.canonicalBindings[f.class])&65535,f.offset);put(bases[g.name],b);}

// The arithmetic: loader, unary, core, binary and the core's work.
a.loader=next;next+=34;a.unary=next;next+=65;a.core=next;next+=742;a.binary=next;next+=75;a.work=next;next+=24;
for(const name of ['loader','unary','core','binary']){const g=arithmetic.groups.find(g=>g.name===name);put(a[name],boundArithmeticGroup(g,a,arithmetic));}

// INT's floor, then the comparison, conversions and logic modules.
a.floor=next;next+=121;put(a.floor,boundFloor(floor.group,{floor:a.floor,quantity:a.quantity},floor));
const lg=n=>logic.groups.find(g=>g.name===n);
const zero={...logic.canonicalBindings,console:0,transfer:0,control:0};
a.cmp=next;next+=lg('cmp').bytes;put(a.cmp,bindGroup(lg('cmp'),{cmp:a.cmp,loader:a.loader,quantity:a.quantity},logic.canonicalBindings));
a.i16=next;next+=lg('i16').bytes;put(a.i16,bindGroup(lg('i16'),{i16:a.i16,floor:a.floor,quantity:a.quantity,console:0},zero));
a.log=next;next+=lg('log').bytes;a.logWork=next;next+=4;put(a.log,bindGroup(lg('log'),{log:a.log,i16:a.i16,work:a.logWork,quantity:a.quantity},logic.canonicalBindings));

// FOR and NEXT, with the console, transfer and control modules at
// their own origins.
a.for=next;next+=lg('for').bytes;put(a.for,bindGroup(lg('for'),{for:a.for,console:0,transfer:0,control:0,binary:a.binary,cmp:a.cmp,i16:a.i16},zero));

// The strings and their collector.
a.str=next;next+=lg('str').bytes;put(a.str,bindGroup(lg('str'),{str:a.str,console:0,transfer:0},zero));

// DEF FN's calls.
a.fn=next;next+=lg('fn').bytes;put(a.fn,bindGroup(lg('fn'),{fn:a.fn,console:0,transfer:0},zero));

// The arrays, whose blocks the collector also walks.
a.arr=next;next+=lg('arr').bytes;put(a.arr,bindGroup(lg('arr'),{arr:a.arr,i16:a.i16,console:0,transfer:0},zero));

// RND. The maths functions and ^ are not in this image:
// tools/build-baz.mjs binds that module at the end of BAZ.COM, with the
// bases MFBINARY, MFFLOOR and MFI16 given below, so that a program
// that uses none of it can run without it.
a.rnd=next;next+=lg('rnd').bytes;put(a.rnd,bindGroup(lg('rnd'),{rnd:a.rnd,console:0,binary:a.binary,floor:a.floor},{...logic.canonicalBindings,console:0}));

// The decimal parser, for numbers kept as text, and its work.
a.dec=next;next+=lg('dec').bytes;a.dwork=next;next+=400;put(a.dec,bindGroup(lg('dec'),{dec:a.dec,dwork:a.dwork,console:0,transfer:0},zero));

// INPUT and GET, with the decimal parser and the string module.
a.in=next;next+=lg('in').bytes;put(a.in,bindGroup(lg('in'),{in:a.in,console:0,dec:a.dec,str:a.str,transfer:0},zero));

// Integer values in expressions, with the f32 operations they fall
// back to.
a.wrd=next;next+=lg('wrd').bytes;put(a.wrd,bindGroup(lg('wrd'),{wrd:a.wrd,console:0,binary:a.binary,unary:a.unary,cmp:a.cmp,log:a.log,i16:a.i16},zero));
top=Math.max(top,next);

// RSTSWAP is not exported, but BSAFE, which is, begins by calling it.
assert.equal(image[C.RT_BDS],0xcd,'BSAFE begins with CALL RSTSWAP');
const rstswap=image[C.RT_BDS+1]|image[C.RT_BDS+2]<<8;

// BAZ's TED.ERR hooks jump over the first instructions of GORAIS and
// RT_FAIL, so those must stay what BAZ copies and replaces: PUSH HL and
// LD HL,(nn), four bytes, and CALL RSTSWAP.
assert.deepEqual([image[G.GORAIS],image[G.GORAIS+1]],[0xe5,0x2a],'GORAIS begins PUSH HL, LD HL,(nn)');
assert.deepEqual([...image.subarray(C.RT_FAIL,C.RT_FAIL+3)],[0xcd,rstswap&255,rstswap>>8],'RT_FAIL begins CALL RSTSWAP');

// The entry points BAZ calls.
const entries={RT_RSW:rstswap,
 RT_PRINT:C.RT_PRINT,RT_EOL:C.RT_EOL,RT_CTX:C.RT_CTX,RT_COL:C.RT_COL,RT_FAIL:C.RT_FAIL,RT_EXIT:C.RT_EXIT,RT_BDS:C.RT_BDS,
 RT_EVB:0x100+C.RT_EVB,GORAIS:G.GORAIS,GOTRAP:G.GOTRAP,GOERRF:G.GOERRF,GOERLF:G.GOERLF,GOWRDF:G.GOWRDF,
 F32FMT:a.formatter+numeric.groups.find(g=>g.name==='formatter').exports.F32FMT,
 F32LOAD:a.loader,F32UNA:a.unary,F32BIN:a.binary,F32FLO:a.floor,
 F32CMP:a.cmp+lg('cmp').exports.F32CMP,F32I16:a.i16+lg('i16').exports.F32I16,F32ADR:a.i16+lg('i16').exports.F32ADR,F32HEX:a.i16+lg('i16').exports.F32HEX,I16F32:a.i16+lg('i16').exports.I16F32,
 F32LOG:a.log+lg('log').exports.F32LOG,F32DEC:a.dec+lg('dec').exports.F32DEC,DWORK:a.dwork,
 F32IDM:a.i16+lg('i16').exports.F32IDM,
 I16MUL:a.i16+lg('i16').exports.I16MUL,I16DIV:a.i16+lg('i16').exports.I16DIV,I16IDV:a.i16+lg('i16').exports.I16IDV,I16MOD:a.i16+lg('i16').exports.I16MOD,
 ...Object.fromEntries(Object.entries(lg('str').exports).map(([k,v])=>[k,a.str+v])),
 FN_CALL:a.fn+lg('fn').exports.FN_CALL,
 ...Object.fromEntries(Object.entries(lg('wrd').exports).map(([k,v])=>[k,a.wrd+v])),
 ...Object.fromEntries(Object.entries(lg('in').exports).map(([k,v])=>[k,a.in+v])),
 ...Object.fromEntries(Object.entries(lg('arr').exports).map(([k,v])=>[k,a.arr+v])),
 MFBINARY:a.binary,MFFLOOR:a.floor,MFI16:a.i16,RN_FN:a.rnd+lg('rnd').exports.RN_FN,
 CT_BOOT:T.CT_BOOT,CT_PSR:T.CT_PSR,CT_RET:T.CT_RET,CT_NEXT:T.CT_NEXT,
 FORLIM:a.for+lg('for').exports.FORLIM,FORPUSH:a.for+lg('for').exports.FORPUSH,FORPUSHI:a.for+lg('for').exports.FORPUSHI,FORNEXT:a.for+lg('for').exports.FORNEXT,QHOOK:a.quantity,DHOOK:a.division,OHOOK:a.overflow,
 BZRTEND:top};
for(const [k,v]of Object.entries(entries))assert.ok(Number.isInteger(v)&&v>=0&&v<0x10000,k);

// The text: EQUs, then the image's bytes from 0103h, after BAZ's own JP
// at 0100h, to its end.
const body=image.subarray(0x103,top);
let text='; BAZ\'s runtime image, generated by\n; tools/prepare-baz-runtime.mjs from\n; the native templates and manifests.\n; Edit those sources, not these bytes.\n\n';
text+='; Image SHA256:\n; '+sha(body).slice(0,32)+'\n; '+sha(body).slice(32)+'\n\n';
for(const [k,v]of Object.entries(entries))text+=`${k.padEnd(9)} EQU   $${v.toString(16).toUpperCase().padStart(4,'0')}\n`;
text+='\nBZRTIMG:\n';
for(let i=0;i<body.length;i+=8)text+='  DB '+[...body.subarray(i,i+8)].map(b=>'$'+b.toString(16).padStart(2,'0').toUpperCase()).join(',')+'\n';
writeFileSync(out,text);
console.log(JSON.stringify({bytes:body.length+3,end:'$'+top.toString(16),sha256:sha(body)}));
