// Execute the native header parser against independently specified outcomes.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness,sha} from './tecos-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';
const [root,packet,out]=process.argv.slice(2);await checkAssemblyStyle(root);
const h=await createHarness(root,packet),source=readFileSync(new URL('../test/programs/edline.asm',import.meta.url),'utf8'),library=readFileSync(new URL('../src/compiler/editor.asm',import.meta.url),'utf8');
const a=h.assemble(source,'EDLINE',{'EDITOR.ASM':library}),b=h.assemble(source,'EDLINE',{'EDITOR.ASM':library});assert.deepEqual(a.bytes,b.bytes);const tag=Buffer.from(a.bytes).indexOf('BZED');assert.ok(tag>0);const names=['MAIN','TICK','CHECK','INPUT'],sym=Object.fromEntries(names.map((n,i)=>[n,a.bytes[tag+4+i*2]|a.bytes[tag+5+i*2]<<8]));
const cases=[
 ['',2,0],['   ',2,0],['0',0,0,0,''],['63999  ',0,0,63999,''],['10PRINT "A"',1,0,10,'PRINT "A"'],['1 0 PRINT "A"',1,0,10,'PRINT "A"'],['0 0 1 0',0,0,10,''],['1 2 3 4 5 6',2,1],['64000 END',2,1],['65535 END',2,1],['65536 END',2,1],['9999999999 END',2,1],['-1 END',2,1],['+1 END',2,1],['PRINT "X"',2,1],['\t10 END',1,0,10,'END'],['10\tPRINT "X"',1,0,10,'PRINT "X"'],['1\t0 PRINT "X"',1,0,10,'PRINT "X"'],['10.5',1,0,10,'.5'],['10:END',1,0,10,':END'],['10 "x Y"',1,0,10,'"x Y"'],['0'.repeat(255),0,0,0,''],['0'.repeat(249)+'63999 ',0,0,63999,'']
];
let state=0xa913ca37;for(let i=0;i<256;i++){state=(Math.imul(state,1664525)+1013904223)>>>0;const n=state%64000,body='PRINT "'+i+'"',digits=String(n).split('').join(i%2?' ':'');cases.push([' '.repeat(i%4)+digits+' '+body,1,0,n,body]);}
const m=h.boot(a.image);m.type('EDLINE\r');m.runUntil(()=>m.pc===sym.TICK,20000000,'native parser entry');let calls=0,cycles=0;const rows=[];
for(const [text,result,carry,line,body]of cases){
 assert.ok(text.length<=255);const bytes=Buffer.alloc(256,0x5a);bytes.write(text,'latin1');bytes[text.length]=0;for(let i=0;i<256;i++)m.write(sym.INPUT+i,bytes[i]);
 const start=m.cycles;m.runUntil(()=>m.pc===sym.CHECK,1000000,'native header result');cycles+=m.cycles-start;const c=m.cpu.cpu;assert.equal(c.a,result,JSON.stringify(text)+' result');assert.equal(c.flags.C,carry,JSON.stringify(text)+' carry');assert.equal(c.sp,0x3100,'balanced stack');if(line!==undefined){assert.equal(c.d*256+c.e,line);assert.equal(c.h*256+c.l,sym.INPUT+text.length-body.length,'first body byte');}
 assert.deepEqual(Buffer.from(Array.from({length:256},(_,i)=>m.read(sym.INPUT+i))),bytes,'input unchanged');assert.deepEqual(m.violations,[]);rows.push({text,result,carry,line,body});calls++;m.step();m.runUntil(()=>m.pc===sym.TICK,10000,'next supplied line');
}
writeFileSync(out,JSON.stringify({kind:'native-editor-line-header-component',pins:h.pins,nativeArtifactSha256:sha(a.bytes),sourceSha256:sha(Buffer.from(library)),reproducibleNativeBuilds:true,cases:calls,cycles,rows,reference:'C64 BASIC code1.s main1 and code5.s linget/CHRGET; spaces join digits; approved ASCII profile also treats TAB as space (historical difference)',scope:'Native TAS-built component; no statement parsing, Baza compilation or complete normalization claim.'},null,2)+'\n');console.log(JSON.stringify({cases:calls,result:'pass'}));
