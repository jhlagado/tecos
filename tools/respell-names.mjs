// Respell names in the assembly sources, case only, for Origo MD-16's
// Names: node tools/respell-names.mjs MAP.json PATH...
//
// The PATHs, files or directories, are the sources of one program,
// which share its names: src/baz for BAZ, the files directly in src for
// the compiler, a runtime module's own files. Programs assembled apart
// may use the same name for different things, so a map applies only to
// the program that defines its names.
//
// MAP holds each name as the sources spell it now and its new spelling,
// which must differ in case alone. TAS takes names in any case, so the
// sources assemble to the same bytes and symbols, which the build then
// checks. A name is respelled where it is a whole word in the label and
// operand fields and in comments, never inside a string or a character
// constant. tools/assembly-routines.json takes the new spellings too.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,readdirSync} from 'node:fs';

const [mapPath,...paths]=process.argv.slice(2);
assert.ok(mapPath&&paths.length,'usage: respell-names.mjs MAP.json PATH...');
const map=JSON.parse(readFileSync(mapPath,'utf8'));
for(const [from,to] of Object.entries(map))assert.equal(from.toUpperCase(),to.toUpperCase(),'case only: '+from+' to '+to);
const byUpper=new Map(Object.entries(map).map(([f,t])=>[f.toUpperCase(),t]));

// Respell the identifiers in a piece of code, skipping quoted text. A
// quote after AF, as in EX AF,AF', is a register, not a string.
function code(text){
  let out='',i=0;
  while(i<text.length){
    const c=text[i];
    if(c==='"'||(c==="'"&&!/af$/i.test(out))){const end=text.indexOf(c,i+1);const j=end<0?text.length:end+1;out+=text.slice(i,j);i=j;continue;}
    const m=/^[A-Za-z_.][A-Za-z0-9_]*/.exec(text.slice(i));
    if(m&&!/[A-Za-z0-9_$]/.test(out.slice(-1))){const w=m[0];out+=byUpper.get(w.toUpperCase())??w;i+=w.length;continue;}
    out+=c;i++;
  }
  return out;
}

// In a comment a name is respelled where it is written as it is now,
// whole, so that ordinary words are left alone.
// A name that is also a BASIC word, such as PRINT, is left alone in
// comments when RESPELL_CODE_ONLY lists it, as PRINT,INKEY.
const codeOnly=new Set((process.env.RESPELL_CODE_ONLY||'').split(',').filter(Boolean));
function comment(text){
  return text.replace(/[A-Za-z_][A-Za-z0-9_]*/g,w=>Object.hasOwn(map,w)&&!codeOnly.has(w)?map[w]:w);
}

// The comment starts at the first semicolon outside quotes.
function line(text){
  let q=null;
  for(let i=0;i<text.length;i++){
    const c=text[i];
    if(q){if(c===q)q=null;continue;}
    if(c==='"'||(c==="'"&&!/af$/i.test(text.slice(0,i))))q=c;
    else if(c===';')return code(text.slice(0,i))+comment(text.slice(i));
  }
  return code(text);
}

// A directory gives the sources directly in it, not those below.
const sources=p=>p.endsWith('.asm')?[p]:readdirSync(new URL('../'+p,import.meta.url),{withFileTypes:true}).filter(e=>e.isFile()&&e.name.endsWith('.asm')).map(e=>p+'/'+e.name);
const files=paths.flatMap(sources);
let changed=0;
for(const p of files){
  const url=new URL('../'+p,import.meta.url),before=readFileSync(url,'latin1');
  const after=before.split('\n').map(line).join('\n');
  if(after!==before){writeFileSync(url,after,'latin1');changed++;}
}
const reg=new URL('./assembly-routines.json',import.meta.url),routines=JSON.parse(readFileSync(reg,'utf8'));
for(const k of Object.keys(routines))if(files.includes(k))routines[k]=routines[k].map(n=>byUpper.get(n.toUpperCase())??n);
writeFileSync(reg,JSON.stringify(routines,null,2)+'\n');
console.log(JSON.stringify({names:Object.keys(map).length,filesChanged:changed}));
