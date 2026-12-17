// KG45, KS39's gate, after the swap (KD-485) and the LCD's console (KD-488):
// the VDP's console is VDP.SVC, the GLCD's GLCD.SVC and the LCD's the ROM's.
// The ROM's LCD console starts with no file on a board with the matrix
// keyboard; VDP.SVC's record is the registry's only record while it is in and
// goes with it; TN_DRVR takes CRT: and UC1: alone, a slot at a time; an old
// card's PICO.SVC is refused; CON VDP switches width and keeps it over warm
// boot; and a debugger reads VDP.SVC's state where abi.inc says.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { Machine } from "./lib/machine.mjs";
import { RESIDENT_LINES, displayFiles, startupBytes } from "../tools/lib/starter.mjs";
import { makeSvc } from "../tools/lib/svc.mjs";
import { ABI, GLCD_SVC, SHELL_SVC, VDP_SVC, ROOT, TEST_CLOCK, boot, romFor, standardCard, startupFile, volume } from "./lib/fixtures.mjs";

const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const CRT = 1;
const UC1 = 3;

/** VDP.SVC's symbols, as offsets from its first page. */
const SVC = (await makeSvc(resolve(ROOT, "services/vdp.asm"), { work: resolve(ROOT, "build/svc") })).symbols;
/** Where VDP.SVC's symbol NAME is, with VDP.SVC the lowest resident. */
const at = (m, name) => (m.read(m.sym("SVCHEAD")) << 8) + SVC[name];

/** A VDP and matrix board on IMAGE, at its usable prompt; OPTS may add the GLCD. */
function start(image, opts = {}) {
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, tms: true, matrix: true, ...opts });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "a usable prompt");
  return m;
}

/** A standard card with VDP.SVC and GLCD.SVC on A:, and these STARTUP.CMD lines if any. */
function card(...lines) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("VDP.SVC", VDP_SVC);
  a.write("GLCD.SVC", GLCD_SVC);
  if (lines.length) a.write("STARTUP.CMD", startupFile(...lines));
  return image;
}

/** A line typed on the console's own keyboard, to the next prompt. */
function say(m, line) {
  m.mark = m.output.length;
  if (m.read(3) & 1) m.typeMatrix(`${line}\r`);
  else m.type(`${line}\r`);
  m.runUntil(() => m.waitingForInput() && /\d*[A-P](:\S*)?>$/.test(m.text(m.mark)), 400_000_000, line);
  return m.text(m.mark);
}

/** TEC_SVC with C = the service, B and DE as given, from a stub at 0060h: carry, A, HL. */
function abi(m, c, { b = 0, de = 0, hl = 0 } = {}) {
  const cpu = m.cpu.cpu;
  const saved = Object.fromEntries(["a", "b", "c", "d", "e", "h", "l", "sp", "pc"].map((r) => [r, cpu[r]]));
  const flags = { ...cpu.flags };
  [0xcd, ...[m.sym("TEC_SVC") & 0xff, m.sym("TEC_SVC") >> 8], 0x18, 0xfe].forEach((v, i) => m.write(0x60 + i, v));
  Object.assign(cpu, { b, c, d: de >> 8, e: de & 0xff, h: hl >> 8, l: hl & 0xff, sp: 0x100, pc: 0x60 });
  m.runUntil(() => m.pc === 0x63, 80_000_000, `service ${c}`);
  const out = { carry: cpu.flags.C, a: cpu.a, hl: (cpu.h << 8) | cpu.l };
  Object.assign(cpu, saved, { flags });
  return out;
}

/** TN_FIND NAME (eight bytes) at version LEAST: carry and HL. */
function find(m, least, name = "VDP     ") {
  [...name].forEach((ch, i) => m.write(0x2000 + i, ch.charCodeAt(0)));
  return abi(m, ABI.TN_FIND, { b: least, de: 0x2000 });
}

/** The registry's records, newest first, through TN_LIST. */
function records(m) {
  const out = [];
  for (let b = 0; b < 16; b += 1) {
    const r = abi(m, ABI.TN_LIST, { b });
    if (r.carry) break;
    out.push(r.hl);
  }
  return out;
}

