// Console devices on the Debug80 TEC-1G model: the ROM's LCD console,
// GLCD.SVC's GLCD and VDP.SVC's VDP screen, the matrix keyboard and serial
// together. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { serializeTec1gUpdateFromRuntimeState } from "@jhlagado/debug80-runtime/platforms/tec1g/update-controller";
import { Machine } from "./lib/machine.mjs";
import { GLCD_SVC, PUT_COM, TEST_CLOCK, boot, fnDigit, program, romFor, standardCard, volume } from "./lib/fixtures.mjs";
import { rig } from "./lib/warmboot.mjs";
import { withTransient } from "./lib/transient.mjs";

/** A standard card with PUT.COM on A:, for a test that writes a file from the prompt. */
const putCard = () => {
  const image = standardCard();
  volume(image, "A").write("PUT.COM", PUT_COM);
  return image;
};

test("with the matrix keyboard the ROM's LCD console is the console from the banner on, with no file, even with a VDP and a GLCD, and nothing goes to serial (KS39, KD-485, KD-488)", () => {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: standardCard(), tms: true, glcd: true, matrix: true, clock: TEST_CLOCK });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 80_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  assert.deepEqual(m.lcdScreen(), ["Tecos 0.1 for TEC-1G", "A: SYSTEM", "B: WORK", "A:SYSTEM>"], "the banner, volumes and prompt on the LCD");
  assert.deepEqual([m.read(m.sym("VWID")), m.read(m.sym("VHGT"))], [20, 4], "the LCD's geometry");
  assert.equal(m.consoleDisplay(), "lcd");
  m.command("CON");
  assert.equal(m.serialText(), "", "nothing goes to the serial port");
  assert.equal(m.read(3) & 3, 3, "IOBYTE CON: is UC1:");
  assert.ok(m.screen().every((line) => line === ""), "the VDP stays blank: no VDP.SVC, no line for it");
  assert.ok(m.glcdScreen().every((line) => line === ""), "the GLCD stays blank: no GLCD.SVC");
});

test("without the matrix keyboard the serial terminal is the console, even with a display", () => {
  const m = boot(standardCard(), { tms: true });
  assert.match(m.serialText(), /B: WORK *\r\n\r\nA(:\S*)?>$/);
  assert.equal(m.read(3) & 3, 0, "IOBYTE CON: is TTY:");
  assert.equal(m.read(m.sym("VWID")), 0, "no screen geometry");
  assert.ok(m.screen().every((line) => line === ""), "the VDP stays blank");
});

test("CON switches the console between devices, names the display, and falls back to serial", () => {
  const m = boot(standardCard(), { tms: true, matrix: true }); // VDP.SVC and CON VDP 80, from withDisplay
  assert.match(m.command("CON"), /CON: VDP\r\n/, "the device and the display that is the console");
  m.mark = m.output.length;
  m.typeMatrix("con uc1:\r");
  m.expect(/A(:\S*)?>$/);
  assert.equal(m.read(3) & 3, 3);
  assert.equal(m.consoleDisplay(), "lcd", "UC1: with no GLCD.SVC is the LCD");
  assert.deepEqual(m.lcdScreen().slice(0, 2), ["CON: LCD", "A:SYSTEM>"]);
  m.mark = m.output.length;
  m.typeMatrix("con tty\r");
  assert.match(m.expect(/A(:\S*)?>$/), /CON: TTY\r\n/);
  assert.match(m.serialText(), /CON: TTY\r\nA(:\S*)?>$/);
  m.command("CON CRT");
  assert.ok(m.screen().some((line) => line === "CON: VDP"));
  assert.match(m.command("CON XYZ"), /\r\nXYZ\?/);
  assert.deepEqual(m.violations, []);
});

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

