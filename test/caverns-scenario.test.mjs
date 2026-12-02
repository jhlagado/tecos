// Actual Tecos launch + complete externally generated state, including RNG.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs';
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
test('the flask opens the oak door once, even after the crystal goes dark',{timeout:120000},async()=>{
 const objects=[...ip];objects[7]=-1;objects[8]=-1;objects[20]=-1;
 const m=boot(await imageWith(scenario({'A%':20,'U%':229},objects)),{tms:true,matrix:true,width:80});
 const enter=command=>keys(m,command,question(m));
 assert.match(enter('cavload test'),/I wonder if even an explosive would open it/);
 assert.match(enter('use flask'),/Use with the crystal/);
 assert.match(enter('inventory'),/a dark crystal/);
 assert.equal(snapshot(m).variables['C0%'],0);
 assert.equal(snapshot(m).variables['T%'],0);
 assert.equal(snapshot(m).objects[8],-1);
 assert.match(enter('use flask with crystal'),/blue light[\s\S]*oak groans[\s\S]*passage leads east/);
 const opened=snapshot(m);
 assert.equal(opened.variables['T%'],19);
 assert.equal(opened.objects[8],0);
 assert.equal(opened.objects[20],-1);
 enter('use crystal with flask');
 assert.equal(snapshot(m).variables['T%'],19);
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
test('real picked-up objects and encounter state survive exported file and fresh boot; RNG continuation matches',{timeout:120000},async()=>{
 const image=await imageWith(null),v=volume(image,'A');v.write('CAVERNS.COM',readFileSync(ROOT+'/programs/CAVERNS.COM'));
 const m=boot(image,{tms:true,matrix:true,width:80});keys(m,'caverns',question(m));
 for(const command of ['take compass','north','west','west','south','west','take sword','east','north','east','east','east','east','south'])keys(m,command,question(m));
 const s=snapshot(m);assert.equal(s.variables['A%'],10);assert.equal(s.objects[7],-1);assert.equal(s.objects[19],-1);
 const file=encodeScenario(s);writeFileSync(ROOT+'/build/caverns/scenario-test-captures/TROLL.CAV',file);
 writeFileSync(ROOT+'/build/caverns/scenario-test-captures/troll.json',JSON.stringify(s,null,2)+'\n');
 // This new card is constructed independently: only exported scenario bytes
 // and launcher bytes are carried across, no CPU/RAM state or old disk object.
 const fresh=await imageWith(null);volume(fresh,'A').write('TROLL.CAV',new Uint8Array(readFileSync(ROOT+'/build/caverns/scenario-test-captures/TROLL.CAV')));
 const n=boot(fresh,{tms:true,matrix:true,width:80});keys(n,'cavload troll',question(n));assertState(n,s);
 const a=keys(m,'attack troll with sword',question(m));const b=keys(n,'attack troll with sword',question(n));
 assert.equal(b,a,'same next combat result and text after restoring RNG');assert.deepEqual(snapshot(n),snapshot(m));
 // Replay after death/QUIT uses the normal restart path and reloads the slot.
 keys(n,'quit',question(n));keys(n,'y',question(n));assertState(n,s);
 const capture=name=>{const state=snapshot(n);writeFileSync(ROOT+'/build/caverns/scenario-test-captures/'+name.toLowerCase()+'.json',JSON.stringify(state,null,2)+'\n');writeFileSync(ROOT+'/build/caverns/scenario-test-captures/'+name+'.CAV',encodeScenario(state));return state;};
 const fight=(id)=>{for(let tries=0;snapshot(n).objects[id-1]===integer(n,'A%')&&tries<14;tries++)assert.doesNotMatch(keys(n,'use sword',question(n)),/Another adventure|skull/);assert.notEqual(snapshot(n).objects[id-1],integer(n,'A%'));};
 fight(3);keys(n,'south',question(n));keys(n,'south',question(n));capture('SOUTH');
 keys(n,'east',question(n));keys(n,'take rope',question(n));capture('ROPE');keys(n,'west',question(n));keys(n,'west',question(n));keys(n,'south',question(n));fight(4);
 keys(n,'south',question(n));capture('CAVE');
 keys(n,'take crystal',question(n));capture('CRYSTAL');
 assert.deepEqual(m.violations,[]);assert.deepEqual(n.violations,[]);
});
test('missing, wrong-game, incompatible, truncated and corrupt scenarios are rejected before mutation',{timeout:120000},async()=>{
 const good=encodeScenario(scenario());
 for(const kind of ['missing','wrong-game','version','truncated','corrupt','extra','room','object']){
  const image=await imageWith(null);
  if(kind!=='missing'){
   let b=Buffer.from(good);
   if(kind==='wrong-game')b[8]^=1;
   if(kind==='version')b[4]=1;
   if(kind==='truncated')b=b.subarray(0,50);
   if(kind==='corrupt')b[44]^=1;
   if(kind==='extra')b=Buffer.concat([b,Buffer.alloc(128)]);
   if(kind==='room'||kind==='object'){
    b.writeUInt16LE(kind==='room'?55:0x7fff,kind==='room'?64:16);
    let sum=0;for(let i=0;i<128;i++)if(i!==6&&i!==7)sum+=b[i];b.writeUInt16LE(sum,6);
   }
   volume(image,'A').write('BAD.CAV',b);
  }
  const m=boot(image,{tms:true,matrix:true,width:80});const out=keys(m,'cavload bad');assert.match(out,/Invalid\/missing scenario/,kind);
  assert.equal(integer(m,'A%'),1,kind);const p=word(m,basic.symbols[basic.stateSymbols?.['P%()']??'P%()'].address)+6;
  assert.deepEqual(Array.from({length:24},(_,i)=>word(m,p+i*2)<<16>>16),ip,kind);assert.deepEqual(m.violations,[]);
 }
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
test('combat fatigue resets on travel and victory, but not blocked moves or missed swings',{timeout:120000},async()=>{
 const objects=[...ip];objects[7]=-1;objects[19]=-1;
 const m=boot(await imageWith(scenario({'A%':2,'F%':8},objects)),{tms:true,matrix:true,width:80});
 keys(m,'cavload test',question(m));
 keys(m,'north',question(m));assert.equal(integer(m,'F%'),8,'blocked exit provides no rest');
 keys(m,'west',question(m));assert.equal(integer(m,'F%'),0,'successful movement resets fatigue');
 for(const c of ['east','east','east','east','south'])keys(m,c,question(m));
 assert.equal(integer(m,'A%'),10);
 let won=false;
 for(let i=0;i<14;i++){
  const out=keys(m,'attack troll with sword',question(m));
  assert.doesNotMatch(out,/Another adventure|skull/);
  if(out.includes('your foe dies')){assert.equal(integer(m,'F%'),0,'victory resets fatigue');won=true;break;}
  assert.equal(integer(m,'F%'),i+1,'misses retain encounter fatigue');
 }
 assert.ok(won);assert.deepEqual(m.violations,[]);
});
test('checkpoint 8 vault treasures reach the hut through the key and intact bridge',{timeout:120000},async()=>{
 const s=JSON.parse(readFileSync(ROOT+'/test/caverns-scenarios/check8.json'));
 const m=boot(await imageWith(s),{tms:true,matrix:true,width:80});
 keys(m,'cavload test',question(m));
 const commands=['take ring','take pendant','take grail','take shield','galar',
  'north','north','east','north','north','north','west','west','use key','score'];
 for(const c of commands)assert.doesNotMatch(keys(m,c,question(m)),/Another adventure|ERROR IN|skull|Not here/);
 const after=snapshot(m);assert.equal(after.variables['A%'],1);
 assert.equal(after.variables['H%'],11);assert.equal(integer(m,'S%'),80);
 for(const i of [14,15,16,17])assert.equal(after.objects[i-1],1);
 assert.equal(after.objects[18],-1,'key is retained');
 assert.deepEqual(m.violations,[]);
});
test('rope attachment is explicit, removable and usable both ways without a key or light',{timeout:120000},async()=>{
 const objects=[...ip];objects[7]=-1;objects[18]=0;objects[20]=0;objects[21]=-1;
 const m=boot(await imageWith(scenario({'A%':28,'C0%':0},objects)),{tms:true,matrix:true,width:80});
 keys(m,'cavload test',question(m));
 for(const cmd of ['tie rope','down']){
  const moves=integer(m,'U%');keys(m,cmd,question(m));assert.equal(integer(m,'U%'),moves);assert.equal(integer(m,'A%'),28);
 }
 keys(m,'tie rope to rail',question(m));assert.equal(integer(m,'A%'),28);assert.equal(integer(m,'R0%'),1);
 keys(m,'down',question(m));assert.equal(integer(m,'A%'),35);
 assert.match(keys(m,'look',question(m)),/dark/);
 keys(m,'up',question(m));assert.equal(integer(m,'A%'),28);
 const tied=snapshot(m);const fresh=boot(await imageWith(tied),{tms:true,matrix:true,width:80});
 keys(fresh,'cavload test',question(fresh));keys(fresh,'down',question(fresh));assert.equal(integer(fresh,'A%'),35);
 keys(fresh,'up',question(fresh));keys(fresh,'untie rope',question(fresh));assert.equal(integer(fresh,'R0%'),0);
 keys(fresh,'take rope',question(fresh));assert.equal(snapshot(fresh).objects[21],-1);
 keys(fresh,'tie rope to rail',question(fresh));keys(fresh,'take rope',question(fresh));assert.equal(integer(fresh,'R0%'),0);
 assert.deepEqual(m.violations,[]);assert.deepEqual(fresh.violations,[]);
});
test('waterfall does not operate remote doors; the drain hatch is a persistent physical shortcut',{timeout:120000},async()=>{
 const objects=[...ip];objects[5]=0;objects[7]=-1;objects[20]=-1;
 const m=boot(await imageWith(scenario({'A%':45,'K0%':1,'E%':38,'G%':39},objects)),{tms:true,matrix:true,width:80});
 keys(m,'cavload test',question(m));
 for(const c of ['look','south','north'])keys(m,c,question(m));assert.equal(integer(m,'W%'),0);
 for(const c of ['north','east','south','open hatch'])keys(m,c,question(m));assert.equal(integer(m,'W%'),43);
 for(const c of ['south','west','south'])keys(m,c,question(m));assert.equal(integer(m,'A%'),35);assert.equal(integer(m,'W%'),43);
 for(const c of ['north','east','north'])keys(m,c,question(m));assert.equal(integer(m,'A%'),43);
 assert.deepEqual(m.violations,[]);
});
test('external scenario writer refuses incomplete or out-of-domain states',()=>{
 const variants=[s=>s.objects.pop(),s=>s.variables['A%']=55,s=>s.variables['C0%']=2,s=>s.variables['F%']=-1,s=>delete s.variables['T%'],s=>s.rng='00000000',s=>s.gameSha256='wrong',s=>s.variables['R0%']=2,s=>s.variables['K0%']=-1];
 for(const change of variants){const s=scenario();change(s);assert.throws(()=>encodeScenario(s));}
});

test('launcher rejects damaged runtime footer and startup contracts',()=>{
 const game=readFileSync(ROOT+'/programs/CAVERNS.COM'),f=runtimeFooter(game);
 for(const at of [0,f.start-256,f.offset,f.offset+4,f.offset+7,f.offset+8]){
  const bad=Buffer.from(game);bad[at]^=0xff;
  assert.throws(()=>runtimeFooter(bad),'corrupt field '+at);
 }
});