test("on a board with both displays and no file the banner, volumes and prompt are on the ROM's LCD console; with no matrix keyboard the console is serial", () => {
  const m = start(standardCard(), { glcd: true });
  assert.deepEqual(m.lcdScreen(), ["Tecos 0.1 for TEC-1G", "A: SYSTEM", "B: WORK", "A:SYSTEM>"]);
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD")), m.serialText()], [UC1, UC1, ""]);
  const shows = ABI.HWBLCD | ABI.HWBGLCD | ABI.HWBVDC;
  assert.deepEqual([word(m, m.sym("GLVEC")), m.read(m.sym("CONDEV")) & shows, word(m, m.sym("VDVEC")), word(m, m.sym("REGHEAD"))], [0, ABI.HWBLCD, 0, 0], "no table, the LCD the console, and no record");
  const serial = start(standardCard(), { matrix: false, glcd: true });
  assert.deepEqual([serial.read(3) & 3, serial.read(m.sym("CONMOD")), word(serial, m.sym("VDVEC")), serial.read(m.sym("CONDEV")) & shows], [0, 0, 0, 0], "serial, no VDP table and no display the console");
  assert.match(serial.serialText(), /Tecos 0\.1 for TEC-1G\r\nA: SYSTEM/);
});

test("TN_FIND finds VDP.SVC's record VDP at version 4, its table VDBLK, and TN_LIST returns its record, the only one", () => {
  const m = start(card());
  assert.equal(find(m, ABI.VDPWVER).carry, 1, "no record before VDP.SVC loads");
  assert.deepEqual(records(m), [], "and none listed");
  say(m, "VDP.SVC");
  assert.notEqual(m.read(m.sym("SVCHEAD")), 0, "loaded");
  const found = find(m, ABI.VDPVER);
  assert.deepEqual([found.carry, found.hl], [0, at(m, "VDBLK")]);
  assert.equal(find(m, ABI.VDPVER + 1).carry, 1, "and no higher");
  assert.equal(find(m, ABI.VDPWVER, "PICO    ").carry, 1, "no PICO record");
  assert.deepEqual(records(m), [at(m, "VDREC")], "VDP.SVC's record, the only one");
});

test("VDP.SVC loaded and unloaded leaves REGHEAD at 0: the ROM has no record", () => {
  const m = start(card());
  assert.equal(word(m, m.sym("REGHEAD")), 0);
  say(m, "CON TTY");
  say(m, "VDP.SVC");
  assert.notEqual(m.read(m.sym("SVCHEAD")), 0, "loaded");
  assert.deepEqual([word(m, m.sym("REGHEAD")), m.read(m.sym("CONMOD"))], [at(m, "VDREC"), CRT], "its record, and it took the console from serial");
  say(m, "CON TTY");
  assert.doesNotMatch(say(m, "UNLOAD"), /UNLOAD\?/);
  assert.deepEqual([m.read(m.sym("SVCHEAD")), word(m, m.sym("REGHEAD")), word(m, m.sym("VDVEC"))], [0, 0, 0]);
});

test("UNLOAD of a VDP.SVC that gave way to GLCD.SVC's console leaves the GLCD's screen as it was (KE-190)", () => {
  const m = start(card(), { glcd: true });
  say(m, "GLCD.SVC");
  assert.equal(m.consoleDisplay(), "glcd", "typed at the LCD's prompt, GLCD.SVC took the console");
  say(m, "VDP.SVC");
  assert.equal(m.read(m.sym("SVCHEAD")), m.read(m.sym("VDVEC") + 1), "loaded, the lowest resident");
  assert.deepEqual([m.read(m.sym("CONMOD")), m.read(3) & 3, m.consoleDisplay()], [UC1, UC1, "glcd"], "it gave way");
  assert.doesNotMatch(say(m, "UNLOAD"), /UNLOAD\?/);
  assert.equal(m.read(m.sym("SVCHEAD")), m.read(m.sym("GLVEC") + 1), "unloaded, GLCD.SVC the lowest again");
  const screen = m.glcdScreen();
  assert.ok(screen.some((row) => /^A:\S*>VDP\.SVC/.test(row)), "the line that loaded it still there: no clear");
  assert.ok(screen.some((row) => /^A:\S*>UNLOAD/.test(row)), "and the UNLOAD");
  assert.deepEqual([m.read(m.sym("CONMOD")), m.read(3) & 3, word(m, m.sym("VDVEC")), m.consoleDisplay()], [UC1, UC1, 0, "glcd"]);
});