test("CRT: without a VDP falls back to the serial terminal", () => {
  const m = boot(standardCard(), { matrix: true });
  assert.equal(m.read(3) & 3, 3, "the LCD is chosen at boot");
  // CON CRT would load VDP.SVC, and refuses with no VDP (see below): a
  // program's IOBYTE write, as STAT CON:=CRT: makes, picks CRT: here; the
  // warm boot's prompt is the next console call.
  m.write(3, (m.read(3) & ~3) | 1);
  m.cpu.cpu.pc = 0;
  m.expect(/A(:\S*)?>$/);
  m.runUntil(() => m.ready(), 100_000_000, "the prompt after the warm boot");
  assert.match(m.serialText(), /\r\nA(:\S*)?>$/, "the prompt on serial");
  assert.match(m.command("CON"), /CON: TTY\r\n/, "no description, the mode in effect");
  assert.match(m.serialText(), /CON: TTY\r\n/);
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD"))], [0, 0], "the field holds the mode taken, TTY:");
  assert.equal(m.symbols.get("CONACT"), undefined, "CONACT is gone");
  // "VDP" is a CON name and in VDP.SVC's file name now, so no longer checked.
  for (const t of ["serial terminal", "reader and list"]) assert.equal(romFor().rom.includes(t), false, `no "${t}" in the ROM`);
});

