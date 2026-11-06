// Render the approved vocabulary as data for the native compiler, not a host
// tokenizer. Historical token order defines overlapping spelling priority.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync,writeFileSync} from 'node:fs';
import {pathToFileURL} from 'node:url';
import {resolve} from 'node:path';
export function keywordTable(source){const vocabulary=JSON.parse(source),entries=Object.entries(vocabulary).map(([k,v])=>[parseInt(k,16),v]).filter(([k])=>k!==255).sort(([a],[b])=>a-b);assert.equal(entries.length,76);let text='; Approved C64 BASIC V2 token spellings.\n; Generated data, not host tokenization.\n; PI is excluded from ASCII source.\n\n';const hash=createHash('sha256').update(source).digest('hex');text+='; Vocabulary SHA256:\n; '+hash.slice(0,32)+'\n; '+hash.slice(32)+'\n\nKEYWORDS:\n';for(const [i,[token,word]]of entries.entries()){assert.equal(token,128+i);assert.match(word,/^[A-Z0-9$#(+*/^><=\-]+$/);assert.ok(word.length>=1&&word.length<=7);text+=`  DB $${token.toString(16).toUpperCase()},${word.length},"${word}"\n`;}return text+'  DB 0\n';}
if(process.argv[1]&&pathToFileURL(resolve(process.argv[1])).href===import.meta.url){const input=readFileSync(new URL('../test/token-spellings.json',import.meta.url),'utf8');writeFileSync(new URL('../src/generated/keywords.inc',import.meta.url),keywordTable(input));console.log(JSON.stringify({keywords:76,sourcePIExcluded:true}));}
