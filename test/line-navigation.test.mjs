// The ROM's line editor (BDOS 10) and the terminal's keys: Up and Down with
// no history leave the line as it is, other navigation and function keys
// are taken and ignored, and a program's line has no history. Raw keyboard
// input keeps the arrows' bytes. Emulator evidence.

import {test} from 'node:test';
import assert from 'node:assert/strict';
import {boot,program,romFor,standardCard,volume,withShell} from './lib/fixtures.mjs';
import {Machine} from './lib/machine.mjs';
import {lineBuffer,lineCount,lineText,waitLine} from './lib/line.mjs';

const ECHO=(await program('echo')).bytes;

function fixture(shell=false,matrix=false){
 const card=standardCard();
 if(!shell)volume(card,'A').write('ECHO.COM',ECHO);
 return boot(shell?withShell(card):card,{tms:matrix,matrix,width:80});
}

function held(m){
 const first=m.sym(m.videoConsole()?'CINMX':'CINLP');
 const last=m.sym(m.videoConsole()?'CINME':'CINWE');
 m.runUntil(()=>m.pc>=first&&m.pc<last,50_000_000,'line input');
 return lineText(m);
}

for(const shell of [false,true])for(const matrix of [false,true]){
 test(`${shell?'shell':'ROM CCP'} ${matrix?'matrix':'serial'} Up and Down with no history keep the partial command and the cursor`,()=>{
  const m=fixture(shell,matrix);
  m.type('ECHO ');assert.equal(held(m),'ECHO ');
  const pos=()=>[m.read(m.sym('VROW')),m.read(m.sym('VCOL'))];
  for(const key of matrix?['\x03','\x04']:['\x1b[A','\x1b[B']){
   const before=pos(),mark=m.output.length;
   m.type(key);
   assert.equal(held(m),'ECHO ');
   assert.deepEqual(pos(),before);
   assert.doesNotMatch(m.text(mark),/\x1b/,'no navigation byte is echoed');
  }
  m.type('ARROW-CANARY\r');
  assert.match(m.expect(/A(:\S*)?>$/),/\r\nARROW-CANARY\r\n/);
  assert.deepEqual(m.violations,[]);
 });
}

test('line input takes CSI and SS3 navigation and function keys and puts nothing in the line',()=>{
 const m=fixture(true);
 m.type('ECHO ');
 assert.equal(held(m),'ECHO ');
 const mark=m.output.length;
 m.type('\x1b[1;5A\x1b[1;2B\x1b[1~\x1b[3~\x1bOH\x1bOF\x1bOP\x1bOQ\x1bOR\x1bOS');
 assert.equal(held(m),'ECHO ');
 assert.doesNotMatch(m.text(mark),/[\x1b~]/);
 m.type('ARROW-CANARY\r');
 assert.match(m.expect(/A(:\S*)?>$/),/\r\nARROW-CANARY\r\n/);
 assert.deepEqual(m.violations,[]);
});

// A lone Esc is dropped and the key after it read as itself; ESC [ or ESC O
// takes the bytes below 40h that follow, and its final byte ends it.
test('Escape before an ordinary key, another Escape, or an unfinished sequence',()=>{
 const m=fixture();
 for(const [input,want] of [['EC\x1bHO ONE\r','ONE'],['ECHO \x1b\x1bTWO\r','TWO'],['ECHO THREE\x1b[\rZ\r','THREE']]){
  const mark=m.output.length;
  m.type(input);
  assert.match(m.expect(/A(:\S*)?>$/,{from:mark}),new RegExp(`\\r\\n${want}\\r\\n`),JSON.stringify(input));
 }
 assert.deepEqual(m.violations,[]);
});

test('navigation does not take the last free byte or end a full line early',()=>{
 const m=fixture();
 m.type('ECHO ');held(m);
 m.write(lineBuffer(m),6);
 m.type('\x1b[A\x1b[B\x1b[C');
 assert.equal(held(m),'ECHO ');
 assert.equal(lineCount(m),5);
 m.type('X');
 assert.match(m.expect(/A(:\S*)?>$/),/\r\nX\r\n/);
 assert.deepEqual(m.violations,[]);
});

test('a program uses the same function 10, with no history, while raw keyboard input keeps arrow bytes',async()=>{
 const card=standardCard();
 volume(card,'A').write('LINE.COM',(await program('line')).bytes);
 volume(card,'A').write('KEYS.COM',(await program('keys')).bytes);
 const m=boot(card,{tms:true,matrix:true});
 m.type('LINE\r');
 waitLine(m,20,100_000_000,'program line input');
 m.type('AB\x03\x04CD');
 assert.equal(held(m),'ABCD');
 m.type('\r');m.expect(/A(:\S*)?>$/);
 const mark=m.output.length;
 m.type('KEYS\r');m.type('\x03\x05');
 assert.match(m.expect(/A(:\S*)?>$/,{from:mark}),/1B 5B 41 1B 5B 44 /);
 assert.deepEqual(m.violations,[]);
});

test('without LINKEY decoding escapes, an arrow would put [A in the line',()=>{
 const {rom,symbols}=romFor();
 const at=symbols.get('LINKEY')-0xc000;
 assert.deepEqual([...rom.subarray(at+3,at+6)],[0xfe,0x1b,0xc0],'CP ESC, RET NZ');
 rom[at+5]=0xc9;
 const m=new Machine({rom,symbols,sdImage:standardCard()});
 m.expect(/A:\S*>$/);
 m.runUntil(()=>m.ready(),100_000_000,'the control prompt');
 m.type('AB\x1b[A');
 assert.equal(held(m),'AB[A');
 const ok=fixture();ok.type('AB\x1b[A');
 assert.equal(held(ok),'AB','with it the arrow is taken whole');
 assert.deepEqual(m.violations,[]);
});
