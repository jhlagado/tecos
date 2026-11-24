// Read-only review probes: inject BDOS failures into a temporary host shim.
// These record known defects; they do not assert that the defects are desirable.
import {readFileSync,writeFileSync,mkdtempSync,rmSync} from 'node:fs';
import {fileURLToPath,pathToFileURL} from 'node:url';
import {dirname,resolve} from 'node:path';
import {assemble} from '../tas.mjs';
const root=resolve(dirname(fileURLToPath(import.meta.url)), '../..');
const dir=mkdtempSync('/tmp/tas-review-');
const source=readFileSync(resolve(root,'tools/tas.mjs'),'utf8').replace('const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");',`const ROOT = ${JSON.stringify(root)};`);
async function harness(name,change){const p=dir+'/'+name+'.mjs';writeFileSync(p,change(source));return (await import(pathToFileURL(p))).assemble;}
const ren=await harness('rename',s=>s.replace('case 23: { const bytes', 'case 23: result=255; break;\n      case 123: { const bytes'));
const read=await harness('read',s=>s.replace('if (failRead({ name, offset }) || offset + RECORD > file.length) result = 1;', 'if (failRead({name,offset})) result=255; else if(offset+RECORD>file.length) result=1;'));
const hostile=await harness('hostile',s=>s.replace('cpu.a = result;','if(cpu.c===6) { cpu.b=0xa1; cpu.c=0xb2; cpu.d=0xc3; cpu.e=0xd4; cpu.h=0xe5; cpu.l=0xf6; cpu.ix=0x1234; cpu.iy=0x5678; }\n    cpu.a = result;'));
writeFileSync(dir+'/T.ASM',' RET\n');
const options={dir,root:'T.ASM',com:process.argv[2] ?? resolve(root,'dist/TAS.COM'),initialFiles:{'T.COM':Buffer.from('old'),'T.DBG':Buffer.from('olddebug')}};
let r=await ren(options);console.log(JSON.stringify({probe:'rename refusal',code:r.code,console:r.console,files:[...r.files.keys()]}));
writeFileSync(dir+'/T.ASM',' DB 42\n'+';'.padEnd(121,'c')+'\n'+' RET\n');
r=await read({...options,failRead:({name,offset})=>name==='T.ASM'&&offset===128});console.log(JSON.stringify({probe:'source read status FF at record 1',code:r.code,console:r.console,bytes:[...r.bytes]}));
writeFileSync(dir+'/T.ASM','; a comment\n'.repeat(3500)+' LD HL,LAST\n DW LAST\n DS 45000,42\nLAST: RET\n');
const plain=await assemble({dir,root:'T.ASM',out:'T.BIN'});r=await hostile({dir,root:'T.ASM',out:'T.BIN'});
console.log(JSON.stringify({probe:'function6 clobbers main and IX/IY',code:r.code,bytesEqual:Buffer.from(r.bytes).equals(Buffer.from(plain.bytes)),debugEqual:Buffer.from(r.dbg).equals(Buffer.from(plain.dbg))}));

rmSync(dir,{recursive:true,force:true});
