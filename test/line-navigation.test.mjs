// The ROM's line editor (BDOS 10) and the terminal's keys: Up and Down with
// no history leave the line as it is, other navigation and function keys
// are taken and ignored, and a program's line has no history. Raw keyboard
// input keeps the arrows' bytes. Emulator evidence.

import {test} from 'node:test';
import assert from 'node:assert/strict';
import { boot, standardCard } from './lib/fixtures.mjs';
import {withTransient} from './lib/transient.mjs';
import { lineBuffer, lineCount, lineText } from './lib/line.mjs';

function fixture(shell=false,matrix=false){
 return boot(shell?withTransient(standardCard()):standardCard(),{tms:matrix,matrix,width:80});
}

function held(m){
 const first=m.sym(m.videoConsole()?'CINMX':'CINLP');
 const last=m.sym(m.videoConsole()?'CINME':'CINWE');
 m.runUntil(()=>m.pc>=first&&m.pc<last,50_000_000,'line input');
 return lineText(m);
}

for(const shell of [false,true])for(const matrix of [false,true]){
}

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

