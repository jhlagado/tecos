// Type erasure/import elision only; no emulator instruction semantics changed.
import {readFileSync,writeFileSync,mkdirSync,readdirSync} from 'node:fs';
import {resolve,relative,dirname} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
const root=resolve(process.argv[2]);const out=resolve(process.argv[3]);
function walk(d){return readdirSync(d,{withFileTypes:true}).flatMap(e=>e.isDirectory()?walk(resolve(d,e.name)):[resolve(d,e.name)]);}
const modules=new Map(walk(resolve(root,'src')).filter(p=>p.endsWith('.ts')).map(p=>[p.slice(0,-3)+'.js',stripTypeScriptTypes(readFileSync(p,'utf8'),{mode:'strip'})]));
const exportsOf=s=>new Set([...s.matchAll(/export\s+(?:const|let|var|function|class)\s+(\w+)/g)].map(m=>m[1]));
for(const [path,js] of modules){
 const transformed=js.replace(/import\s*\{([\s\S]*?)\}\s*from\s*(['"])([^'"]+)\2\s*;/g,(full,names,q,spec)=>{
  if(!spec.startsWith('.'))return full;
  const target=modules.get(resolve(dirname(path),spec));if(target===undefined)return full;
  const values=exportsOf(target);const keep=names.split(',').map(x=>x.trim()).filter(x=>x&&values.has(x.split(/\s+as\s+/)[0]));
  return keep.length?`import {${keep.join(',')}} from ${q}${spec}${q};`:'';
 });
 const dest=resolve(out,relative(resolve(root,'src'),path));mkdirSync(dirname(dest),{recursive:true});writeFileSync(dest,transformed);
}
writeFileSync(resolve(out,'package.json'),'{"type":"module"}\n');
console.log(JSON.stringify({modules:modules.size,transform:'Node type erasure and value-export import elision',logicPatches:0}));
