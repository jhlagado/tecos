// KS40 software contracts. Native NMI is suppressed, not qualified here.
// After the swap (KD-485) the VDP's console is VDP.SVC: a board with the VDP
// and the matrix keyboard boots with a STARTUP.CMD line VDP.SVC, and its
// driver's labels are VDP.SVC's, at the page it loaded at.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {createHash} from 'node:crypto';
import {assembleProgram} from '../tools/lib/assemble.mjs';
const root=resolve(import.meta.dirname,'..');
/** VDP.SVC's symbols, as offsets from its first page. */
/** Where VDP.SVC's label NAME is: it is the only service, so its first page is SVCHEAD's. */
const sha=b=>createHash('sha256').update(b).digest('hex');
const state=m=>m.tec1g.state.display.tms9918.stateSnapshot();

test('KS40 DEMO and VIDMODE match their expected native bytes and DEMO equals actual TAS media',async()=>{
 for(const [name,length,hash]of [['demo',1378,'9d5bc0c6f402241c1618235a0a4a87b0b90f2b5920c1054550bbec264260684b'],['vidmode',61,'db1ea487e5cd573149bdfa61853366efefc19e450b0920094ab111dc2ba665df']]){
  const {bytes}=await assembleProgram(root+(name==='demo'?'/programs/DEMO.ASM':'/test/programs/'+name+'.asm'));assert.equal(bytes.length,length);assert.equal(sha(bytes),hash,'exact measured baseline native '+name);
  if(name==='demo')assert.ok(Buffer.from(bytes).equals(readFileSync(root+'/dist/DEMO.COM')),'actual TAS media DEMO');
 }
 // DEMO.ASM's exact text: the card ships it, comments and all, so a
 // change to any line, not only to the code, must be seen.
 assert.equal(sha(readFileSync(root+'/programs/DEMO.ASM')),'fd2420962afabbb8897eb874c151eacecc8b324bc55690ded8d87172ccc1338d');
 // The historical MON3 session's HELLO3.ASM.
 assert.equal(sha(readFileSync(root+'/test/programs/hello3.asm')),'f0c93f35b475007cc7b2e22fef4ad21ba30900210570d018f0f2d41bae5ae3d5');
});
