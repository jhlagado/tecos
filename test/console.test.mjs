// Console devices on the Debug80 TEC-1G model: the ROM's LCD console,
// GLCD.SVC's GLCD and VDP.SVC's VDP screen, the matrix keyboard and serial
// together. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { Machine } from "./lib/machine.mjs";
import { GLCD_SVC, TEST_CLOCK, boot, fnDigit, program, romFor, standardCard, volume } from "./lib/fixtures.mjs";
import { rig } from "./lib/warmboot.mjs";
import { withTransient } from "./lib/transient.mjs";

/** A standard card with PUT.COM on A:, for a test that writes a file from the prompt. */

test("CON VDP names CRT: VDP, CON GLCD UC1: GLCD and CON LCD UC1: LCD; CON PICO is gone; a width goes after CRT or VDP alone, 80, 40 or 32, and only to a driver whose table has the width (KD-174, KD-485, KD-488)", () => {
  const image = standardCard();
  volume(image, "A").write("GLCD.SVC", GLCD_SVC);
  const m = boot(image, { tms: true, matrix: true, glcd: true });
  assert.match(m.command("CON GLCD"), /\r\nCON: GLCD\r\n/, "the report names the GLCD");
  assert.deepEqual([m.read(3) & 3, m.consoleDisplay()], [3, "glcd"], "GLCD is UC1:");
  assert.match(m.command("CON"), /\r\nCON: GLCD\r\n/);
  assert.match(m.command("CON LCD"), /\r\nCON: LCD\r\n/, "and the LCD, the same device");
  assert.deepEqual([m.read(3) & 3, m.consoleDisplay()], [3, "lcd"], "and so is the LCD");
  assert.match(m.command("CON UC1"), /\r\nCON: LCD\r\n/, "CON LCD's choice stands");
  assert.match(m.command("CON TTY"), /\r\nCON: TTY\r\n/, "serial names no display");
  assert.equal(m.read(3) & 3, 0);
  assert.match(m.command("CON VDP:"), /\r\nCON: VDP\r\n/);
  assert.equal(m.read(3) & 3, 1, "VDP is CRT:");
  m.command("CON TTY");
  for (const line of ["CON VDP 50", "CON VDP 4", "CON VDP 400", "CON VDP 4O", "CON GLCD 40", "CON LCD 20", "CON LC", "CON TTY 80", "CON VDPX", "CON VD", "CON GLC 40", "CON CRT80", "CON VDP80", "CON VDP:80", "CON PICO", "CON PICO 40"]) {
    assert.match(m.command(line), /\?\r\n/, `${line}: refused`);
    assert.equal(m.read(3) & 3, 0, `${line}: nothing changed`);
  }
  // The error names what is wrong: the width when the name is right, the word when it isn't (KS36c review).
  assert.match(m.command("CON VDP 50"), /\r\n50\?\r\n/);
  assert.match(m.command("CON PICO"), /\r\nPICO\?\r\n/, "PICO is no longer a name");
  assert.match(m.command("CON GLCD 40"), /\r\n40\?\r\n/);
  assert.match(m.command("CON CRT80"), /\r\nCRT80\?\r\n/);
  assert.equal(m.read(3) & 3, 0, "nothing changed");
  assert.deepEqual(m.violations, []);
});

function numberedLines(n) {
  return Array.from({ length: n }, (_, i) => `line ${String(i + 1).padStart(2, "0")}`).join("\n") + "\n";
}

/** Run until M waits at a pause or a prompt after output from AT. */
function settle(m, at, what) {
  m.runUntil(() => m.ready() || m.paging(at), 300_000_000, what);
}

test("SH11 TYPE fills a 24-row, 40-column screen before pausing, and long lines count as wrapped", () => {
  const image = withTransient(standardCard(), "CON VDP 40");
  const long = "x".repeat(70);
  volume(image, "A").write("WIDE.TXT", Buffer.from(`${long}\n${numberedLines(40)}`), { text: true });
  const m = boot(image, { tms: true, matrix: true, width: 40 });
  const at = m.output.length;
  m.type("TYPE WIDE.TXT\r");
  settle(m, at, "the pause");
  assert.ok(!m.ready());
  const s = m.screen();
  assert.equal(s[23], "line 22", "70 characters take two 40-column lines, and the page is all 24 rows");
  m.type(" ");
  assert.match(m.expect(/A(:\S*)?>$/, { maxCycles: 400_000_000 }), /line 40/);
});

