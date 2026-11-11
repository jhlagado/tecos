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
  let text='; Approved token spellings: the V2 core\n; and the Level II additions.\n; Generated data, not host tokenization.\n; PI is excluded from ASCII source.\n\n';
  const hash=createHash('sha256').update(source).update(extensions).digest('hex');
  text+='; Vocabulary SHA256:\n; '+hash.slice(0,32)+'\n; '+hash.slice(32)+'\n\nKEYWORDS:\n';
  // One list for each first letter, and one for spellings that start with
  // anything else, so KWORD searches only the spellings that could match.
  // Each entry is its token, then the spelling with bit 7 set on its last
  // byte, and a zero ends a list. A letter's list leaves the letter out. Within a list the entries keep token order,
  // which decides between overlapping spellings as it did in a single list.
  let expect=0x80;const lists=new Map();
  for(const [token,word]of entries){assert.match(word,/^[A-Z0-9$#(+*/^><=\-]+$/);assert.ok(word.length>=1&&word.length<=9);if(internal.has(expect))expect++;assert.equal(token,expect,'tokens run in order');expect++;
   const key=/^[A-Z]/.test(word)?word[0]:'';if(!lists.has(key))lists.set(key,[]);
   const rest=key?word.slice(1):word;assert.ok(rest.length>=1,'a letter alone is no keyword');
   const last='$'+(rest.charCodeAt(rest.length-1)|128).toString(16).toUpperCase(),head=rest.slice(0,-1);
   lists.get(key).push(`  DB $${token.toString(16).toUpperCase()},${head?'"'+head+'",':''}${last}\n`);}
  const letters='ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('');
  text+='; The list for each first letter, A to\n; Z. KWNOLIST is the empty list.\n\n';
  for(const c of letters)text+=`  DW ${lists.has(c)?'KWL_'+c:'KWNOLIST'}\n`;
  text+='\n; Spellings that start with no letter.\n\nKWOTHER:\n'+(lists.get('')||[]).join('')+'KWNOLIST:\n  DB 0\n';
  for(const c of letters)if(lists.has(c))text+=`\nKWL_${c}:\n`+lists.get(c).join('')+'  DB 0\n';
  return text;
}
if(process.argv[1]&&pathToFileURL(resolve(process.argv[1])).href===import.meta.url){const input=readFileSync(new URL('../test/token-spellings.json',import.meta.url),'utf8'),table=keywordTable(input);writeFileSync(new URL('../src/generated/keywords.inc',import.meta.url),table);console.log(JSON.stringify({keywords:table.split('\n').filter(l=>/^  DB \$[0-9A-F]{2},/.test(l)).length,sourcePIExcluded:true}));}
