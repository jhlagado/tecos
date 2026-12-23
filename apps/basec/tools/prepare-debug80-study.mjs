// Compile external pinned TypeScript with Node's built-in transform and erase
// type-only imports. Never patch emulator instruction or machine behavior.
import {readFileSync,writeFileSync,readdirSync,mkdirSync} from 'node:fs';
import {resolve,relative,dirname} from 'node:path';
import {stripTypeScriptTypes} from 'node:module';
import {createHash} from 'node:crypto';
const [sourceRoot,outputRoot]=process.argv.slice(2).map(p=>resolve(p)),root=resolve(sourceRoot,'src');
const walk=d=>readdirSync(d,{withFileTypes:true}).flatMap(e=>e.isDirectory()?walk(resolve(d,e.name)):[resolve(d,e.name)]);
const source=new Map(walk(root).filter(p=>p.endsWith('.ts')).map(p=>[p.slice(0,-3)+'.js',readFileSync(p,'utf8')]));
const modules=new Map([...source].map(([p,s])=>[p,stripTypeScriptTypes(s,{mode:'transform'})]));
function exportsOf(path,seen=new Set()){
 if(seen.has(path))return new Set();seen.add(path);const s=modules.get(path)||'',names=new Set([...s.matchAll(/export\s+(?:async\s+)?(?:const|let|var|function|class)\s+(\w+)/g)].map(m=>m[1]));
 for(const m of s.matchAll(/export\s*\{([^}]+)\}(?:\s*from\s*['"]([^'"]+)['"])?/g))for(const n of m[1].split(',')){const p=n.trim().split(/\s+as\s+/);if(p[0])names.add(p.at(-1));}
 for(const m of s.matchAll(/export\s*\*\s*from\s*['"]([^'"]+)['"]/g))for(const n of exportsOf(resolve(dirname(path),m[1]),new Set(seen)))names.add(n);
 return names;
}
const sha=s=>createHash('sha256').update(s).digest('hex'),rows=[];
for(const [path,js]of modules){const transformed=js.replace(/import\s*\{([^}]+)\}\s*from\s*(['"])([^'"]+)\2\s*;/g,(full,names,q,spec)=>{if(!spec.startsWith('.'))return full;const target=resolve(dirname(path),spec);if(!modules.has(target))throw Error('missing module '+target);const values=exportsOf(target),keep=names.split(',').map(x=>x.trim()).filter(x=>x&&values.has(x.split(/\s+as\s+/)[0]));return keep.length?`import {${keep.join(',')}} from ${q}${spec}${q};`:'';});const dest=resolve(outputRoot,relative(root,path));mkdirSync(dirname(dest),{recursive:true});writeFileSync(dest,transformed);rows.push({path:relative(root,path),sourceSha256:sha(source.get(path)),generatedSha256:sha(transformed)});}
writeFileSync(resolve(outputRoot,'preparation.json'),JSON.stringify({transform:'Node built-in TypeScript transform plus value-export import elision',logicPatches:0,node:process.version,rows},null,2)+'\n');console.log(JSON.stringify({modules:rows.length,logicPatches:0}));
