// Run examples/BOUNCE.BAS, the CALL demonstration, on an emulated TEC-1G
// with the PICO9918 and the matrix keyboard: BAZA compiles it, it claims
// the display, sets Graphics I mode through the PICO console's entries,
// draws its playfield and moves its sprites, follows the keys and gives
// the display back on Q.
import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHarness} from './tec-os-harness.mjs';
const [root,packet,compilerPath,out]=process.argv.slice(2);
assert.ok(root&&packet&&compilerPath&&out,'usage: qualify-call-demo.mjs TECOS_ROOT PACKET_OUTPUT BAZA.COM REPORT.json');
const h=await createHarness(root,packet),image=h.card(),v=h.volume(image);
v.write('BAZA.COM',readFileSync(compilerPath));v.write('BAZA.RTL',readFileSync(compilerPath.replace(/\.COM$/,'.RTL')));
v.write('BOUNCE.BAS',readFileSync(new URL('../examples/BOUNCE.BAS',import.meta.url)),{text:true});
// The later program goes on the card before boot: a host write into the
// image under a running TEC-OS bypasses its disk cache, and can collide
// with blocks the cache holds, depending on the layout BOUNCE.COM leaves.
v.write('CLAIMERR.BAS',Buffer.from('10 def call vi = rom 3: call vi, b = 1\n20 print 1 / 0\n'),{text:true});
const m=h.boot(image,{tms:true,matrix:true});
const vdp=()=>m.tec1g.state.display.tms9918.stateSnapshot();
const run=c=>{const end=m.cycles+c;m.runUntil(()=>m.cycles>=end,c+1000000,'the demonstration running');};
m.type('BAZA BOUNCE\r');assert.match(m.expect(/A>$/,{maxCycles:600000000}),/COM written\r\n/);
m.type('BOUNCE\r');run(150000000);
let s=vdp();
assert.deepEqual(Array.from(s.registers.slice(0,8)),[0,0xc2,6,0x80,0,0x36,7,1],'Graphics I with 16x16 sprites');
const title=' BAZA BASIC ON THE PICO9918 ';
assert.equal(Buffer.from(s.vram.slice(0x1802,0x1802+title.length)).toString('latin1'),title,'the title in the name table');
assert.equal(s.vram[0x1800],8,'the brick wall');
const attrs=a=>Array.from(a.slice(0x1b00,0x1b18));
let first=attrs(s.vram);
assert.deepEqual([2,3,6,7,10,11,14,15,18,19,20].map(i=>first[i]),[0,8,0,3,0,7,0,13,4,15,208],'four balls, the ship and the end of the table');
assert.equal(first[17],120,'the ship starts at X 120');
for(const k of 'DDDD'){m.typeMatrix(k);run(20000000);}
s=vdp();const moved=attrs(s.vram);
assert.equal(moved[17],144,'D moves the ship right');
assert.notDeepEqual(moved.slice(0,16),first.slice(0,16),'the balls move');
m.typeMatrix('Q');const text=m.expect(/A>$/,{maxCycles:400000000});
assert.match(text,/THANKS FOR PLAYING\. SCORE -?\d+ \r\n/,'Q gives the display back');
// A program that holds the display and stops on an error: the message
// must reach the console, so the display is given back first.
m.type('BAZA CLAIMERR\r');assert.match(m.expect(/A>$/,{maxCycles:600000000}),/COM written\r\n/);
m.type('CLAIMERR\r');assert.match(m.expect(/A>$/,{maxCycles:200000000}),/\?DIVISION BY ZERO ERROR IN 20\r\n/);
const screen=m.screen().join('\n');
assert.match(screen,/\?DIVISION BY ZERO ERROR IN 20/,'the message is on the console screen');
const report={kind:'call-demonstration',program:'examples/BOUNCE.BAS',registers:Array.from(s.registers.slice(0,8)),spritesFirst:first,spritesMoved:moved,result:'pass'};
writeFileSync(out,JSON.stringify(report,null,2));console.log(JSON.stringify({check:'call-demonstration',result:'pass'}));
