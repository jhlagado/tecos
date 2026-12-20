import { extensions } from './sources.mjs'
import {declarationFaults} from './declaration-columns.mjs';
// Apply pinned Tecos checks plus the Origo declaration-column refinement.
// The checker is Tecos's at styleCheckerCommit, placed in the harness
// root's style/ by tools/setup-native.sh, and Names (Origo MD-16) holds
// every source listed in tools/names-swept.json.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,readdirSync} from 'node:fs';
import {resolve,basename} from 'node:path';
import {pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
export async function checkAssemblyStyle(root,reportPath){
if(!root)throw Error('usage: check-assembly-style.mjs TECOS_ROOT [REPORT.json]');
const inputs=JSON.parse(readFileSync(new URL('../test/native-inputs.json',import.meta.url)));
for(const path of ['tools/lib/style.mjs','tools/lib/style-compact.mjs']){const bytes=readFileSync(resolve(root,'style',path)),actual=createHash('sha1').update(Buffer.from('blob '+bytes.length+'\0')).update(bytes).digest('hex');assert.equal(actual,inputs.styleSources.find(f=>f.path===path)?.sha,'pinned Tecos checker '+path);}
const {checkCompactSource,checkNames}=await import(pathToFileURL(resolve(root,'style/tools/lib/style-compact.mjs'))),{parseLine}=await import(pathToFileURL(resolve(root,'style/tools/lib/style.mjs')));
const swept=JSON.parse(readFileSync(new URL('./names-swept.json',import.meta.url)));
const entries=JSON.parse(readFileSync(new URL('./assembly-routines.json',import.meta.url))),exceptions=JSON.parse(readFileSync(new URL('./assembly-exceptions.json',import.meta.url)));
function assemblyFiles(dir){return readdirSync(new URL('../'+dir,import.meta.url),{withFileTypes:true}).flatMap(e=>e.isDirectory()?assemblyFiles(dir+'/'+e.name):e.name.endsWith('.asm')?[dir+'/'+e.name]:[]);}
// The pinned compact-style contract covers the original compiler,
// runtime, BAZ and harness sources. BASE has a separate include check.
const files = [...assemblyFiles('src/compiler'), ...assemblyFiles('src/runtime'),
  ...assemblyFiles('src/generated'), ...assemblyFiles('oracle/baz'), ...assemblyFiles('test/programs')];
assert.deepEqual([...Object.keys(entries), ...extensions.map(name => 'src/compiler/' + name)].sort(), files.sort(), 'assembly inventory');
const rows=Object.entries(entries).map(([path,routines])=>{for(const l of exceptions[path]?.lines||[])assert.equal(parseLine(l).kind,'data','only preserved data exceptions');return{path,...checkCompactSource(readFileSync(new URL('../'+path,import.meta.url),'latin1'),basename(path),routines,exceptions[path])};});
for(const row of rows){const text=readFileSync(new URL('../'+row.path,import.meta.url),'latin1');for(const [i,line]of text.split('\n').entries())row.faults.push(...declarationFaults(line,parseLine(line)).map(f=>({...f,line:i+1})));if(swept.includes(row.path))row.faults.push(...checkNames(text));}
const report={declarationColumns:{label:1,directive:11,operand:17},checkerRepository:'jhlagado/tec-os',checkerCommit:inputs.styleCheckerCommit,namesSwept:swept,policy:'Origo bindings/z80-cpm/assembly-style.md and assembly-style-compact.md',rows};if(reportPath)writeFileSync(reportPath,JSON.stringify(report,null,2)+'\n');assert.ok(rows.every(r=>!r.faults.length),JSON.stringify(rows.filter(r=>r.faults.length)));return report;
}
if(process.argv[1]&&pathToFileURL(resolve(process.argv[1])).href===import.meta.url){const report=await checkAssemblyStyle(process.argv[2],process.argv[3]);for(const r of report.rows)console.log(JSON.stringify({file:r.path,bytes:r.bytes,commentedPercent:Math.round(r.share*100),longestUncommentedRun:r.longestRun,routines:r.routines,faults:r.faults}));}
