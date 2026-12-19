import {test} from 'node:test';
import assert from 'node:assert/strict';
import {boot,program,standardCard,volume} from './lib/fixtures.mjs';
import {transient,withTransient} from './lib/transient.mjs';
import {lineText,waitLine} from './lib/line.mjs';

function held(m){
 const first=m.sym(m.videoConsole()?'CINMX':'CINLP');
 const last=m.sym(m.videoConsole()?'CINME':'CINWE');
 m.runUntil(()=>m.pc>=first&&m.pc<last,50_000_000,'history input');
 return lineText(m);
}
function setup(board){
 const image=withTransient(standardCard(),...(board==='vdp'?['CON VDP 40']:[]));
 const m=boot(image,{width:40,tms:board==='vdp',matrix:board!=='serial'});
 m.runUntil(()=>m.ready(),200_000_000,'shell input');
 assert.ok(transient(m),'SHELL.COM holds the prompt');
 assert.equal(m.read(m.sym('CONMOD')),{serial:0,vdp:1,glcd:3}[board]);
 return m;
}
for(const board of ['serial','vdp','glcd']){
 test(`${board} up/down recalls, edits and executes shell history`,()=>{
  const m=setup(board),up=board==='serial'?'\x1b[A':'\x03',down=board==='serial'?'\x1b[B':'\x04';
  m.type('partial');assert.equal(held(m),'partial');
  const emptyMark=m.output.length;
  m.type(up);assert.equal(held(m),'partial');
  m.type(down);assert.equal(held(m),'partial');
  assert.match(m.text(emptyMark),/partial$/,'empty history leaves partial input alone, drawn again');
  m.type('\x08'.repeat(7));assert.equal(held(m),'');
  m.command('ECHO FIRST');m.command('ECHO SECOND');
  const mark=m.output.length;
  m.type('partial');assert.equal(held(m),'partial');
  const row=m.read(m.sym('VROW'));
  for(const [key,text] of [[up,'ECHO SECOND'],[up,'ECHO FIRST'],[up,'ECHO FIRST'],[down,'ECHO SECOND'],[down,''],[down,'']]){
   m.type(key);assert.equal(held(m),text);
   assert.equal(m.read(m.sym('VROW')),row,'no direct vertical cursor movement');
  }
  m.type(up);assert.equal(held(m),'ECHO SECOND');
  m.type('\x08'.repeat(6)+'THIRD\r');
  assert.match(m.expect(/A(:\S*)?>$/),/\r\nTHIRD\r\n/);
  m.type(up);assert.equal(held(m),'ECHO THIRD');
  assert.doesNotMatch(m.text(mark),/\x1b(?:\[|O)[AB]/,'no arrow escape is echoed');
  assert.deepEqual(m.violations,[]);
 });
}
test('SS3 and CSI arrows share the history, and a modified arrow is taken as the plain one',()=>{
 const m=setup('serial');m.command('ECHO FIRST');m.command('ECHO SECOND');
 m.type('\x1bOA');assert.equal(held(m),'ECHO SECOND');
 m.type('\x1bOA');assert.equal(held(m),'ECHO FIRST');
 m.type('\x1bOB');assert.equal(held(m),'ECHO SECOND');
 m.type('\x1b[1;5A');assert.equal(held(m),'ECHO FIRST','Ctrl+Up is Up');
 m.type('\x1bO1;5B');assert.equal(held(m),'ECHO SECOND','and Ctrl+Down, Down');
 m.type('\x1b[B');assert.equal(held(m),'');
 assert.deepEqual(m.violations,[]);
});
// A prompt's buffer holds 127 characters and the history keeps lines of at
// most 93, so a recalled line always fits.
test('a line of 93 characters is kept and recalled whole, and one of 94 is not kept',()=>{
 const m=setup('serial');
 const kept='ECHO '+'x'.repeat(88);
 m.command(kept);
 m.type('\x1b[A');assert.equal(held(m),kept);
 m.type('\x1b[B');assert.equal(held(m),'');
 m.command('ECHO '+'y'.repeat(89));
 m.type('\x1b[A');assert.equal(held(m),kept,'the longer line is not kept');
 assert.deepEqual(m.violations,[]);
});

test('program line input ignores arrows with populated shell history',async()=>{
 const image=withTransient(standardCard());
 volume(image,'A').write('LINE.COM',(await program('line')).bytes);
 const m=boot(image);
 m.command('ECHO HISTORY');
 m.type('LINE\r');
 waitLine(m,20,100_000_000,'application input');
 assert.equal(m.read(m.sym('HFLAG')),0,'prompt history is disabled inside the program');
 m.type('AB\x1b[A\x1b[BCD');
 assert.equal(held(m),'ABCD');
 m.type('\r');m.expect(/A(:\S*)?>$/);
 m.type('\x1b[A');assert.equal(held(m),'LINE','history resumes at the shell prompt');
 assert.deepEqual(m.violations,[]);
});
