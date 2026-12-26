import {test} from 'node:test';
import assert from 'node:assert/strict';
import { boot, standardCard } from './lib/fixtures.mjs';
import {transient,withTransient} from './lib/transient.mjs';
import { lineText } from './lib/line.mjs';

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
 if (board === "serial") test(`${board} up/down recalls, edits and executes shell history`,()=>{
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
test('the matrix Ctrl arrows reach the prompt whole: Ctrl+Up and Ctrl+Down walk the history and Ctrl+Left and Ctrl+Right leave the line',()=>{
 const m=setup('vdp');m.command('ECHO FIRST');m.command('ECHO SECOND');
 const kblast=m.sym('KBLAST');
 const ctrl=(key)=>{
  m.tec1g.applyMatrixKey(0,1,true);m.tec1g.applyMatrixKey(0,key,true);
  m.runUntil(()=>m.read(kblast)===key,50_000_000,`Ctrl with key ${key}`);
  m.tec1g.applyMatrixKey(0,key,false);m.tec1g.applyMatrixKey(0,1,false);
  m.runUntil(()=>m.read(kblast)===0xff,50_000_000,`release of key ${key}`);
 };
 const mark=m.output.length;
 ctrl(3);assert.equal(held(m),'ECHO SECOND','Ctrl+Up is Up');
 ctrl(3);assert.equal(held(m),'ECHO FIRST');
 ctrl(4);assert.equal(held(m),'ECHO SECOND','Ctrl+Down is Down');
 ctrl(5);ctrl(6);assert.equal(held(m),'ECHO SECOND','Ctrl+Left and Ctrl+Right add nothing');
 m.type('\r');assert.match(m.expect(/A(:\S*)?>$/),/\r\nSECOND\r\n/);
 assert.doesNotMatch(m.text(mark),/1;5/,'no part of a sequence is echoed');
 assert.deepEqual(m.violations,[]);
});

