import { debugMap } from './debug-map.mjs'
import { compilerInputs } from './sources.mjs'
// Measure the compiler's bytes by source file, for compression work. Native
// TAS assembles bazc.asm once; its debug file (format 2) gives each
// statement's file and address, and a statement's bytes run to the next
// statement or the end of the image.
import assert from 'node:assert/strict';
import {writeFileSync} from 'node:fs';
import {createHarness} from './tecos-harness.mjs';
const [root,packet,out]=process.argv.slice(2);
assert.ok(root&&packet&&out,'usage: measure-sources.mjs TECOS_ROOT PACKET_OUTPUT OUT.json');
const h=await createHarness(root,packet);
const {source,includes}=compilerInputs();
const a=h.assemble(source,'BAZC',includes),image=Buffer.from(a.bytes),dbg=Buffer.from(h.volume(a.image).read('BAZC.DBG'));
const {stmts,parts}=debugMap(dbg);
const end=0x100+image.length;stmts.sort((x,y)=>x.addr-y.addr);
const bytes={};stmts.forEach((s,k)=>{const next=k+1<stmts.length?stmts[k+1].addr:end;const n=Math.max(0,Math.min(next,end)-s.addr);bytes[parts[s.part]]=(bytes[parts[s.part]]||0)+n;});
const rows=Object.entries(bytes).map(([name,n])=>({name,bytes:n})).sort((x,y)=>y.bytes-x.bytes);
writeFileSync(out,JSON.stringify({fileBytes:image.length,rows},null,2)+'\n');
for(const r of rows)console.log(String(r.bytes).padStart(6),r.name);
