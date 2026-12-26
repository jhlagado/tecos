// What a key shows: each view of the Debugger and its help, addresses and
// decimal in Code and in the Editor, a breakpoint, completion and the
// return to the listing. One session reads them all, and what F2 and F3
// change is not the program.
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { pathToFileURL } from 'node:url';
import { boot, card, key, mode, volume, wait } from './keyboard.mjs';

const { assemble } = await import(pathToFileURL(join(process.env.TAS_ROOT, 'tools/tas.mjs')));
const F1 = [20, 2], F2 = [21, 2], F3 = [22, 2], SHIFT = 0, CTRL = 1;
const UP = 3, DOWN = 4, BS = 8, TAB = 9, ENTER = 10, ESC = 12, SPACE = 13;
const letter = c => 36 + c.charCodeAt(0) - 97;
const dir = mkdtempSync(join(tmpdir(), 'live-view-'));
let r;
try {
  writeFileSync(join(dir, 'VIEW.ASM'), `  ORG $0100
START:
  ld a,$0A
  ld hl,$03E8
  call $0200
  ret
DATA:
  DB 12
  DW 1000
`);
  r = await assemble({ dir, root: 'VIEW.ASM', out: 'VIEW.COM' });
} finally { rmSync(dir, { recursive: true, force: true }); }
const image = card(), a = volume(image, 'A');
a.write('VIEW.COM', Buffer.from(r.bytes ?? r.files.get('VIEW.COM')));
a.write('VIEW.TBG', Buffer.from(r.dbg));
const files = () => ['VIEW.COM', 'VIEW.TBG'].map(f => Buffer.from(a.read(f))), before = files();

const m = boot(image, mode), rows = () => m.lcdScreen().map(s => s.trimEnd());
const press = (k, mod) => { key(m, k, mod); return rows(); };
m.type('LIVE VIEW\r');
wait(m, /LD A,0A.*DEBUG/);
const faults = [];
const see = (what, got, ...want) => { for (const w of want) if (!got.some(r => w.test(r))) faults.push(`${what} shows ${w}: ${JSON.stringify(got)}`); };

for (const [k, name] of Object.entries({ r: 'REGISTERS', m: 'MEMORY', t: 'TEXT', n: 'NAMES', k: 'STACK', c: 'CODE' })) {
  see(name, press(letter(k)), RegExp(name));
  see('help of ' + name, press(...F1), RegExp(name + ' +HELP 1/'));
  see(name + ' after help', press(ESC), /\S/);
  press(letter('c'));
}
const code = rows();
see('Code', code, />LD A,0A/, /LD HL,03E8/);
see('Code in decimal', press(...F3), /Decimal/, />LD A,10/, /LD HL,1000/);
see('Code with no addresses', press(...F2), /^.>LD A,10/);
press(...F3);
press(...F2);
press(DOWN);
see('Code again', press(UP), /0100>LD A,0A/, /LD HL,03E8/);
see('a breakpoint', press(SPACE), /SET 0100/);
see('no breakpoint', press(SPACE), /CLEAR|0100/);

press(letter('e'));
wait(m, /EDIT/);
see('the Editor', rows(), /0100~LD A,0A/, /LD HL,03E8/);
see('the Editor in decimal', press(...F3), /LD A,10/, /LD HL,1000/);
see('the Editor with no addresses', press(...F2), /^.?~?LD A,10/);
press(...F3);
see('the Editor again', press(...F2), /0100~LD A,0A/, /LD HL,03E8/);
see('its help', press(...F1), /HELP 1\//);
press(ESC);
press(ENTER, CTRL);
for (const c of 'jp') press(letter(c));
press(SPACE);
press(letter('s'));
const typed = rows();
// The cursor shows after the last letter typed.
const row = typed.findIndex(r => /~jp s$/.test(r)), at = [0x80, 0xc0, 0x94, 0xd4][row] + typed[row]?.length;
const { lcdAddr, lcdCursorOn, lcdCursorBlink } = m.tec1g.state.lcdCtrl;
if (lcdAddr !== at || !(lcdCursorOn || lcdCursorBlink)) faults.push(`the cursor at ${lcdAddr}, not ${at}, on ${lcdCursorOn} blink ${lcdCursorBlink}`);
press(TAB);
wait(m, /JP START/i);
assert.deepEqual(press(BS), typed, 'Backspace takes the completion back');
see('Shift+Tab', press(TAB, SHIFT), /JP START/i);
see('Esc drops the draft', press(ESC), /0100~LD A,0A/);
press(ESC);
wait(m, /DEBUG/);
see('Code after the visit', rows(), /0100>LD A,0A/);
// A breakpoint set and cleared counts as a change to save.
press(letter('q'));
wait(m, /Save\? Y\/N/);
press(letter('n'));
m.runUntil(() => m.ready(), 150e6, 'quit');
assert.deepEqual(faults, []);
assert.deepEqual(m.violations, []);
assert.deepEqual(files(), before);
console.log('PASS view');
