// The ROM's console on the 20 x 4 character LCD (KD-488): with the matrix
// keyboard it is the console from cold boot, with no file; GLCD.SVC and
// VDP.SVC take the console from it, the first that STARTUP.CMD names on a
// board with both, and CON LCD, removal and warm boot give it back. INFO's B
// names the display that is the console (ABI 6.6). TN_LSAV lends the panel to
// a debugger, and TBUG runs unchanged on it. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { resolve } from "node:path";
import { Machine } from "./lib/machine.mjs";
import { GLCD_SVC, ROOT, TEST_CLOCK, VDP_SVC, program, romFor, standardCard, startupFile, volume, withShell } from "./lib/fixtures.mjs";

const INFO_COM = (await program("info")).bytes;
const LSAV_COM = (await program("lsav")).bytes;

/** A card with the shell, both display services, INFO.COM, LSAV.COM and FILES, and STARTUP.CMD's LINES after the shell's. */
function card(lines = [], files = {}) {
  const image = withShell(standardCard(), ...lines);
  const a = volume(image, "A");
  a.write("VDP.SVC", VDP_SVC);
  a.write("GLCD.SVC", GLCD_SVC);
  a.write("INFO.COM", INFO_COM);
  a.write("LSAV.COM", LSAV_COM);
  for (const [name, bytes] of Object.entries(files)) a.write(name, bytes);
  return image;
}

/** IMAGE booted to its first prompt on a board with OPTS. */
function board(image, opts = { matrix: true }) {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, ...opts });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 300_000_000 });
  m.runUntil(() => m.ready(), 300_000_000, "the first input request");
  return m;
}

/** INFO.COM's B, L and H. */
function info(m) {
  const out = m.command("INFO");
  const [, b, l, h] = /B=([0-9A-F]{2}) L=([0-9A-F]{2}) H=([0-9A-F]{2})/.exec(out);
  return { b: parseInt(b, 16), l: parseInt(l, 16), h: parseInt(h, 16) };
}

const text = (lines) => Buffer.from(lines.map((l) => `${l}\r\n`).join("") + "\x1a", "latin1");

test("cold boot with the matrix keyboard: the LCD is the console, 20 x 4, with no file; INFO's B says so", () => {
  const image = standardCard();
  volume(image, "A").write("INFO.COM", INFO_COM);
  const m = board(image);
  assert.equal(m.consoleDisplay(), "lcd");
  assert.equal(m.read(m.sym("CONMOD")), 3, "UC1:");
  assert.deepEqual(m.lcdScreen(), ["Tecos 0.1 for TEC-1G", "A: SYSTEM", "B: WORK", "A:SYSTEM>"], "the banner, the volumes and the prompt, no blank row between");
  assert.deepEqual(info(m), { b: 0x09, l: 20, h: 4 }, "HWBMTX and HWBLCD; 20 columns, 4 rows");
  assert.deepEqual(m.lcdScreen().slice(-3), ["A:SYSTEM>INFO", "B=09 L=14 H=04", "A:SYSTEM>"]);
  const at = m.output.length;
  m.type("\r");
  m.runUntil(() => m.ready() && /\r\nA:SYSTEM>$/.test(m.text(at)), 200_000_000, "the prompt after Return alone");
  assert.deepEqual(m.lcdScreen().slice(-3), ["B=09 L=14 H=04", "A:SYSTEM>", "A:SYSTEM>"], "Return alone: a new row, as its row holds the prompt");
});

test("with the Matrix switch off the console is serial and the LCD the status display, as before", () => {
  const m = board(standardCard(), { matrix: false });
  assert.equal(m.consoleDisplay(), "serial");
  assert.deepEqual(m.lcdScreen(), ["Tecos 0.1  TEC-1G", "A: SYSTEM", "B: WORK", ""]);
});

