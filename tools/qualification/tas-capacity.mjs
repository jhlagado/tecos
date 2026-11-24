// Capacity characterization using the existing host BDOS shim, not hardware timing.
import{assemble}from'../tas.mjs';
import{mkdtempSync,writeFileSync,readFileSync,rmSync}from'node:fs';
import{tmpdir}from'node:os';import{join,resolve,dirname}from'node:path';import{fileURLToPath}from'node:url';
const root=resolve(dirname(fileURLToPath(import.meta.url)),'../..');
const dir=mkdtempSync(join(tmpdir(),'tas-capacity-'));const rows=[];
async function run(name,source,out='T.COM'){
 writeFileSync(join(dir,'T.ASM'),source);const r=await assemble({dir,root:'T.ASM',out});
 const row={name,sourceBytes:Buffer.byteLength(source),lines:source.split('\n').length-1,output:out,code:r.code,outputBytes:r.bytes?.length??null,tstates:r.tstates,console:r.console.replace(/[|/\\-]\x08| \x08/g,'')};rows.push(row);return r;
}
await run('15000 real instructions',' NOP ; ordinary source line\n'.repeat(15000)+' RET\n');
await run('near address ceiling',' ORG 100H\n DS 65279,42\n','T.BIN');
await run('address wrap refused',' ORG 100H\n DS 65535,42\n','T.BIN');
for(const n of[1000,2000,2500,3000])await run(n+' eight-character globals',Array.from({length:n},(_,i)=>`L${String(i).padStart(7,'0')}: NOP\n`).join(''));
const n=1500;await run('1500 unresolved word references',Array.from({length:n},(_,i)=>` DW L${String(i).padStart(7,'0')}\n`).join('')+Array.from({length:n},(_,i)=>`L${String(i).padStart(7,'0')}: NOP\n`).join(''));
console.log(JSON.stringify({scope:'host BDOS shim at B806h; no disk timing or physical-machine claim',tasSha256:(await import('node:crypto')).createHash('sha256').update(readFileSync(join(root,'dist/TAS.COM'))).digest('hex'),rows},null,2));rmSync(dir,{recursive:true,force:true});