// Keys 3-6 are up, down, left and right; key 0 is Shift, 1 Ctrl and 2 Fn.
test("Fn with an arrow sends Page Up, Page Down, Home and End, Shift and Ctrl with one xterm's modified arrows, and Shift with Tab back-tab", async () => {
  const image = standardCard();
  volume(image, "A").write("KEYS.COM", (await program("keys")).bytes);
  const m = boot(image, { tms: true, matrix: true });
  const kblast = m.sym("KBLAST");
  const chord = (mod, key) => {
    m.tec1g.applyMatrixKey(0, mod, true);
    m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
    m.runUntil(() => m.read(kblast) === key, 50_000_000, `modifier ${mod} with key ${key}`);
    m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
    m.tec1g.applyMatrixKey(0, mod, false);
    m.runUntil(() => m.read(kblast) === 0xff, 50_000_000, `release of key ${key}`);
  };
  const run = (keys) => {
    m.mark = m.output.length;
    m.typeMatrix("keys\r");
    keys();
    return m.expect(/A(:\S*)?>$/);
  };
  const hex = (t) => [...t].map((c) => c.charCodeAt(0).toString(16).toUpperCase().padStart(2, "0")).join(" ") + " ";
  for (const [key, want, pad, what] of [
    [3, "\x1b[5~", "xy", "Fn+up is Page Up, ESC [ 5 ~"],
    [4, "\x1b[6~", "xy", "Fn+down is Page Down, ESC [ 6 ~"],
    [5, "\x1b[H", "xyz", "Fn+left is Home, ESC [ H"],
    [6, "\x1b[F", "xyz", "Fn+right is End, ESC [ F"],
  ]) assert.ok(run(() => { chord(2, key); m.typeMatrix(pad); }).includes(hex(want + pad)), what);
  for (const [key, letter] of [[3, "A"], [4, "B"], [5, "D"], [6, "C"]])
    assert.ok(run(() => chord(0, key)).includes(hex(`\x1b[1;2${letter}`)), `Shift with key ${key} is ESC [ 1 ; 2 ${letter}`);
  for (const [key, letter] of [[3, "A"], [4, "B"], [5, "D"], [6, "C"]])
    assert.ok(run(() => chord(1, key)).includes(hex(`\x1b[1;5${letter}`)), `Ctrl with key ${key} is ESC [ 1 ; 5 ${letter}`);
  // KEYS.COM reads six bytes per launch, enough for two plain arrows.
  assert.ok(run(() => m.typeMatrix("\x03\x04")).includes(hex("\x1b[A\x1b[B")), "plain Up and Down are ESC [ A and B");
  assert.ok(run(() => m.typeMatrix("\x05\x06")).includes(hex("\x1b[D\x1b[C")), "plain Left and Right are ESC [ D and C");
  assert.ok(run(() => { chord(0, 9); m.typeMatrix("xyz"); }).includes(hex("\x1b[Zxyz")), "Shift with Tab, key 9, is back-tab, ESC [ Z");
  assert.ok(run(() => { chord(1, 9); m.typeMatrix("\t\txyz"); }).includes("09 09 09 78 79 7A "), "Ctrl with Tab, and Tab alone, are 09h");
  // The host's queue, as the page uses it: a queued key held with its modifier.
  assert.ok(run(() => {
    m.enqueueKey(4, 2);
    m.enqueueInput("xy", "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length), 100_000_000, "the queued keys");
  }).includes("1B 5B 36 7E 78 79 "), "enqueueKey(4, 2) is Fn+down, Page Down");
  assert.deepEqual(m.violations, []);
});

/** Press Fn and digit key D (0-9) together on M's matrix until Tecos takes it. */

test("Fn with a digit key sends F1 to F10 as xterm does, and Fn with another key its plain character", async () => {
  const image = standardCard();
  volume(image, "A").write("KEYS.COM", (await program("keys")).bytes);
  const m = boot(image, { tms: true, matrix: true });
  const run = (keys) => {
    m.mark = m.output.length;
    m.typeMatrix("keys\r");
    keys();
    return m.expect(/A(:\S*)?>$/);
  };
  assert.match(run(() => { fnDigit(m, 1); m.typeMatrix("\x03"); }), /1B 4F 50 1B 5B 41 /, "F1 is ESC O P, then up");
  assert.match(run(() => { fnDigit(m, 4); fnDigit(m, 4); }), /1B 4F 53 1B 4F 53 /, "F4 is ESC O S");
  assert.match(run(() => { fnDigit(m, 5); m.typeMatrix("x"); }), /1B 5B 31 35 7E 78 /, "F5 is ESC [ 1 5 ~");
  assert.match(run(() => { fnDigit(m, 7); m.typeMatrix("x"); }), /1B 5B 31 38 7E 78 /, "F7 is ESC [ 1 8 ~");
  assert.match(run(() => { fnDigit(m, 9); m.typeMatrix("x"); }), /1B 5B 32 30 7E 78 /, "F9 is ESC [ 2 0 ~");
  assert.match(run(() => {
    const a = 0x24, kblast = m.sym("KBLAST");
    m.tec1g.applyMatrixKey(0, 2, true);
    m.tec1g.applyMatrixKey(a >> 3, a & 7, true);
    m.runUntil(() => m.read(kblast) === a, 50_000_000, "Fn+A");
    m.tec1g.applyMatrixKey(a >> 3, a & 7, false);
    m.tec1g.applyMatrixKey(0, 2, false);
    m.runUntil(() => m.read(kblast) === 0xff, 50_000_000, "release of Fn+A");
    fnDigit(m, 0);
  }), /61 1B 5B 32 31 7E /, "Fn+A is a, and F10 is ESC [ 2 1 ~");
  assert.deepEqual(m.violations, []);
});

test("Fn gives the four characters no other key has: } ] ` and ~", async () => {
  const image = standardCard();
  volume(image, "A").write("KEYS.COM", (await program("keys")).bytes);
  const m = boot(image, { tms: true, matrix: true });
  const kblast = m.sym("KBLAST");
  const fn = (key) => {
    m.tec1g.applyMatrixKey(0, 2, true);
    m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
    m.runUntil(() => m.read(kblast) === key, 50_000_000, `Fn with key ${key}`);
    m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
    m.tec1g.applyMatrixKey(0, 2, false);
    m.runUntil(() => m.read(kblast) === 0xff, 50_000_000, `release of key ${key}`);
  };
  m.mark = m.output.length;
  m.typeMatrix("keys\r");
  for (const key of [0x3e, 0x11, 0x0e, 0x3f]) fn(key); // the key after Z, period, quote, backslash
  m.typeMatrix("{[");
  assert.match(m.expect(/A(:\S*)?>$/), /7D 5D 60 7E 7B 5B /, "}, ], ` and ~, then { and [ as before");
  assert.deepEqual(m.violations, []);
});

test("the cursor shows while a program polls for a key, and goes with the next output", async () => {
  const image = standardCard();
  volume(image, "A").write("POLL.COM", (await program("poll")).bytes);
  const m = boot(image, { tms: true, matrix: true });
  m.mark = m.output.length;
  m.typeMatrix("poll\r");
  const shown = m.sym("VCURV");
  m.runUntil(() => m.pc >= 0x0100 && m.pc < 0x0110, 100_000_000, "POLL running");
  m.runUntil(() => m.read(shown) === 1, 50_000_000, "the cursor");
  m.runUntil(() => m.waitingForInput(), 50_000_000, "the next poll");
  const row = m.read(m.sym("VROW"));
  const col = m.read(m.sym("VCOL"));
  assert.equal(m.read(m.sym("VCURV")), 1);
  assert.equal(m.cell(row, col), 0xa0, "the reverse image of a space");
  m.typeMatrix("x");
  m.expect(/A(:\S*)?>$/);
  assert.notEqual(m.cell(row, col), 0xa0, "removed before the next output");
});

test("a scroll region scrolls only its own rows", async () => {
  const image = standardCard();
  volume(image, "A").write("REGION.COM", (await program("region")).bytes);
  const m = boot(image, { tms: true, matrix: true });
  m.command("REGION");
  assert.deepEqual(m.screen().slice(0, 5), ["top", "b", "c", "d", "bottom"]);
  assert.deepEqual(m.violations, []);
});

test("on the ROM's LCD console CON CRT with no VDP.SVC keeps the LCD and says so", () => {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: standardCard(), tms: true, matrix: true, clock: TEST_CLOCK });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 80_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  m.mark = m.output.length;
  m.typeMatrix("con crt\r");
  assert.match(m.expect(/A(:\S*)?>$/), /\r\nCRT\?\r\n/);
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD")), m.consoleDisplay()], [3, 3, "lcd"], "still the LCD");
  assert.equal(m.serialText(), "");
});

for (const [what, glcd] of [["with no GLCD", false], ["with an idle GLCD", true]]) {
  const mode = 3;
}

/** Print 400 x's through function 9 with KEYS queued, returning to 0F00h; run until that return or warm boot. */

test("console output keeps the character for its column when a program's CONOUT in the RAM jump table destroys C (KE-181)", () => {
  const r = rig();
  const { m } = r;
  const at = m.sym("RAMBIOS") + 0x0d;
  const conout = m.read(at) | (m.read(at + 1) << 8);
  [0xcd, conout & 0xff, conout >> 8, 0x0e, 0x78, 0xc9].forEach((v, i) => m.write(0x0e00 + i, v)); // CALL CONOUT, LD C,"x", RET
  m.write(at, 0x00);
  m.write(at + 1, 0x0e);
  m.mark = m.output.length;
  for (const ch of "\rAB\tX") r.bdos(2, ch.charCodeAt(0));
  assert.equal(m.text(m.mark), "\rAB      X", "the tab goes to column 8");
});