test("a long line wraps at 20 columns, and the shell's DIR and TYPE stop at [more] a row short of the four", () => {
  const long = "abcdefghijklmnopqrstuvwxyz0123";
  const files = { "LONG.TXT": text([long]), "LINES.TXT": text(Array.from({ length: 9 }, (_, i) => `line ${i + 1}`)) };
  for (let i = 0; i < 8; i += 1) files[`F${i}.DAT`] = new Uint8Array(128);
  const m = board(card([], files));
  m.command("TYPE LONG.TXT");
  assert.deepEqual(m.lcdScreen(), ["XT", "abcdefghijklmnopqrst", "uvwxyz0123", "A:SYSTEM>"], "the command's line and the file's each on two rows");
  const at = m.output.length;
  m.type("TYPE LINES.TXT\r");
  m.runUntil(() => m.waitingForInput() && /\[more\]$/.test(m.text(at)), 200_000_000, "[more]");
  assert.deepEqual(m.lcdScreen(), ["line 1", "line 2", "line 3", "[more]"], "three lines and the pause");
  m.type(" ");
  m.runUntil(() => m.waitingForInput() && /\[more\]$/.test(m.text(at).slice(-8)) && m.lcdScreen()[0] === "line 4", 200_000_000, "the next [more]");
  assert.deepEqual(m.lcdScreen(), ["line 4", "line 5", "line 6", "[more]"]);
  while (!m.ready()) {
    m.type(" ");
    m.runUntil(() => m.waitingForInput(), 200_000_000, "the next key wait");
  }
  const dir = m.output.length;
  m.type("DIR\r");
  m.runUntil(() => m.waitingForInput() && /\[more\]$/.test(m.text(dir)), 200_000_000, "DIR's [more]");
  assert.equal(m.lcdScreen()[3], "[more]", "DIR pauses on the fourth row");
});

test("TN_LSAV lends the panel: console output goes to the text alone until it comes back, then the rows are the console's", () => {
  const m = board(card());
  const at = m.output.length;
  m.type("LSAV\r");
  m.runUntil(() => m.waitingForInput() && /lent\r\n$/.test(m.text(at)), 200_000_000, "LSAV's key wait");
  assert.deepEqual(m.lcdScreen(), ["B: WORK", "BORROWED", "A:SYSTEM>LSAV", ""], "the panel shows the console's rows as they were lent and the borrower's row, not the console's lent");
  assert.notEqual(m.read(m.sym("LCLENT")), 0, "lent");
  const lctext = String.fromCharCode(...Array.from({ length: 80 }, (_, i) => m.read(m.sym("LCTEXT") + i) & 0x7f));
  assert.match(lctext, /A:SYSTEM>LSAV {7}lent {16}/, "the console's text has the echo and the output");
  m.type("x");
  m.runUntil(() => m.ready(), 200_000_000, "the prompt");
  assert.equal(m.read(m.sym("LCLENT")), 0);
  assert.deepEqual(m.lcdScreen(), ["lent", "x", "back", "A:SYSTEM>"], "given back, the panel shows the console's text and the borrower's row has gone");
});

test("a program that writes the LCD while it is the console shares it until warm boot, which sets the panel up again and writes the console's rows back", () => {
  const m = board(card());
  const at = m.output.length;
  m.type("LSAV /W\r");
  m.runUntil(() => m.waitingForInput() && /lent\r\n$/.test(m.text(at)), 200_000_000, "the key wait");
  assert.match(m.lcdScreen()[1], /^BORROWED/, "the program's row is on the panel");
  m.tec1g.state.lcdCtrl.lcd.fill(0x2a, 60, 80);
  m.type("x");
  m.runUntil(() => m.ready(), 200_000_000, "the prompt");
  assert.deepEqual(m.lcdScreen(), ["A:SYSTEM>LSAV /W", "lent", "x", "A:SYSTEM>"], "warm boot wrote the console's four rows, the program's row and the stars gone");
});

