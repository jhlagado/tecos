// Build BAZ.COM, the interpreter, with native TAS under the TEC-OS
// harness. Usage: build-baz.mjs TECOS_ROOT PACKET OUT.COM [TAS.COM]
// With TAS.COM, that assembler replaces the harness card's own, so
// BAZ.COM can be built with the TAS the TEC-OS card carries.
// The source is src/baz/baz.asm. Its includes come from src/baz,
// then src, then src/generated for .INC files.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,existsSync} from 'node:fs';
import {createHarness,sha} from './tec-os-harness.mjs';
import {checkAssemblyStyle} from './check-assembly-style.mjs';

const [root,packet,out,tasPath]=process.argv.slice(2);
assert.ok(out,'usage: build-baz.mjs TECOS_ROOT PACKET OUT.COM');
const src=p=>new URL('../src/'+p,import.meta.url);
const read=p=>readFileSync(src(p),'utf8');
const main=read('baz/baz.asm');

// Gather every %include, recursively, from the three places.
const includes={};
function gather(text){
 for(const m of text.matchAll(/^%include "([^"]+)"/gm)){
  const name=m[1];if(includes[name]!==undefined)continue;
  const lower=name.toLowerCase();
  const path=[`baz/${lower}`,lower,`generated/${lower}`].find(p=>existsSync(src(p)));
  assert.ok(path,'include not found: '+name);
  includes[name]=read(path);gather(includes[name]);
 }
}
gather(main);

await checkAssemblyStyle(root);   // every owned source keeps the rules
const h=await createHarness(root,packet);
const tas=tasPath?readFileSync(tasPath):undefined;
const a=h.assemble(main,'BAZ',includes,{tas}),b=h.assemble(main,'BAZ',includes,{tas});
assert.deepEqual(a.bytes,b.bytes,'a repeat build gives the same bytes');
const bytes=Buffer.from(a.bytes);
writeFileSync(out,bytes);
console.log(JSON.stringify({file:out,bytes:bytes.length,sha256:sha(bytes),...(tas?{tasSha256:sha(tas)}:{})}));