test("TN_DRVR takes B = 1 or 3 alone, needs the matrix keyboard and an empty slot, and a refusal leaves the console unchanged", () => {
  const state = (m) => [m.read(m.sym("CONMOD")), m.read(m.sym("VWID")), word(m, m.sym("GLVEC")), word(m, m.sym("VDVEC"))];
  const m = start(card(), { glcd: true });
  const before = state(m);
  assert.deepEqual(before, [UC1, 20, 0, 0], "the ROM's LCD console, no table");
  for (const b of [0, 2, 4]) {
    const r = abi(m, ABI.TN_DRVR, { b, hl: 0x3000 });
    assert.deepEqual([r.carry, r.a], [1, ABI.TN_EBAD], `B = ${b}`);
  }
  assert.deepEqual(state(m), before);
  assert.match(say(m, "DIR KEEP.*"), /^DIR KEEP\.\*\r\r\nNO FILE\r\nA(:\S*)?>$/, "the console works");
  say(m, "GLCD.SVC");
  const glcd = state(m);
  assert.notEqual(glcd[2], 0, "GLCD.SVC's table");
  const r = abi(m, ABI.TN_DRVR, { b: UC1, hl: 0x3000 });
  assert.deepEqual([r.carry, r.a], [1, ABI.TN_EBAD], "UC1's slot in use");
  assert.deepEqual(state(m), glcd);
  const serial = start(standardCard(), { matrix: false });
  const s = abi(serial, ABI.TN_DRVR, { b: UC1, hl: 0x3000 });
  assert.deepEqual([s.carry, s.a, word(serial, serial.sym("GLVEC"))], [1, ABI.TN_EBAD, 0], "no matrix keyboard");
});

const OLD_VDP = "ff5b2c35ec7d648c81ca129532e133103cbc095fa1ce0756c3c6b1b39b1bf287";

test("an old card's PICO.SVC line, KS36c's driver, is refused, saying so, with nothing left", () => {
  const bytes = readFileSync(resolve(ROOT, "test/fixtures/e5154ad/PICO.SVC"));
  assert.equal(createHash("sha256").update(bytes).digest("hex"), OLD_VDP, "the pinned binary");
  for (const glcd of [true, false]) {
    const image = standardCard();
    const a = volume(image, "A");
    a.write("PICO.SVC", bytes);
    a.write("STARTUP.CMD", startupFile("PICO.SVC"));
    const m = start(image, { glcd });
    const mode = UC1; // the ROM's LCD console, with or without the GLCD
    assert.match(m.text(0), /PICO\.SVC\?/, `glcd ${glcd}: said so`);
    assert.deepEqual([m.read(m.sym("SVCRC")), m.read(m.sym("SVCRA")), m.read(m.sym("SVCHEAD"))], [1, ABI.TN_EBAD, 0], `glcd ${glcd}: its INIT refused`);
    assert.deepEqual([word(m, m.sym("VDVEC")), word(m, m.sym("REGHEAD")), m.read(m.sym("CONMOD")), m.read(3) & 3], [0, 0, mode, mode], `glcd ${glcd}: the console as it was`);
  }
});

test("CON VDP 80 and CON CRT 32 switch the width, kept over warm boot, and VDP.SVC's 40 after reset", () => {
  const m = start(card("CON VDP"));
  assert.notEqual(m.read(m.sym("SVCHEAD")), 0, "the startup line loaded VDP.SVC");
  const width = at(m, "VDWID");
  assert.deepEqual([m.read(m.sym("CONMOD")), m.read(width), m.read(m.sym("VWID"))], [CRT, 40, 40], "INIT's width");
  for (const [line, cols] of [["CON VDP 80", 80], ["CON CRT 32", 32]]) {
    assert.doesNotMatch(say(m, line), /\?\r\n/);
    assert.deepEqual([m.read(width), m.read(m.sym("VWID"))], [cols, cols], line);
  }
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.waitingForInput() && /A(:\S*)?>$/.test(m.text(m.mark)), 400_000_000, "warm boot");
  assert.deepEqual([m.read(width), m.read(m.sym("VWID"))], [32, 32], "kept over warm boot");
  m.reset();
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after reset");
  assert.deepEqual([m.read(at(m, "VDWID")), m.read(m.sym("VWID"))], [40, 40], "the startup line's load: INIT's width");
});

test("a debugger reads TPSHOW, TPDRAW and the version through abi.inc's offsets from the table TN_FIND gives", () => {
  const m = start(card("CON VDP"));
  const table = find(m, ABI.VDPVER).hl;
  assert.equal(table, at(m, "VDBLK"));
  assert.deepEqual([table + ABI.VDPTPS, table + ABI.VDPTPD], [at(m, "VDTPS"), at(m, "VDTPD")]);
  assert.equal(m.read(table + ABI.VDPVRB), ABI.VDPVER);
  for (let i = 0; i < 30; i += 1) say(m, "DIR");
  assert.equal(m.read(table + ABI.VDPTPS), m.read(at(m, "VDTPS")), "the page shown, as the console flips");
  assert.ok([0, m.read(at(m, "VDTPG"))].includes(m.read(table + ABI.VDPTPS)));
});

