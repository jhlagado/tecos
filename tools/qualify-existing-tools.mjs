// Assemble existing third-party tools/helpers only; never Baza compiler code.
import {readFileSync,readdirSync,writeFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import {parseLibrary,linkStudy} from './f32-artifact.mjs';
const [harnessPath,tasPath,tasSourceDir,libraryPath,veaRuntimeDir,outPath]=process.argv.slice(2);
const {runCom}=await import(pathToFileURL(resolve(harnessPath)));
const tas=readFileSync(tasPath),hash=x=>createHash('sha256').update(x).digest('hex');
const files=Object.fromEntries(readdirSync(tasSourceDir).map(n=>[n,readFileSync(resolve(tasSourceDir,n))]));
const self=runCom(tas,{tail:'TAS.ASM',files,maxSteps:100000000});
const built=self.disk.get('TAS.COM'),equal=!!built&&Buffer.from(built.subarray(0,tas.length)).equals(tas);
if(!equal)throw Error('TAS self assembly mismatch: '+self.output);
const lib=parseLibrary(libraryPath),external=new Map([[11,0x200],[12,0x210],[13,0x220]]),image=linkStudy(lib,[0x3a,0x3b,0x3c,0x3d,0x3e,0x3f,0x40,0x41,0x42],external);
const source=readFileSync(resolve(veaRuntimeDir,'cpm22.asm'),'utf8')+'\n'+readFileSync(resolve(veaRuntimeDir,'f32.asm'),'utf8');
const blocks=[...source.matchAll(/;\s*@blob\s+\$([0-9a-f]+)\s+(\w+)\s+(\w+)[^\n]*\n([\s\S]*?)(?=;\s*@blob|$)/gi)];
const byId=new Map(blocks.map(m=>[parseInt(m[1],16),{kind:m[2],name:m[3],text:m[4]}]));
const labels=new Map([...image.needed].map(n=>[byId.get(n)?.name,image.address(n)]));
labels.set('TRAP_NAR',0x200);labels.set('TRAP_DIV',0x210);labels.set('TRAP_FOV',0x220);
const rows=[];
for(const n of image.needed){const blob=lib.blobs.get(n),body=byId.get(n);if(!body)throw Error('no source '+n);
 const equ=[...labels].filter(([name])=>name!==body.name).map(([name,address])=>`${name} EQU $${address.toString(16)}`).join('\n');
 const input=`ORG $0100\n${equ}\n${body.text}\nDB $DE,$AD\n`;
 const r=runCom(tas,{tail:'ONE.ASM',files:{'ONE.ASM':input},maxSteps:10000000});
 const output=r.disk.get('ONE.COM'),expect=new Uint8Array(image.memory.subarray(image.address(n),image.address(n)+blob.size));for(const ref of blob.refs){if(ref.target===n&&ref.form===0){const value=(0x100+ref.addend)&65535;expect[ref.offset]=value&255;expect[ref.offset+1]=value>>>8;}};const sizeMatches=!!output&&output[blob.size]===0xde&&output[blob.size+1]===0xad;const matches=!!output&&sizeMatches&&Buffer.from(output.subarray(0,blob.size)).equals(Buffer.from(expect));
 rows.push({ordinal:n,name:body.name,expectedBytes:blob.size,kind:blob.kind,sizeMatches,equal:matches,stdout:r.output,sourceSha256:hash(Buffer.from(input)),expectedSha256:hash(expect),assembledPrefixSha256:output?hash(output.subarray(0,blob.size)):null});
}
const report={kind:'existing-native-TAS-self-assembly-and-f32-source-parity',tasBytes:tas.length,tasSha256:hash(tas),tasSelfAssemblyEqual:equal,tasOutputBytes:built.length,tasSelfAssemblySteps:self.steps,tasSelfAssemblyCycles:self.cycles,librarySha256:lib.sha256,helperRows:rows,allHelpersEqual:rows.every(r=>r.equal),scope:'Native TAS.COM under Vea in-memory CP/M harness; not TEC-OS/full BDOS. Existing Vea helpers only, no Baza compiler/runtime implementation. Helper prefixes compared after normalising each helper self-reference to0100h;other reference targets identical; final padded-file length is separate.'};
writeFileSync(outPath,JSON.stringify(report,null,2));console.log(JSON.stringify({tasSelfAssemblyEqual:equal,helpers:rows.length,matching:rows.filter(r=>r.equal).length,failures:rows.filter(r=>!r.equal).map(r=>({name:r.name,stdout:r.stdout}))}));if(!report.allHelpersEqual)process.exitCode=1;
