// Actual Tecos launch + complete externally generated state, including RNG.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, mkdirSync } from 'node:fs';
import {ROOT,boot,volume} from './lib/fixtures.mjs';
import {buildLauncher,encodeScenario,scalarNames,layout,runtimeFooter} from '../tools/caverns-scenario.mjs';
mkdirSync(ROOT+'/build/caverns/scenario-test-captures',{recursive:true});
const basic=JSON.parse(readFileSync(ROOT+'/test/caverns-basic.json'));
const ip=[36,19,10,14,17,47,8,1,51,45,22,46,54,19,19,19,19,0,34,7,16,15,24,38];
const defaults={'A%':1,'H%':11,'D%':128,'W%':0,'G%':0,'T%':0,'E%':0,'J%':0,'C0%':1,'F%':0,'U%':0,'R0%':0,'K0%':0};
const scenario=(vars={},objects=ip,rng='5a4a1234')=>({format:'caverns-basic-scenario-2',gameSha256:basic.comSha256,objects:[...objects],variables:{...defaults,...vars},rng});
function keys(m,text,done=()=>m.ready()){
 const mark=m.output.length;m.enqueueInput(text+'\r','matrix');
 m.runUntilChecked(()=>{m.pumpInput();return !m.pending?.length&&done();},500_000_000,text);return m.text(mark);
}
const question=m=>()=>m.waitingForInput()&&m.text().endsWith('? ');
const word=(m,p)=>m.read(p)|m.read(p+1)<<8;
const integer=(m,n)=>word(m,basic.symbols[basic.stateSymbols?.[n]??n].address)<<16>>16;
function snapshot(m){
 const p=word(m,basic.symbols[basic.stateSymbols?.['P%()']??'P%()'].address)+6;
 return scenario(Object.fromEntries(scalarNames.map(n=>[n,integer(m,n)])),Array.from({length:24},(_,i)=>word(m,p+i*2)<<16>>16),Buffer.from(Array.from({length:4},(_,i)=>m.read(layout().rng+i))).reverse().toString('hex'));
}
function assertState(m,s){assert.deepEqual(snapshot(m),s);}
const card=()=>new Uint8Array(readFileSync(ROOT+'/dist/starter.img'));
let launcher;
async function imageWith(s,name='TEST'){
 launcher??=await buildLauncher();const image=card(),v=volume(image,'A');
 v.write('CAVLOAD.COM',readFileSync(ROOT+'/build/caverns/CAVLOAD.COM'));
 if(s)v.write(name+'.CAV',encodeScenario(s));return image;
}
test('scenario launcher preserves public addresses and restores all monsters, objects, flags, counters and RNG',{timeout:120000},async()=>{
 const objects=[0,29,20,0,24,0,1,-1,-1,-1,1,1,1,1,1,1,1,0,-1,-1,-1,-1,0,39];
 const s=scenario({'A%':50,'D%':49,'W%':43,'G%':39,'T%':19,'E%':38,'J%':1,'C0%':0,'F%':12,'U%':222},objects,'12345678');
 const image=await imageWith(s),m=boot(image,{tms:true,matrix:true,width:80});
 const out=keys(m,'cavload test',question(m));
 assert.match(out,/dark|courtyard/i);assertState(m,s);
 const game=readFileSync(ROOT+'/programs/CAVERNS.COM'),patched=readFileSync(ROOT+'/build/caverns/CAVLOAD.COM');
 const before=runtimeFooter(game),after=runtimeFooter(patched);
 assert.equal(launcher.patchBytes,3);
 assert.equal(after.address,before.address+launcher.loaderCodeBytes);
 assert.equal(after.start,before.start);
 assert.equal(patched.readUInt16LE(layout().entry-255),before.address,'banner jumps to appended loader');
 const restored=Buffer.from(patched.subarray(0,before.offset));
 game.copy(restored,layout().entry-256,layout().entry-256,layout().entry-253);
 game.copy(restored,before.cell,before.cell,before.cell+2);
 assert.deepEqual(restored,game.subarray(0,before.offset),'all other public code, literals and cells unchanged');
 assert.equal(patched.readUInt16LE(after.offset+6),game.readUInt16LE(before.offset+6),'stack reserve unchanged');
 assert.deepEqual(m.violations,[]);
});
test('HELP is free and SAVE and RESTORE round-trip a live game in one slot',{timeout:120000},async()=>{
 const objects=[...ip];objects[7]=-1;objects[18]=-1;objects[20]=-1;objects[21]=28;
 const start=scenario({'A%':28,'D%':49,'W%':43,'G%':39,'T%':19,'E%':38,'R0%':1,'F%':2,'U%':201},objects);
 const m=boot(await imageWith(start),{tms:true,matrix:true,width:80});
 const enter=command=>keys(m,command,question(m));
 enter('cavload test');
 const saved=snapshot(m);
 assert.match(enter('HeLp'),/SAVE writes one game/);
 assert.match(enter('load'),/No valid saved game/);
 assertState(m,saved);
 assert.match(enter('save'),/Game saved\./);
 assertState(m,saved);
 enter('down');enter('use key');enter('drop crystal');
 assert.equal(snapshot(m).variables['K0%'],1);
 assert.equal(snapshot(m).objects[20],37);
 assert.match(enter('load'),/Game restored/);
 assertState(m,saved);
 enter('untie rope');
 const replacement=snapshot(m);
 enter('save');
 enter('drop key');
 assert.match(enter('restore'),/Game restored/);
 assertState(m,replacement);
 assert.deepEqual(m.violations,[]);
});

test('all bundled review checkpoints load exactly in a new machine',{timeout:120000},async()=>{
 for(const name of ['troll','south','rope','cave','crystal','check2','check3','check4','check5','check6','check7','check8','vault','hut']){
  const s=JSON.parse(readFileSync(ROOT+'/test/caverns-scenarios/'+name+'.json'));
  const m=boot(await imageWith(s),{tms:true,matrix:true,width:80});
  keys(m,'cavload test',question(m));assertState(m,s);
  if(name==='check6'){
   keys(m,'west',question(m));assert.equal(integer(m,'A%'),38);
   keys(m,'east',question(m));assert.equal(integer(m,'A%'),39);
   assert.equal(integer(m,'G%'),39,'removed grille remains open after reload');
  }
  if(name==='check7'){
   keys(m,'south',question(m));assert.equal(integer(m,'A%'),38);
   keys(m,'north',question(m));assert.equal(integer(m,'A%'),43);
   assert.equal(integer(m,'W%'),43,'drainage entrance remains open after reload');
  }
  assert.deepEqual(m.violations,[]);
 }
});