test("both displays: STARTUP.CMD's first display line takes the console and the second gives way quietly; CON switches among the three", () => {
  const both = { matrix: true, tms: true, glcd: true };
  let m = board(card(["VDP.SVC", "GLCD.SVC"]), both);
  assert.equal(m.consoleDisplay(), "vdp", "VDP.SVC first: the VDP");
  assert.doesNotMatch(m.text(0), /GLCD\.SVC\?/, "GLCD.SVC's line passed quietly");
  assert.match(m.command("SERVICES"), /VDP +3\r\nSHELL/, "and left nothing");
  assert.equal(info(m).b & 0x4c, 0x40, "HWBVDC");
  m.command("CON GLCD");
  assert.equal(m.consoleDisplay(), "glcd");
  assert.equal(info(m).b & 0x4c, 0x04, "HWBGLCD");
  assert.match(m.glcdScreen().join("\n"), /B=.. L=15 H=08/, "on the GLCD, 21 x 8");
  m.command("CON LCD");
  assert.equal(m.consoleDisplay(), "lcd");
  assert.deepEqual(info(m), { b: 0x2b, l: 20, h: 4 }, "HWBMTX, HWBVDP, HWBLCD and HWBLCW (CON LCD's choice)");
  m.command("CON VDP");
  assert.equal(m.consoleDisplay(), "vdp");
  m.command("CON UC1");
  assert.equal(m.consoleDisplay(), "lcd", "UC1: stays the LCD after CON LCD");
  m.command("CON GLCD");
  assert.equal(m.consoleDisplay(), "glcd", "CON GLCD reuses the resident GLCD.SVC");
  assert.match(m.command("SERVICES"), /GLCD +4\r\nVDP +3\r\nSHELL/);
  m.command("UNLOAD");
  assert.equal(m.consoleDisplay(), "lcd", "removing GLCD.SVC hands CON: back to the LCD");
  m.command("CON VDP");
  m.command("UNLOAD");
  assert.equal(m.consoleDisplay(), "lcd", "and removing VDP.SVC too");
  assert.deepEqual(m.lcdScreen(), ["", "A:SYSTEM>", "", ""], "the LCD cleared for the console by the new line before the prompt");

  m = board(card(["GLCD.SVC", "VDP.SVC"]), both);
  assert.equal(m.consoleDisplay(), "glcd", "GLCD.SVC first: the GLCD");
  assert.doesNotMatch(m.text(0), /VDP\.SVC\?/);
  assert.match(m.command("SERVICES"), /GLCD +4\r\nSHELL/);
  m.command("CON VDP 40");
  assert.equal(m.consoleDisplay(), "vdp");
  assert.equal(m.read(m.sym("VWID")), 40);
});

test("CON GLCD with no GLCD is refused and the LCD keeps the console; GLCD.SVC and VDP.SVC lines pass quietly on an LCD board", () => {
  const m = board(card(["VDP.SVC", "GLCD.SVC"]));
  assert.equal(m.consoleDisplay(), "lcd");
  assert.doesNotMatch(m.text(0), /\.SVC\?/);
  assert.match(m.command("CON GLCD"), /\r\nGLCD\?\r\n/);
  assert.equal(m.consoleDisplay(), "lcd");
  assert.match(m.command("CON VDP"), /\r\nVDP\?\r\n/);
  assert.equal(m.consoleDisplay(), "lcd");
  assert.equal(m.read(m.sym("CONMOD")), 3);
});

/** tools/capture.mjs on an LCD board with the starter card, its LCD after LINES. */
const capture = (...lines) => execFileSync(process.execPath, [resolve(ROOT, "tools/capture.mjs"), "--board", "lcd", "--lcd", "--", ...lines], { encoding: "utf8", timeout: 600_000 });
const lcdOf = (out) => out.split("--- LCD\n")[1];

test("TBUG on the LCD console: its entry stop and a step, a program printing while it is resident, and its quit give the console back", () => {
  const start = ["TAS SAMPLE", "@start TBUG.SVC SAMPLE", "@run 20"];
  const stop = capture(...start, "@fn 8");
  assert.match(lcdOf(stop), /\n\x040103[ >]/, "F8 stepped SAMPLE's first instruction: PC on 0103");
  const ran = capture(...start, "@fn 8", "@fn 5", "@run 40");
  assert.match(ran, /A:SYSTEM>SAMPLE\nHello from Tecos\.\nScreen: 20 by 4\nBack to the prompt\.\n/, "SAMPLE printed on the console, which it sizes at 20 x 4");
  assert.match(lcdOf(ran), /^Program ended\nFn\+0 restarts\nQ quit\n/, "TBUG's exit page holds the panel");
  const quit = capture(...start, "@fn 8", "@fn 5", "@run 40", "@press q", "@press y", "@run 30", "ECHO DONE");
  assert.match(lcdOf(quit), /\nA:SYSTEM>ECHO DONE\nDONE\nA:SYSTEM>\n$/, "after the quit the LCD is the console's again");
  assert.doesNotMatch(lcdOf(quit), /Program ended|Q quit/);
});