test("the matrix keyboard types at the prompt", () => {
  const m = boot(withTransient(putCard()), { tms: true, matrix: true }); // DIR is the transient shell's
  m.mark = m.output.length;
  m.typeMatrix("put 1 key.com\r");
  m.expect(/A(:\S*)?>$/);
  m.command("DIR /W");
  assert.match(m.screen().join("\n"), /KEY\.COM/);
  m.mark = m.output.length;
  m.typeMatrix("Era \"key.com\r");
  assert.match(m.expect(/A(:\S*)?>$/), /Era "key\.com/);
  assert.deepEqual(m.violations, []);
});

test("the host model types 01h, 02h and 07h on the matrix as Ctrl with A, B and G, not as the Ctrl, Fn or Caps Lock key", async () => {
  const card = standardCard();
  volume(card, "A").write("KEYS.COM", (await program("keys")).bytes);
  const m = boot(card, { tms: true, matrix: true });
  const from = m.output.length;
  m.typeMatrix("keys\r");
  m.runUntil(() => m.waitingForInput(), 50_000_000, "KEYS's first read");
  m.typeMatrix("\x01\x02\x07\x08\x0dz");
  m.runUntil(() => m.ready(), 50_000_000, "the prompt after KEYS");
  // z as 7Ah, not 5Ah, also shows that ^G left Caps Lock alone.
  assert.match(m.text(from), /01 02 07 08 0D 7A /, "^A, ^B and ^G as Ctrl with A, B and G; Backspace, Return and z as their own keys");
});

test("the video terminal implements its ANSI subset", async () => {
  const image = standardCard();
  volume(image, "A").write("TERM.COM", (await program("term")).bytes);
  const m = boot(image, { tms: true, matrix: true });
  m.command("TERM");
  const s = m.screen();
  assert.equal(s[0], "AB");
  assert.equal(s[4], "         XR");
  assert.equal(m.cell(4, 9), 0x58);
  assert.equal(m.cell(4, 10), 0xd2, "reverse R");
  m.command("TERM S");
  const t = m.screen();
  assert.equal(t[21], "L29");
  assert.equal(t[0], "L08");
  assert.equal(t[23], "A:SYSTEM>");
});

test("CON VDP 32 uses TMS9918 Graphics I", () => {
  const m = boot(standardCard(), { tms: true, matrix: true, width: 32 });
  assert.ok(m.screen(32).includes("A:SYSTEM>"));
  assert.equal(m.tec1g.state.display.tms9918.stateSnapshot().registers[1], 0xc0);
});

test("with the serial terminal the console, the ROM leaves the 20 x 4 LCD blank: it keeps no status rows", () => {
  const m = boot(standardCard());
  const lcd = serializeTec1gUpdateFromRuntimeState(m.tec1g.state).lcd;
  const row = (r) => String.fromCharCode(...lcd.slice(r * 20, r * 20 + 20)).trim();
  assert.deepEqual([0, 1, 2, 3].map(row), ["", "", "", ""]);
  assert.match(m.serialText(), /\r\nA: SYSTEM {5}\r\nB: WORK {7}\r\n/, "the banner and the drives go to the console");
});

// The packed listing is the transient shell's DIR /W.
test("DIR packs the names to fit the display, a space between, and says NO FILE for none", () => {
  const image = standardCard();
  const a = volume(image, "A");
  for (const n of ["COPY.COM", "TERM.COM", "PROBE.COM", "MANUAL.TXT", "README.TXT", "X"]) a.write(n, new Uint8Array(300));
  const tms = boot(withTransient(image), { tms: true, matrix: true, width: 40 }); // SHELL.COM, VDP.SVC and STARTUP.CMD join them on A:
  tms.command("DIR /W");
  const s = tms.screen();
  const at = s.indexOf("A:SYSTEM>DIR /W");
  assert.deepEqual(s.slice(at + 1, at + 5), [
    "COPY.COM TERM.COM PROBE.COM MANUAL.TXT",
    "README.TXT X SHELL.COM STARTUP.CMD",
    "VDP.SVC",
    "A:SYSTEM>",
  ]);
  const small = standardCard();
  for (const n of ["COPY.COM", "TERM.COM", "PROBE.COM", "MANUAL.TXT", "README.TXT", "X"]) volume(small, "A").write(n, new Uint8Array(300));
  const glcd = boot(withTransient(small), { matrix: true, display: "glcd" }); // GLCD.SVC and STARTUP.CMD, not COM files
  glcd.command("DIR /W *.COM");
  const g = glcd.glcdScreen();
  const from = g.indexOf("COPY.COM TERM.COM");
  assert.deepEqual(g.slice(from, from + 3), ["COPY.COM TERM.COM", "PROBE.COM SHELL.COM", "A:SYSTEM>"], "21 columns: the next name goes to a new row when it would not fit");
  assert.match(tms.command("DIR /W B:"), /\r\nNO FILE\r\n/);
});

test("GLCD.SVC makes the GLCD the console when no TMS9918 answers", () => {
  const m = boot(withTransient(putCard()), { matrix: true, display: "glcd" }); // DIR is the transient shell's
  // The ROM's LCD console from cold boot, then GLCD.SVC from STARTUP.CMD:
  // the prompt on the GLCD, nothing on serial.
  assert.equal(m.serialText(), "");
  assert.equal(m.consoleDisplay(), "glcd");
  assert.ok(m.glcdScreen().includes("A:SYSTEM>"));
  m.mark = m.output.length;
  m.typeMatrix("put 1 g.com\r");
  m.expect(/A(:\S*)?>$/);
  m.command("DIR /W");
  assert.ok(m.glcdScreen().some((row) => row.split(" ").includes("G.COM")), "G.COM in the packed listing");
  assert.deepEqual(m.violations, []);
});

function numberedLines(n) {
  return Array.from({ length: n }, (_, i) => `line ${String(i + 1).padStart(2, "0")}`).join("\n") + "\n";
}

/** Run until M waits at a pause or a prompt after output from AT. */
function settle(m, at, what) {
  m.runUntil(() => m.ready() || m.paging(at), 300_000_000, what);
}

test("SH11 TYPE pauses at each full screen of the 8-row GLCD, the pause its bottom-right cell inverted, and can be stopped", () => {
  const image = withTransient(standardCard());
  volume(image, "A").write("LINES.TXT", Buffer.from(numberedLines(20)), { text: true });
  const m = boot(image, { matrix: true, display: "glcd" }); // GLCD.SVC after the shell
  m.runUntil(() => m.ready() && m.consoleDisplay() === "glcd", 400_000_000, "the GLCD's prompt");
  const at = m.output.length;
  m.type("TYPE LINES.TXT\r");
  settle(m, at, "the first pause");
  assert.ok(!m.ready());
  assert.deepEqual(m.glcdScreen(), Array.from({ length: 8 }, (_, i) => `line 0${i + 1}`), "every row, none taken for [more]");
  m.type(" ");
  settle(m, at, "the second pause");
  assert.equal(m.glcdScreen()[7], "line 16");
  m.type("q");
  m.expect(/A(:\S*)?>$/);
  assert.doesNotMatch(m.text(at), /line 17|\[more\]/);
  assert.deepEqual(m.violations, []);
});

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

test("SH11 a long DIR pauses too", () => {
  const image = withTransient(standardCard());
  const a = volume(image, "A");
  for (let i = 0; i < 30; i += 1) a.write(`F${i}.DAT`, new Uint8Array(1)); // with SHELL.COM, STARTUP.CMD and GLCD.SVC, 33
  const m = boot(image, { matrix: true, display: "glcd" });
  m.runUntil(() => m.ready() && m.consoleDisplay() === "glcd", 400_000_000, "the GLCD's prompt");
  const at = m.output.length;
  // The packed listing, which pages through the ROM's TN_PAGE.
  m.type("DIR /W\r");
  let pauses = 0;
  for (;;) {
    settle(m, at, "the listing");
    if (m.ready()) break;
    pauses += 1;
    m.type(" ");
  }
  const all = m.text(at);
  assert.equal(pauses, 1, "33 names packed two or three to a 21-column row, 17 rows, at 8 rows a screen");
  assert.match(all, /\r\nF2\d\.DAT F2\d\.DAT\r\n/, "two of these to a row, the third past 21 columns");
  assert.match(all, /F29\.DAT GLCD\.SVC\r\nA(:\S*)?>$/);
});

test("matrix arrow keys arrive as ANSI cursor sequences", async () => {
  const image = standardCard();
  volume(image, "A").write("KEYS.COM", (await program("keys")).bytes);
  const m = boot(image, { tms: true, matrix: true });
  m.mark = m.output.length;
  m.typeMatrix("keys\r");
  m.typeMatrix("\x03\x05"); // up, left
  assert.match(m.expect(/A(:\S*)?>$/), /1B 5B 41 1B 5B 44 /);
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

test("CON VDP 80 gives the VDP's 80 x 24 text mode", () => {
  const image = withTransient(standardCard()); // DIR and TYPE are the shell's
  const a = volume(image, "A");
  for (const n of ["COPY.COM", "TERM.COM", "PROBE.COM", "MANUAL.TXT", "README.TXT", "X"]) a.write(n, new Uint8Array(300));
  a.write("WIDE.TXT", Buffer.from(`${"y".repeat(79)}Z\n${"w".repeat(85)}\n`), { text: true });
  const m = boot(image, { tms: true, matrix: true, width: 80 });
  const r = m.tec1g.state.display.tms9918.stateSnapshot().registers;
  assert.equal(r[0], 0x04, "R0: 80-column text");
  assert.equal(r[1], 0xd0, "R1: 16K VRAM, display on, text mode");
  assert.equal(r[2], 0x07, "R2: names at 1000h");
  assert.equal(m.read(m.sym("VWID")), 80);
  m.command("DIR /W");
  let s = m.screen();
  let at = s.indexOf("A:SYSTEM>DIR /W");
  assert.equal(s[at + 1], "SHELL.COM STARTUP.CMD COPY.COM TERM.COM PROBE.COM MANUAL.TXT README.TXT X", "80 columns: WIDE.TXT would pass them");
  m.command("TYPE WIDE.TXT");
  s = m.screen();
  at = s.indexOf("A:SYSTEM>TYPE WIDE.TXT");
  assert.equal(s[at + 1], `${"y".repeat(79)}Z`, "80 characters fill one line");
  assert.equal(s[at + 2], "w".repeat(80));
  assert.equal(s[at + 3], "wwwww");
  assert.equal(s[at + 5], "A:SYSTEM>");
});

test("the video terminal inserts and deletes characters and lines", async () => {
  const image = standardCard();
  volume(image, "A").write("INSDEL.COM", (await program("insdel")).bytes);
  const m = boot(image, { tms: true, matrix: true });
  m.command("INSDEL");
  const s = m.screen();
  assert.deepEqual(s.slice(0, 4), ["ABxyCDE", "", "row3", "row4"]);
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

test("a row move on the VDP is built out of sight and shown when the program asks for a key", async () => {
  const image = standardCard();
  volume(image, "A").write("FLIP.COM", (await program("flip")).bytes);
  const m = boot(image, { tms: true, matrix: true });
  m.mark = m.output.length;
  m.typeMatrix("flip\r");
  m.runUntil(() => m.pc === m.sym("VTMEND"), 100_000_000, "the end of the move");
  assert.deepEqual(m.screen().slice(0, 3), ["L1", "L2", "L3"], "the shown page is untouched");
  const page = m.tmsLayout().base;
  m.runUntil(() => m.tmsLayout().base !== page, 100_000_000, "the flip");
  assert.deepEqual(m.screen().slice(0, 3), ["L2", "L3", ""], "the moved rows appear at once");
  m.expect(/A(:\S*)?>$/);
  assert.deepEqual(m.violations, []);
});

test("a second row move with no key asked between shows the first before it is built, the rows intact", () => {
  const m = boot(standardCard(), { tms: true, matrix: true });
  /** Bytes through BIOS CONOUT, then BIOS CONST if asked, from a stub at 0200h. */
  const out = (text, constAfter = false) => {
    const code = [];
    for (const ch of text) code.push(0x0e, ch.charCodeAt(0), 0xcd, 0x0c, 0xbf);
    if (constAfter) code.push(0xcd, 0x06, 0xbf);
    code.push(0x18, 0xfe);
    code.forEach((v, i) => m.write(0x200 + i, v));
    const end = 0x200 + code.length - 2;
    Object.assign(m.cpu.cpu, { sp: 0x100, pc: 0x200 });
    m.runUntil(() => m.pc === end, 100_000_000, JSON.stringify(text));
  };
  out("\x1b[2J\x1b[HL1\r\nL2\r\nL3\r\nL4\r\nL5", true);
  const rows = ["L1", "L2", "L3", "L4", "L5"];
  assert.deepEqual(m.screen().slice(0, 5), rows);
  out("\x1b[3;1H\x1b[L");
  const before = m.tmsLayout().base;
  assert.deepEqual(m.screen().slice(0, 5), rows, "the first move out of sight");
  out("\x1b[1;1HX");
  out("\x1b[3;1H\x1b[L");
  assert.notEqual(m.tmsLayout().base, before, "the first move shown when the second began");
  assert.deepEqual(m.screen().slice(0, 6), ["X1", "L2", "", "L3", "L4", "L5"], "the first move, shown");
  out("", true);
  assert.deepEqual(m.screen().slice(0, 6), ["X1", "L2", "", "", "L3", "L4"], "the second at the next CONST, the rows above it copied across");
  assert.deepEqual(m.violations, []);
});

test("a VDP board with no matrix keyboard and no startup file keeps the serial console; CON CRT with no VDP.SVC is refused", () => {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: standardCard(), tms: true, clock: TEST_CLOCK });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 80_000_000 });
  assert.equal(m.read(3) & 3, 0, "TTY:");
  assert.match(m.serialText(), /A(:\S*)?>$/);
  assert.match(m.command("CON CRT"), /\r\nCRT\?\r\n/);
  assert.equal(m.read(m.sym("CONMOD")), 0, "still the serial terminal");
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
  test(`UNLOAD removes VDP.SVC and the console goes back to the ROM's LCD console ${what}`, () => {
    const s = boot(standardCard());
    const stub = s.read(6) | (s.read(7) << 8);
    const m = boot(standardCard(), { tms: true, matrix: true, glcd });
    const word = (a) => m.read(a) | (m.read(a + 1) << 8);
    assert.equal(m.read(3) & 3, 1);
    assert.equal(word(6), word(m.sym("PZTOP")) & 0xff00, "VDP.SVC is the resident below the BDOS");
    assert.equal(word(m.sym("VPUTV")), word(word(m.sym("VDVEC"))), "the vector is its table's");
    m.mark = m.output.length;
    m.typeMatrix("unload\r");
    m.expect(/A(:\S*)?>$/);
    assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD"))], [mode, mode], "the field takes the mode in effect, UC1:");
    assert.equal(m.consoleDisplay(), "lcd");
    assert.equal(word(6), stub, "its pages given back to the TPA");
    assert.equal(word(m.sym("VDVEC")), 0, "its table dropped");
    assert.deepEqual(m.violations, []);
  });
}

test("cold boot lists each drive's whole 11-character label, its spaces too (KS38b's DRVLAB)", () => {
  const m = boot(standardCard());
  assert.match(m.serialText(), /\r\nA: SYSTEM {5}\r\nB: WORK {7}\r\n/);
});

test("SHOWVOL lists the drives without touching LINEBUF, the video terminal's buffer (KS38b's review)", () => {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: standardCard(), clock: TEST_CLOCK });
  const [showvol, linebuf] = ["SHOWVOL", "LINEBUF"].map((n) => m.sym(n));
  m.runUntil(() => m.pc === showvol, 80_000_000, "SHOWVOL");
  const sp = m.cpu.cpu.sp, back = m.read(sp) | (m.read(sp + 1) << 8);
  for (let i = 0; i < 80; i += 1) m.write(linebuf + i, 0x5a);
  m.runUntil(() => m.pc === back && m.cpu.cpu.sp === sp + 2, 20_000_000, "SHOWVOL's return");
  assert.deepEqual(Array.from({ length: 80 }, (_, i) => m.read(linebuf + i)), new Array(80).fill(0x5a));
  assert.match(m.serialText(), /A: SYSTEM {5}\r\nB: WORK {7}\r\n/);
});

