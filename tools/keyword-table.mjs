// Render the approved vocabulary as data for the native compiler, not a host
// tokenizer. The V2 spellings are frozen in token-spellings.json; the Level II
// additions of BZ-31 extend them from token-extensions.json, skipping the byte
// the expression parser uses for negation. Token order defines overlapping
// spelling priority, so RANDOMIZE precedes RANDOM.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync,writeFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
export const extensionSource=()=>readFileSync(new URL('../test/token-extensions.json',import.meta.url),'utf8');
const internal=new Set([0xD0]);
export function keywordTable(source,extensions=extensionSource()){
  const rows=text=>Object.entries(JSON.parse(text)).map(([k,v])=>[parseInt(k,16),v]);
  const base=rows(source).filter(([k])=>k!==255).sort(([a],[b])=>a-b),more=rows(extensions).sort(([a],[b])=>a-b);
  assert.equal(base.length,76);
  for(const [i,[token]]of base.entries())assert.equal(token,128+i);
  let last=base.at(-1)[0];
  for(const [token]of more){assert.ok(token>last&&token<0xE0&&!internal.has(token),`extension token ${token.toString(16)}`);last=token;}
  const entries=[...base,...more],words=entries.map(([,w])=>w);
  assert.equal(new Set(words).size,words.length);
  let text='; Approved token spellings: the V2 core\n; and the Level II additions (BZ-31).\n; Generated data, not host tokenization.\n; PI is excluded from ASCII source.\n\n';
  const hash=createHash('sha256').update(source).update(extensions).digest('hex');
  text+='; Vocabulary SHA256:\n; '+hash.slice(0,32)+'\n; '+hash.slice(32)+'\n\nKEYWORDS:\n';
  // Spellings only, in token order. The last byte of each has bit 7 set;
  // KWORD counts tokens from 80h and skips the parser's internal D0h.
  let expect=0x80;
  for(const [token,word]of entries){assert.match(word,/^[A-Z0-9$#(+*/^><=\-]+$/);assert.ok(word.length>=1&&word.length<=9);if(internal.has(expect))expect++;assert.equal(token,expect,'tokens run in order');expect++;
   const last='$'+(word.charCodeAt(word.length-1)|128).toString(16).toUpperCase(),head=word.slice(0,-1);
   text+=`  DB ${head?'"'+head+'",':''}${last}\n`;}
  return text+'  DB 0\n';
}
if(process.argv[1]&&pathToFileURL(resolve(process.argv[1])).href===import.meta.url){const input=readFileSync(new URL('../test/token-spellings.json',import.meta.url),'utf8'),table=keywordTable(input);writeFileSync(new URL('../src/generated/keywords.inc',import.meta.url),table);console.log(JSON.stringify({keywords:table.split('\n').filter(l=>l.startsWith('  DB ')).length-1,sourcePIExcluded:true}));}