test("the starter's display files: SHELL.COM resident in no page, VDP.SVC's three pages where a VDP answers, GLCD.SVC giving way to it, GLCD.SVC's four on a GLCD board, nothing on an LCD board", async () => {
  const files = await displayFiles(ROOT);
  const image = () => {
    const i = standardCard();
    for (const f of files) volume(i, "A").write(f.name, f.bytes);
    return i;
  };
  const name = (m, page) => String.fromCharCode(...Array.from({ length: 5 }, (_, i) => m.read((page << 8) + 17 + i)));
  const serial = boot(standardCard());
  assert.equal(word(serial, 6), word(serial, serial.sym("STUBAD")), "nothing loaded on the serial board");
  const stub = word(serial, 6) & 0xff00;
  const lcd = start(image(), { tms: false });
  assert.equal(lcd.read(lcd.sym("SVCHEAD")), 0, "nothing resident");
  assert.equal(lcd.consoleDisplay(), "lcd", "the ROM's LCD console: both display lines passed quietly");
  assert.equal(word(lcd, 6), word(serial, 6), "the whole TPA");
  for (const glcd of [false, true]) {
    const vdp = start(image(), { glcd });
    assert.equal(name(vdp, vdp.read(vdp.sym("SVCHEAD"))), "VDP  ", `glcd ${glcd}: VDP.SVC the lowest resident`);
    assert.deepEqual([vdp.consoleDisplay(), vdp.read(vdp.sym("VWID"))], ["vdp", 40], `glcd ${glcd}: and the console, at 40 columns`);
    assert.equal(word(vdp, 6), stub - 0x0300, `glcd ${glcd}: VDP.SVC's 3 pages, GLCD.SVC's line passing quietly`);
  }
  const g = start(image(), { tms: false, glcd: true });
  assert.equal(name(g, g.read(g.sym("SVCHEAD"))), "GLCD ", "GLCD.SVC the lowest resident");
  assert.equal(word(g, 6), stub - 0x0400, "GLCD.SVC's 4 pages");
});

test("the resident shell's startup lines: VDP.SVC's three pages below the shell where a VDP answers, GLCD.SVC giving way to it; GLCD.SVC's four on a GLCD board; the shell alone on an LCD board", async () => {
  const files = await displayFiles(ROOT);
  const image = () => {
    const i = standardCard();
    for (const f of files) volume(i, "A").write(f.name, f.bytes);
    volume(i, "A").write("SHELL.SVC", SHELL_SVC); // the test's: no new starter card holds it
    volume(i, "A").write("STARTUP.CMD", startupBytes(RESIDENT_LINES));
    return i;
  };
  const name = (m, page) => String.fromCharCode(...Array.from({ length: 5 }, (_, i) => m.read((page << 8) + 17 + i)));
  const serial = boot(standardCard());
  const stub = word(serial, 6) & 0xff00;
  const lcd = start(image(), { tms: false });
  const head = lcd.read(lcd.sym("SVCHEAD"));
  assert.equal(name(lcd, head), "SHELL", "the shell loaded");
  assert.equal(lcd.consoleDisplay(), "lcd", "the ROM's LCD console: both display lines passed quietly");
  assert.equal(word(lcd, 6), stub - 0x0500, "the shell's 5 pages below the stub's page (8 at ABI 6.2, 9 at 5.6, 11 before)");
  for (const glcd of [false, true]) {
    const vdp = start(image(), { glcd });
    const low = vdp.read(vdp.sym("SVCHEAD"));
    assert.equal(name(vdp, low), "VDP  ", `glcd ${glcd}: VDP.SVC the lowest resident`);
    assert.deepEqual([vdp.consoleDisplay(), vdp.read(vdp.sym("VWID"))], ["vdp", 40], `glcd ${glcd}: and the console, at 40 columns`);
    assert.equal(word(vdp, 6), stub - 0x0500 - 0x0300, `glcd ${glcd}: VDP.SVC's 3 pages below the shell's 5, GLCD.SVC's line passing quietly`);
  }
  const glcd = start(image(), { tms: false, glcd: true });
  assert.equal(name(glcd, glcd.read(glcd.sym("SVCHEAD"))), "GLCD ", "GLCD.SVC the lowest resident");
  assert.deepEqual([glcd.consoleDisplay(), glcd.read(glcd.sym("VWID"))], ["glcd", 21]);
  assert.equal(word(glcd, 6), stub - 0x0500 - 0x0400, "GLCD.SVC's 4 pages below the shell's 5");
});
