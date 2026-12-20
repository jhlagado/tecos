// Observe vector restoration before warm boot can clear stale jumps.
import {test} from 'node:test';
import assert from 'node:assert/strict';
import {boot,volume,startupFile,starterOn} from './lib/fixtures.mjs';
import {transient} from './lib/transient.mjs';
const vectors=m=>Array.from({length:6},(_,i)=>Array.from({length:3},(_,j)=>m.read(8+i*8+j)));

test('BASEC calls Tecos through the RAM vector, interpreted and compiled', () => {
  const image = starterOn('BASIC'); // BASE and BASEC are on the BASIC volume
  const a = volume(image, 'A');
  a.write('NATIVE.BAS', Buffer.from(
    '10 DEF CALL ii = ROM 0\n15 PRINT "BEFORE"\n20 CALL ii\n30 PRINT "STATUS";REG("A")\n40 END\n',
  ), { text: true });
  const m = boot(image,{matrix:true,tms:true,width:40});
  const step = m.step.bind(m);
  const service = m.sym('TEC_SVC');
  const retired = m.sym('OLDSVC');
  // The editor also asks for console geometry through ROM 0. Count only
  // calls between the program's marker and its status, in either mode.
  let infoCalls = 0;
  m.step = () => {
    assert.notEqual(m.pc, retired, 'the retired entry must not be called');
    if (m.pc === service && m.cpu.cpu.c === 0 && m.text().endsWith("BEFORE\r\n")) infoCalls++;
    return step();
  };
  drive(m,'base native.bas\r',()=>m.screen()[0].includes('NATIVE.BAS'));
  assert.match(drive(m,'\x12',()=>m.text().endsWith('[Edit]')), /STATUS\s*0/);
  drive(m,' \x11',()=>m.ready());
  assert.equal(infoCalls, 1);
  assert.match(drive(m,'basec native\r',()=>m.ready()), /COM written/);
  assert.match(drive(m,'native\r',()=>m.ready()), /STATUS\s*0/);
  assert.equal(infoCalls, 2);
});

function drive(m,text,done){
 const mark=m.output.length;m.enqueueInput(text,"matrix");
 m.runUntilChecked(()=>{m.pumpInput();return !m.pending?.length&&done();},500_000_000,text);
 return m.text(mark);
}
// Matrix code 3 is the up arrow; press the actual Ctrl+C chord instead.
function ctrlC(m){
 m.tec1g.applyMatrixKey(0,1,true);m.tec1g.applyMatrixKey(4,6,true);
 m.runUntilChecked(()=>m.read(m.sym('KBLAST'))===38,100_000_000,'Ctrl+C key');
 m.tec1g.applyMatrixKey(4,6,false);m.tec1g.applyMatrixKey(0,1,false);
 m.runUntilChecked(()=>m.read(m.sym('KBLAST'))===255,100_000_000,'Ctrl+C release');
}
for(const mode of ['input','paused FF output'])test('BASEC gives restart vectors back before warm boot after Ctrl-C in '+mode,{timeout:120000},()=>{
 const image=starterOn('BASIC'),a=volume(image,'A'); // BASEC is on the BASIC volume
 a.write('STARTUP.CMD',startupFile('SHELL.COM')); // the ROM's GLCD console needs no file
 a.write('BREAKIN.BAS',Buffer.from(mode==='input'?'10 INPUT a$\n20 PRINT a$\n':'10 PRINT CHR$(255);\n20 GOTO 10\n'),{text:true});
 const m=boot(image,{matrix:true});
 assert.ok(transient(m),'SHELL.COM holds the prompt');
 const original=vectors(m),exits=[];
 const step=m.step.bind(m);m.step=()=>{
  if(!exits.length&&(m.pc===0||m.pc===m.sym('WBOOTR')))exits.push(vectors(m));
  return step();
 };
 assert.match(drive(m,'basec breakin\r',()=>m.ready()),/COM written/);
 assert.deepEqual(exits.at(-1),original,'compiler restored all six vectors before exit');
 exits.length=0;
 if(mode==='input'){
  drive(m,'breakin\r',()=>m.waitingForInput()&&m.text().endsWith('? '));
  assert.deepEqual(vectors(m),original,'aborting BDOS input runs with the original vectors');
  ctrlC(m);m.runUntilChecked(()=>m.ready(),100_000_000,'input Ctrl-C returns');
 }else{
  m.typeMatrix('breakin\r');
  m.runUntilChecked(()=>vectors(m)[0].some((v,i)=>v!==original[0][i]),100_000_000,'program owns RST 1');
  m.typeMatrix('\x13');ctrlC(m);
  m.runUntilChecked(()=>m.ready(),100_000_000,'paused output Ctrl-C returns');
 }
 assert.equal(exits.length,1,'one normal warm-boot entry');
 assert.deepEqual(exits[0],original,'program restored vectors before warm boot could mask a defect');
 drive(m,'services\r',()=>m.ready());
 assert.ok(transient(m),'SHELL.COM holds the prompt again');
 assert.deepEqual(m.violations,[]);
});