/** Print 400 x's through function 9 with KEYS queued, returning to 0F00h; run until that return or warm boot. */
function printWith(keys) {
  const r = rig();
  const { m } = r;
  const text = 0x2000;
  [...Buffer.from("x".repeat(400)), 0x24].forEach((v, i) => m.write(text + i, v));
  m.write(0x0ffe, 0x00);
  m.write(0x0fff, 0x0f);
  Object.assign(m.cpu.cpu, { c: 9, d: text >> 8, e: text & 0xff, sp: 0x0ffe, pc: 0x0005 });
  m.mark = m.output.length;
  m.enqueueInput(keys);
  const wboot = m.sym("RAMBIOS") + 3;
  m.runUntil(() => (m.pumpInput(), m.pc === 0x0f00 || m.pc === wboot), 200_000_000, "the end of the output");
  return { r, m, warm: m.pc === wboot, printed: m.text(m.mark).split("x").length - 1 };
}

for (const [name, key] of [["^C", "\x03"], ["^S", "\x13"], ["^P", "\x10"], ["a letter", "q"]]) {
  test(`${name} typed during output neither pauses nor ends it, and is kept for the next read (KE-180)`, () => {
    const { r, m, warm, printed } = printWith(key);
    assert.ok(!warm, "the program returned");
    assert.equal(printed, 400, "every byte printed");
    assert.equal(m.read(m.sym("PENDING")), 1, "a key kept");
    assert.equal(m.read(m.sym("PENDCHR")), key.charCodeAt(0), "the key typed");
    // Function 6 reads the kept key, unlike CP/M 2.2's, which bypassed it.
    assert.equal(r.bdos(6, 0xff), key.charCodeAt(0), "function 6 returns it");
  });
}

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
