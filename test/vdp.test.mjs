// The VDP's console, VDP.SVC since the swap (KD-485; in the ROM before): its
// widths, a board with both displays beside the ROM's LCD console (KD-488;
// the GLCD's, now GLCD.SVC, before), a claim in each state, the LCD's word
// while the LCD is not the console, the web host's card, and nothing calling a
// vector while no table is in. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { cardProblem } from "../host/card.mjs";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { prepareCard } from "../host/card.mjs";
import { displayFiles } from "../tools/lib/starter.mjs";
import { makeSvc } from "../tools/lib/svc.mjs";
import { Machine } from "./lib/machine.mjs";
import { screens } from "./lib/vdp-workload.mjs";
import { ABI, GLCD_SVC, VDP_SVC, ROOT, TEST_CLOCK, boot, fcbType, service, romFor, standardCard, startupFile, volume } from "./lib/fixtures.mjs";
import { createContainer } from "../tools/lib/container.mjs";
import { callTimes, runLine } from "./lib/call-time.mjs";
import { SHELL_COM } from "./lib/transient.mjs";

const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const m0 = (m) => m.sym("CONMOD");
const lcdRow = (m, row) => String.fromCharCode(...m.tec1g.state.lcdCtrl.lcd.slice(row * 20, row * 20 + 20)).trimEnd();
const CRT = 1;
const UC1 = 3;

/** VDP.SVC's symbols, as offsets from its first page. */
const SVC = (await makeSvc(resolve(ROOT, "services/vdp.asm"), { work: resolve(ROOT, "build/svc") })).symbols;
/** Where VDP.SVC's symbol NAME is, with VDP.SVC the lowest resident. */
const svcAt = (m, name) => (m.read(m.sym("SVCHEAD")) << 8) + SVC[name];

/** A GLCD.SVC as the web host knows it: the last one built, for ABI 5.1, a format 4 file. */
const OLD_GLCD = readFileSync(resolve(ROOT, "test/fixtures/glcd-abi51/GLCD.SVC"));

/** A listing of one name from the bare prompt: DIR is SHELL.COM's, run by name. */
const LIST = "A:SHELL.COM DIR /W HELLO.TXT";
const LISTED = /\r\n\r\nHELLO\.TXT\r\n/; // its row, which the echoed command cannot give

/**
 * A machine at its usable prompt, with zero trapped: pc at 0 from reset on is a
 * vector call. The board has the VDP, the GLCD and the matrix keyboard unless
 * OPTS says otherwise, and the ROM's LCD console until a line takes it.
 */
function start(files, { key = false, ...opts } = {}) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("HELLO.TXT", Buffer.from("hello\r\n\x1a", "latin1"));
  a.write("SHELL.COM", SHELL_COM);
  for (const [name, bytes] of Object.entries(files)) a.write(name, bytes);
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, tms: true, matrix: true, glcd: true, ...opts });
  if (key) m.tec1g.applyKeySilent(0x01, true); // held through reset: the skip
  m.traps = 0;
  let booting = true;
  const step = m.step.bind(m);
  m.step = () => {
    // A null word lands at 0: only reset may be there, before the first cycle.
    if (m.pc === 0 && booting && m.cycles > 0) m.traps += 1;
    if (m.pc < 8 && m.pc !== 0 && m.pc !== 5 && m.pc !== 6 && m.pc !== 3) m.traps += 1;
    return step();
  };
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "a usable prompt");
  booting = false;
  return m;
}
/** A:'s files for a board with both displays: VDP.SVC, and a STARTUP.CMD of LINES unless none. */
const both = (lines = ["VDP.SVC"], more = {}) => ({ "VDP.SVC": VDP_SVC, ...(lines.length ? { "STARTUP.CMD": startupFile(...lines) } : {}), ...more });
/** A:'s files with the VDP the console at COLS columns: VDP.SVC and a CON VDP COLS line in STARTUP.CMD. */
const at = (cols, files = {}) => ({ "VDP.SVC": VDP_SVC, "STARTUP.CMD": startupFile(`CON VDP ${cols}`), ...files });
const say = (m, line) => {
  m.mark = m.output.length;
  if (m.videoConsole()) m.typeMatrix(`${line.toLowerCase()}\r`);
  else m.type(`${line}\r`);
  m.runUntil(() => m.waitingForInput() && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 400_000_000, line);
  return m.text(m.mark);
};
/** Call ADDR from a stub, with these registers. */
const callAt = (m, addr, regs) => {
  const STUB = 0x0060;
  [0xcd, addr & 0xff, addr >> 8, 0x18, 0xfe].forEach((v, i) => m.write(STUB + i, v));
  const cpu = m.cpu.cpu;
  const saved = Object.fromEntries(["a", "b", "c", "d", "e", "h", "l", "sp", "pc"].map((r) => [r, cpu[r]]));
  const flags = { ...cpu.flags };
  Object.assign(cpu, regs, { sp: 0x0100, pc: STUB });
  m.runUntil(() => m.pc === STUB + 3, 80_000_000, "the call");
  const after = { a: cpu.a, b: cpu.b, h: cpu.h, l: cpu.l, flags: { ...cpu.flags } };
  Object.assign(cpu, saved, { flags }); // back in the input loop, which the stub interrupted
  return after;
};
const VIDEO = ABI.TN_VIDEO;
const { VDPREG, VDPFIL, VDPWR, VDPRD, HWBWRD, TN_INFO: HWINFO } = ABI;
const hw = (m, c, b, a = 0) => callAt(m, m.sym("TEC_SVC"), { a, b, c }).a;

/** The "VDP" record's table at the least version, or null. */
const vdpTable = (m, least = 2) => {
  [..."VDP     "].forEach((ch, i) => m.write(0x2000 + i, ch.charCodeAt(0)));
  const c = callAt(m, m.sym("TEC_SVC"), { b: least, c: ABI.TN_FIND, d: 0x20, e: 0 });
  return c.flags.C ? null : (c.h << 8) | c.l;
};
/** A graphics entry, by its offset in the table. */
const gfx = (m, off, regs) => callAt(m, word(m, vdpTable(m) + off), regs);

for (const cols of [80, 40, 32]) {
  test(`VDP.SVC's console at ${cols} columns, from CON VDP ${cols}, and it scrolls`, () => {
    const m = start(at(cols));
    assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD")), m.read(m.sym("VWID")), m.read(m.sym("VHGT"))], [CRT, CRT, cols, 24]);
    for (let i = 0; i < 26; i += 1) say(m, LIST);
    assert.ok(m.screen(cols).some((l) => l.startsWith("HELLO.TXT")));
    assert.deepEqual(m.violations, []);
  });
}

test("a board with both displays: VDP.SVC's line takes the console from the ROM's LCD console, GLCD.SVC's after it stays out quietly (KD-488), UNLOAD gives the LCD back and CON VDP loads it again", () => {
  // The shell runs the lines after its own, as on the starter card.
  const m = start(both(["SHELL.COM", "VDP.SVC", "GLCD.SVC"], { "GLCD.SVC": GLCD_SVC, "SHELL.COM": SHELL_COM }));
  assert.doesNotMatch(m.text(0), /SVC\?/, "no refusal");
  const SH = 0; // SHELL.COM takes no page
  const none = word(m, m.sym("STUBAD")); // the ceiling with nothing resident: the stub
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD")), word(m, 6), m.consoleDisplay()], [CRT, CRT, TPA_VDP + 0x100 - SH, "vdp"], "the first display line's VDP.SVC in, and the console");
  const listed = say(m, "SERVICES");
  assert.match(listed, /VDP/, "VDP.SVC in");
  assert.doesNotMatch(listed, /GLCD/, "GLCD.SVC gave way and left nothing");
  assert.equal(word(m, m.sym("GLVEC")), 0, "and no table");
  say(m, "UNLOAD");
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD")), word(m, 6), m.consoleDisplay()], [UC1, UC1, none, "lcd"], "VDP.SVC's UNLOAD gives the console back to the LCD");
  say(m, "CON VDP");
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD")), word(m, 6)], [CRT, CRT, TPA_VDP + 0x100 - SH], "CON VDP loads it and takes it");
  say(m, "CON UC1");
  assert.deepEqual([m.read(m.sym("CONMOD")), m.consoleDisplay()], [UC1, "lcd"], "CON UC1 the LCD again, VDP.SVC resident");
});

test("on a board with both displays the starter's startup leaves the CCP stack's room, so a service using it loads after (KE-200)", async () => {
  const defs = { VECAT: 8, FLAGS: 1, XTRA: 0, STKB: 0, STKI: 0, STKC: 2, DEPTH: 0, HOOKAT: 10, CHAINB: 1, HDRNAME: '"CCPUSE  "', RECNAME: '"CCPUSE  "', RECVER: 1 };
  for (const v of ["V_FAIL", "V_PROBE", "V_LOAD", "V_UNL", "V_GLVEC", "V_HOOK", "V_HOOKFL", "V_VEC", "V_VECX", "V_VECFL", "V_CHI", "V_CHR", "V_CHN", "V_WB", "V_REMWB", "V_STK", "V_DEP", "V_WILD", "V_LINK", "V_CYCLE", "V_TABLE", "V_NONE", "V_REFUSE", "V_LATE", "V_END", "V_CHAIN", "V_REMWIN", "V_LONG", "V_TWO", "V_HANG"]) defs[v] = 0;
  const { file } = await makeSvc(resolve(ROOT, "test/programs/svcdemo.asm"), { defs, work: resolve(ROOT, "build/svc") });
  const set = Object.fromEntries((await displayFiles(ROOT)).map((f) => [f.name, f.bytes]));
  const m = start({ ...set, "CCPUSE.SVC": file });
  assert.doesNotMatch(m.text(0), /SVC\?/, "the startup lines quiet");
  assert.deepEqual([m.read(3) & 3, m.consoleDisplay()], [CRT, "vdp"], "VDP.SVC, the first display's line, the console; GLCD.SVC's gave way");
  assert.doesNotMatch(say(m, "CCPUSE.SVC"), /CCPUSE\.SVC\?/, "loaded");
  assert.notEqual(m.read(m.sym("SVCHEAD")), 0);
});

test("a VDP-only board whose STARTUP.CMD sets CON UC1, or a program sets the field to UC1:, and then names VDP.SVC takes the VDP: the fallback puts the field back to TTY: before the line runs (KE-200)", () => {
  const SETUC1 = Uint8Array.from([0x3a, 0x03, 0x00, 0xe6, 0xfc, 0xf6, 0x03, 0x32, 0x03, 0x00, 0xc9]); // the IOBYTE's CON: field to UC1:
  // The shell runs the lines after its own.
  const m = start({ "VDP.SVC": VDP_SVC, "SHELL.COM": SHELL_COM, "SETUC1.COM": SETUC1, "STARTUP.CMD": startupFile("SHELL.COM", "CON UC1", "SETUC1", "VDP.SVC") }, { glcd: false });
  assert.doesNotMatch(m.text(0), /VDP\.SVC\?/);
  assert.deepEqual([m.read(m0(m)), m.read(3) & 3, word(m, 6) - 0x100], [CRT, CRT, TPA_VDP], "VDP.SVC in, and the console, SHELL.COM in no page");
});

test("a both-displays board whose STARTUP.CMD says CON VDP loads VDP.SVC and takes it, though CONMOD is still UC1:, the LCD's, when TN_DRVR runs (KE-200)", () => {
  const m = start(both(["CON VDP"]));
  assert.deepEqual([m.read(m0(m)), m.read(3) & 3, word(m, 6) - 0x100], [CRT, CRT, TPA_VDP], "VDP.SVC in, and the console");
});

test("VDP.SVC's UNLOAD leaves INFO's cold probe bit and gives the console's back to the LCD", () => {
  const m = start(both([]));
  const bits = () => m.read(m.sym("CONDEV")) & (ABI.HWBVDP | ABI.HWBLCD | ABI.HWBVDC | ABI.HWBGLCD);
  assert.equal(bits(), ABI.HWBVDP | ABI.HWBLCD, "the probe's and the ROM's LCD console's");
  say(m, "CON VDP");
  assert.equal(bits(), ABI.HWBVDP | ABI.HWBVDC, "the VDP the console");
  say(m, "UNLOAD");
  assert.equal(m.read(m.sym("SVCHEAD")), 0, "unloaded");
  assert.equal(bits(), ABI.HWBVDP | ABI.HWBLCD, "the LCD the console again");
});

test("CON VDP, CON TTY, UNLOAD stays on serial: only CRT: moves to UC1:", () => {
  const m = start(both([]));
  say(m, "CON VDP");
  say(m, "CON TTY");
  say(m, "UNLOAD");
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD"))], [0, 0]);
});

test("a service loading with VDP.SVC in installs, and says nothing", async () => {
  const m = start({ "VDP.SVC": VDP_SVC, "RES.SVC": await service("res"), "STARTUP.CMD": startupFile("VDP.SVC") }, { glcd: false });
  assert.equal(m.read(m0(m)), CRT, "VDP.SVC in");
  assert.doesNotMatch(say(m, "RES.SVC"), /RES\.SVC\?/);
});

test("VDP.SVC at every width: CON VDP 40, CON CRT 32 and CON VDP: 80 switch it, each screen cleared and working at its width (KD-174)", () => {
  const m = start(both(["CON VDP"]));
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("VWID"))], [CRT, 40], "INIT's width");
  const top = word(m, 6);
  for (const [line, cols] of [["CON VDP 40", 40], ["CON CRT 32", 32], ["CON VDP: 80", 80], ["CON VDP 32", 32]]) {
    assert.doesNotMatch(say(m, line), /\?\r\n/, `${line} accepted`);
    assert.deepEqual([m.read(3) & 3, m.read(m.sym("VWID")), m.read(m.sym("VHGT"))], [CRT, cols, 24], line);
    assert.equal(m.tec1g.state.display.tms9918.stateSnapshot().registers[7], 0x31, line);
    for (let i = 0; i < 26; i += 1) say(m, LIST);
    const screen = m.screen(cols);
    assert.ok(screen.some((l) => l.startsWith("HELLO.TXT")), `${line}: the screen at ${cols} columns`);
    assert.equal(word(m, 6), top, "nothing more loaded");
  }
  const v = m.tec1g.state.display.tms9918.stateSnapshot().vram;
  assert.deepEqual([...new Set(v.slice(0x2000, 0x2000 + 32))], [0x31], "Graphics I's colours at 32");
  assert.deepEqual(m.violations, []);
});

test("a width is refused, nothing changed, while the VDP is claimed, and for a record at version 2", () => {
  const m = start(at(80));
  hw(m, VIDEO, 1);
  assert.match(say(m, "CON VDP 40"), /\?\r\n/, "claimed");
  hw(m, VIDEO, 0);
  assert.equal(m.read(m.sym("VWID")), 80);
  const table = vdpTable(m, ABI.VDPVER);
  m.write(table + ABI.VDPVRB, 2); // as a version 2 driver's record reads
  assert.match(say(m, "CON VDP 40"), /\?\r\n/, "version 2");
  assert.equal(m.read(m.sym("VWID")), 80);
  m.write(table + ABI.VDPVRB, ABI.VDPVER);
  assert.doesNotMatch(say(m, "CON VDP 40"), /\?\r\n/);
  assert.equal(m.read(m.sym("VWID")), 40);
});

test("the console at 32 columns writes the colours and an empty sprite table", () => {
  const m = start(at(32));
  const v = m.tec1g.state.display.tms9918.stateSnapshot().vram;
  assert.deepEqual([...new Set(v.slice(0x2000, 0x2000 + 32))], [0x31]);
  assert.equal(v[0x1b00], 0xd0);
});

/**
 * TPA on the starter card with nothing loaded, and with VDP.SVC in: its three
 * pages under the stub's page. Retaken at the swap (KD-485): the ROM's GLCD
 * console's 209 bytes of state took the place of the VDP's 96 in the BIOS's;
 * and again at KD-488, when the LCD's 82 took the GLCD's place and the CCP's
 * stack grew 8.
 */
const TPA_NONE = 47094; // 47,093 before LISTEN left the BDOS, 46,974 before KD-488, 47,088 before the swap, 47,091 before ABI 6.3, 47,238 before ABI 5.6
const TPA_VDP = 46080; // VDP.SVC's three pages under the stub's page, B500h; GLCD.SVC's four were 45,824

test("TPA after boot: the ROM's LCD console alone, VDP.SVC, and both displays", () => {
  const top = (m) => word(m, 6) - 0x100;
  const below = (m) => (((word(m, m.sym("STUBAD")) >> 8) - 3) << 8) - 0x100; // three pages under the stub's
  const g = start({}, { tms: false });
  assert.equal(top(g), TPA_NONE, "the ROM's LCD console loads nothing");
  const v = start({ "VDP.SVC": VDP_SVC, "STARTUP.CMD": startupFile("VDP.SVC") }, { glcd: false });
  assert.equal(v.read(m0(v)), CRT);
  assert.equal(top(v), below(v));
  assert.equal(top(v), TPA_VDP);
  const m = start(both());
  assert.equal(top(m), TPA_VDP, "a board with both, at boot: VDP.SVC's line takes the console from the LCD");
  say(m, "UNLOAD");
  assert.equal(top(m), TPA_NONE, "UNLOAD gives its pages back");
  say(m, "CON VDP");
  assert.equal(top(m), TPA_VDP, "and CON VDP loads VDP.SVC");
});

const REF = JSON.parse(readFileSync(resolve(ROOT, "test/vdp-screens.json"), "utf8"));
for (const cols of [80, 40, 32]) {
  test(`at ${cols} columns VDP.SVC's screens equal the ROM console's, step by step`, () => {
    const m = boot(standardCard(), { width: cols, tms: true, matrix: true });
    assert.deepEqual([m.read(m0(m)), m.read(m.sym("VWID"))], [CRT, cols], "withDisplay's CON VDP line");
    assert.deepEqual(screens(m, cols), REF[cols]);
  });
}

/** TN_ROW with COUNT bytes of TEXT at 2000h to ROW and COL. */
const row = (m, text, r, c, count = text.length) => {
  Buffer.from(text, "latin1").forEach((v, i) => m.write(0x2000 + i, v));
  const t0 = m.cycles;
  const out = callAt(m, m.sym("TEC_SVC"), { b: count, c: ABI.TN_ROW, d: r, e: c, h: 0x20, l: 0 });
  return { a: out.a, carry: out.flags.C ? 1 : 0, cycles: m.cycles - t0 };
};
const cursor = (m) => [m.read(m.sym("VROW")), m.read(m.sym("VCOL"))];

test("TN_ROW writes a run of cells at a row and column, cut at the edge, and leaves the cursor after it (ABI 6.11), and B=0 places the cursor (ABI 6.12)", () => {
  const m = start(at(80));
  assert.equal(m.read(m.sym("VWID")), 80);
  const before = m.screen(80);
  const first = row(m, "HELLO", 5, 10);
  assert.deepEqual([first.a, first.carry], [0, 0], "accepted");
  const screen = m.screen(80);
  assert.equal(screen[5].slice(10, 15), "HELLO", "the cells at row 5, column 10");
  assert.equal(screen[5].slice(0, 10).trim(), before[5].slice(0, 10).trim(), "the row's other cells kept");
  for (let r = 0; r < 24; r += 1) if (r !== 5) assert.equal(screen[r], before[r], `row ${r} untouched`);
  assert.deepEqual(cursor(m), [5, 15], "the cursor after the run");
  // A control byte is a cell, not an action.
  assert.equal(row(m, "A\rB", 6, 0).a, 0);
  assert.deepEqual(cursor(m), [6, 3]);
  // Cut at the right edge, the cursor at the edge waiting to wrap.
  assert.equal(row(m, "WXYZ", 7, 78).a, 0);
  assert.equal(m.screen(80)[7].slice(76), "  WX");
  assert.deepEqual(cursor(m), [7, 80]);
  // Nothing to write: accepted, nothing written, and the cursor at the row and column (ABI 6.12).
  const kept = m.screen(80);
  assert.deepEqual([row(m, "Q", 8, 4, 0).a, cursor(m)], [0, [8, 4]]);
  assert.deepEqual(m.screen(80), kept, "no cell changed");
  assert.equal(m.read(m.sym("VCURV")), 0, "the cursor hidden until the next key wait");
  for (const [r, c] of [[24, 0], [0, 80]]) {
    const out = row(m, "Q", r, c, 0);
    assert.deepEqual([out.a, out.carry, cursor(m)], [ABI.TN_EBAD, 1, [8, 4]], `B=0 at row ${r}, column ${c}: refused, cursor kept`);
  }
  // Off the screen: refused.
  for (const [r, c] of [[24, 0], [0, 80], [200, 3]]) {
    const out = row(m, "Q", r, c);
    assert.deepEqual([out.a, out.carry], [ABI.TN_EBAD, 1], `row ${r}, column ${c}`);
  }
  assert.deepEqual(m.violations, []);
});

test("TN_ROW writes on the ROM's LCD console, cut at its 20 columns", () => {
  const m = start({}, { tms: false, glcd: false });
  assert.equal(m.read(3) & 3, UC1);
  assert.equal(row(m, "HELLO", 1, 3).a, 0);
  assert.equal(lcdRow(m, 1).slice(3, 8), "HELLO");
  assert.equal(row(m, "ABCDEFG", 2, 16).a, 0);
  assert.equal(lcdRow(m, 2).slice(16), "ABCD");
  assert.deepEqual(cursor(m), [2, 20]);
  assert.equal(row(m, "Q", 4, 0).a, ABI.TN_EBAD, "a fifth row");
});

test("TN_ROW is refused with TN_ENODV on the serial terminal", () => {
  const m = start({}, { tms: false, glcd: false, matrix: false });
  const out = row(m, "HELLO", 0, 0);
  assert.deepEqual([out.a, out.carry], [ABI.TN_ENODV, 1]);
});

test("TN_ROW is refused with TN_ENODV while a program has claimed the VDP", () => {
  const m = start(at(80));
  const before = m.screen(80);
  hw(m, VIDEO, 1);
  const out = row(m, "HELLO", 5, 10);
  assert.deepEqual([out.a, out.carry], [ABI.TN_ENODV, 1]);
  hw(m, VIDEO, 0);
  assert.equal(m.screen(80)[5], before[5], "nothing written");
});

test("TN_ROW takes the drawn cursor off its row, under the run or beside it", () => {
  const cell = (m, r, c) => callAt(m, m.sym("VGET"), { b: r, c }).a;
  for (const [col, at0] of [[12, 10], [30, 10]]) {
    const m = start(at(80));
    callAt(m, m.sym("CURHIDE"), {});
    m.write(m.sym("VROW"), 5);
    m.write(m.sym("VCOL"), col);
    const under = cell(m, 5, col);
    callAt(m, m.sym("CURSHOW"), {});
    assert.equal(cell(m, 5, col), under ^ 0x80, "the cursor drawn");
    assert.equal(row(m, "HELLO", 5, at0).a, 0);
    assert.equal(m.read(m.sym("VCURV")), 0, "the cursor hidden");
    for (let c = 0; c < 80; c += 1) assert.equal(cell(m, 5, c) & 0x80, 0, `column ${c} of a cursor at ${col}`);
    assert.equal(cell(m, 5, 30), col === 30 ? under : 0x20);
    assert.equal(m.screen(80)[5].slice(at0, at0 + 5), "HELLO");
  }
});

test("TN_ROW writes a 79-cell row on the VDP many times faster than function 6 a byte at a time", (t) => {
  const m = start(at(80));
  const text = "R".repeat(79);
  const fast = row(m, text, 3, 0).cycles;
  // ESC [ 5 ; 1 H, then 79 bytes, each through function 6.
  const bytes = Buffer.from(`\x1b[5;1H${text}`, "latin1");
  bytes.forEach((v, i) => m.write(0x2000 + i, v));
  const loop = [0x21, 0x00, 0x20, 0x06, bytes.length, 0xc5, 0xe5, 0x5e, 0x0e, 6, 0xcd, 5, 0, 0xe1, 0xc1, 0x23, 0x10, 0xf3, 0xc9];
  loop.forEach((v, i) => m.write(0x2100 + i, v));
  const t0 = m.cycles;
  callAt(m, 0x2100, {});
  const slow = m.cycles - t0;
  assert.equal(m.screen(80)[4].slice(0, 79), text, "function 6's row");
  assert.equal(m.screen(80)[3].slice(0, 79), text, "TN_ROW's row");
  t.diagnostic(`TN_ROW ${fast} T, function 6 ${slow} T, ${(slow / fast).toFixed(1)} times`);
  assert.ok(slow > 10 * fast, `TN_ROW ${fast} T against ${slow} T`);
});

test("a scroll, then ESC[2@ keeps the row it opens", () => {
  const m = boot(standardCard(), { tms: true, matrix: true });
  const shots = screens(m, 80);
  assert.equal(shots.find((s) => s.name === "insert characters").screen.some((l) => l === "  abcdef"), true);
});

test("the starter card boots SHELL.COM and VDP.SVC on a board with the VDP, both displays or not, SHELL.COM and GLCD.SVC on a board with the GLCD alone, and nothing resident on the ROM's LCD console with neither", async () => {
  const files = await displayFiles(ROOT);
  assert.deepEqual(files.map((f) => f.name), ["SHELL.COM", "VDP.SVC", "GLCD.SVC", "STARTUP.CMD", "HELP.COM"]);
  const set = Object.fromEntries(files.map((f) => [f.name, f.bytes]));
  for (const [opts, kind, mode, tpa, why] of [
    [{}, "vdp", CRT, TPA_VDP, "both: VDP.SVC's line first, its three pages under the stub's; GLCD.SVC's gives way"],
    [{ glcd: false }, "vdp", CRT, TPA_VDP, "the VDP alone"],
    [{ tms: false }, "glcd", UC1, TPA_VDP - 0x100, "the GLCD alone: GLCD.SVC's four pages; VDP.SVC's line refused quietly"],
    [{ tms: false, glcd: false }, "lcd", UC1, TPA_NONE, "neither: the ROM's LCD console, nothing resident"],
  ]) {
    const m = start(set, opts);
    assert.doesNotMatch(m.text(0), /SVC\?/, why);
    assert.deepEqual([m.consoleDisplay(), m.read(m0(m)), m.read(3) & 3, word(m, 6) - 0x100], [kind, mode, mode, tpa], why);
  }
});

test("a dead card writes nothing on the LCD with the serial terminal the console, and shows its prompt on the LCD when the LCD is the console", () => {
  const m = new Machine({ ...romFor(), clock: TEST_CLOCK, tms: true });
  m.expect(/R retry> $/, { from: 0, maxCycles: 200_000_000 });
  assert.deepEqual([0, 1, 2, 3].map((r) => lcdRow(m, r)), ["", "", "", ""], "no word (ABI 6.7)");
  const lcd = new Machine({ ...romFor(), clock: TEST_CLOCK, tms: true, matrix: true });
  lcd.expect(/R retry> $/, { from: 0, maxCycles: 200_000_000 });
  assert.deepEqual([lcd.consoleDisplay(), lcd.lcdScreen()[3]], ["lcd", "R retry>"], "the console's own rows");
});

test("a failed retry asks again, and a good one reaches the prompt, the LCD blank throughout", () => {
  const image = standardCard();
  image[0] ^= 0xff; // a card that starts, with no container to mount
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK });
  m.expect(/R retry> $/, { from: 0, maxCycles: 200_000_000 });
  m.mark = m.output.length;
  m.type("R");
  m.expect(/R retry> $/, { maxCycles: 200_000_000 });
  assert.equal(lcdRow(m, 3), "");
  image[0] ^= 0xff;
  m.mark = m.output.length;
  m.type("R");
  m.expect(/A(:\S*)?>$/, { maxCycles: 400_000_000 });
  assert.deepEqual([0, 1, 2, 3].map((r) => lcdRow(m, r)), ["", "", "", ""]);
});

const BAD = new Uint8Array(200).fill(0x55);
for (const [name, files, opts] of [
  ["no STARTUP.CMD", {}, {}],
  ["a file with no display line", { "STARTUP.CMD": startupFile("ECHO HELLO") }, {}],
  ["a missing VDP.SVC", { "STARTUP.CMD": startupFile("VDP.SVC") }, {}],
  ["a bad VDP.SVC", { "VDP.SVC": BAD, "STARTUP.CMD": startupFile("VDP.SVC") }, {}],
  ["a skip past the file", { "STARTUP.CMD": startupFile("CON TTY") }, { key: true }],
]) {
  test(`a board with both displays and ${name} has the ROM's LCD console, and no word`, () => {
    const m = start(files, opts);
    assert.deepEqual([m.read(3) & 3, m.read(m0(m)), word(m, m.sym("GLVEC")), word(m, m.sym("VDVEC")), m.consoleDisplay()], [UC1, UC1, 0, 0, "lcd"], "the console in, with no file");
    if (name.includes("missing") || name.includes("bad")) assert.equal(fcbType(m), "SVC", "the loader's path, not the COM path's");
    assert.equal(m.read(m.sym("CONDEV")) & HWBWRD, 0, "no word");
    assert.ok(!m.lcdScreen().includes("VDP?"));
  });
}

test("VDPLD returns carry when VDP.SVC won't load, and writes nothing on the LCD", () => {
  for (const [opts, row] of [[{ matrix: false }, ""], [{}, "A:SYSTEM>"]]) {
    const m = start({}, opts);
    const top = m.sym("CSTKTOP") - 2;
    m.write(top, 0x00);
    m.write(top + 1, 0x01); // back to 0100h, where the run stops
    m.cpu.cpu.sp = top;
    m.cpu.cpu.pc = m.sym("VDPLD");
    m.runUntil(() => m.pc === 0x100, 50_000_000, "VDPLD returning");
    assert.equal(m.cpu.cpu.flags.C, 1, JSON.stringify(opts));
    assert.equal(lcdRow(m, 3), row, JSON.stringify(opts));
  }
});

test("a line left without an end, and a record full to its last byte, run to a prompt on the ROM's LCD console, with no word", () => {
  const raw = (text) => Buffer.from(text, "latin1");
  for (const [file, ran] of [[raw("VDP.SVC\x1a"), /VDP\.SVC\?/], [raw("ECHO A:\r\n".repeat(14) + "\r\n"), />ECHO A:\r+\nA:\r/]]) {
    const m = start({ "STARTUP.CMD": file });
    assert.match(m.text(0), ran, "the line runs");
    assert.deepEqual([m.read(m0(m)), m.read(m.sym("CONDEV")) & HWBWRD], [UC1, 0]);
  }
});

test("the ROM's LCD console or VDP.SVC, then CON TTY in the file: the LCD shows no word", () => {
  for (const lines of [["CON TTY"], ["SHELL.COM", "CON VDP", "CON TTY"]]) {
    const m = start({ "VDP.SVC": VDP_SVC, "SHELL.COM": SHELL_COM, "STARTUP.CMD": startupFile(...lines) });
    if (lines.length > 1) assert.notEqual(word(m, m.sym("VDVEC")), 0, "VDP.SVC in");
    assert.equal(m.read(m.sym("CONMOD")), 0, lines[0]);
    assert.equal(lcdRow(m, 3), "", lines[0]);
  }
});

test("the LCD shows no word with no VDP, the console then, and with no matrix keyboard, the serial terminal the console", () => {
  for (const [opts, kind] of [[{ tms: false }, "lcd"], [{ matrix: false }, "serial"]]) {
    const m = start({ "STARTUP.CMD": startupFile("ECHO HELLO") }, opts);
    assert.equal(m.consoleDisplay(), kind, JSON.stringify(opts));
    assert.equal(m.read(m.sym("CONDEV")) & HWBWRD, 0, JSON.stringify(opts));
    if (kind === "serial") assert.equal(lcdRow(m, 3), "", JSON.stringify(opts));
  }
});

test("VDP.SVC's UNLOAD with UC1: as the console leaves it there", () => {
  const m = start(both([]));
  say(m, "CON VDP");
  say(m, "CON UC1");
  say(m, "UNLOAD");
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD"))], [UC1, UC1]);
  assert.equal(m.read(m.sym("VDVEC") + 1), 0);
});

test("UNLOAD leaves the ROM's LCD console, on UC1: and from serial, and a warm boot and CON UC1 find it", () => {
  const m = start({});
  const top = word(m, 6);
  assert.match(say(m, "UNLOAD"), /UNLOAD\?/);
  assert.deepEqual([word(m, 6), m.read(m0(m))], [top, UC1]);
  say(m, "CON TTY");
  assert.match(say(m, "UNLOAD"), /UNLOAD\?/);
  assert.deepEqual([word(m, 6), word(m, m.sym("GLVEC")), word(m, m.sym("VDVEC"))], [top, 0, 0]);
  m.traps = 0;
  m.cpu.cpu.pc = 0; // a warm boot on serial
  m.mark = m.output.length;
  m.runUntil(() => m.waitingForInput() && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 200_000_000, "warm boot");
  assert.equal(m.traps, 0);
  say(m, "CON UC1");
  assert.deepEqual([m.read(3) & 3, m.read(m0(m)), m.consoleDisplay()], [UC1, UC1, "lcd"], "CON UC1 takes the ROM's LCD console again");
  assert.match(say(m, LIST), LISTED);
});

test("no matrix keyboard: reset to a prompt on serial with no file, a bad file and no vector call", () => {
  for (const files of [{}, { "VDP.SVC": BAD, "STARTUP.CMD": startupFile("VDP.SVC") }]) {
    const m = start(files, { matrix: false });
    assert.equal(m.traps, 0);
    assert.deepEqual([m.read(m.sym("CONMOD")), word(m, m.sym("VDVEC")), word(m, m.sym("GLVEC"))], [0, 0, 0]);
    if (files["VDP.SVC"]) assert.equal(fcbType(m), "SVC", "the loader's path, not the COM path's");
    assert.match(m.command(LIST), LISTED);
  }
});

test("on UC1: with no VDP driver, with or without a VDP, boot and a warm boot make no vector call", () => {
  for (const tms of [false, true]) {
    const m = start({}, { tms });
    assert.deepEqual([m.read(m.sym("CONMOD")), word(m, m.sym("VDVEC"))], [UC1, 0], `tms ${tms}`);
    m.cpu.cpu.pc = 0;
    m.mark = m.output.length;
    m.runUntil(() => m.waitingForInput() && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 200_000_000, "warm boot");
    assert.equal(m.traps, 0, `tms ${tms}`);
  }
});

test("after CON TTY, VDP.SVC typed takes the console from the serial terminal, and CON UC1 gives it to the LCD (KE-150)", () => {
  const m = start(both([]));
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD"))], [UC1, UC1], "the ROM's LCD console");
  say(m, "CON TTY");
  assert.equal(word(m, 6), TPA_NONE + 0x100, "nothing loaded");
  assert.doesNotMatch(say(m, "VDP.SVC"), /VDP\.SVC\?/, "no refusal");
  assert.equal(word(m, 6), TPA_VDP + 0x100, "it loaded");
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD"))], [CRT, CRT], "and took the console");
  say(m, "CON UC1");
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD")), m.consoleDisplay()], [UC1, UC1, "lcd"], "CON UC1 takes it");
});

test("a second VDP.SVC is refused whole, and the first keeps the console", () => {
  const m = start(at(80), { glcd: false });
  const table = word(m, m.sym("VDVEC"));
  const first = word(m, 6);
  assert.deepEqual([table, m.read(3) & 3], [svcAt(m, "VDBLK"), CRT]);
  assert.match(say(m, "VDP.SVC"), /VDP\.SVC\?/);
  assert.equal(fcbType(m), "SVC", "the loader's path, not the COM path's");
  assert.deepEqual([word(m, 6), word(m, m.sym("VDVEC")), m.read(3) & 3], [first, table, CRT]);
  m.mark = m.output.length;
  m.typeMatrix("unload\r");
  m.runUntil(() => m.waitingForInput() && m.read(m.sym("CONMOD")) === UC1 && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 50_000_000, "the prompt after UNLOAD");
  assert.equal(word(m, m.sym("VDVEC")), 0, "the first gave it back");
  assert.equal(m.consoleDisplay(), "lcd", "to the ROM's LCD console");
  assert.deepEqual(m.violations, []);
});

test("the CRT hook takes a table and returns LINEBUF, refuses a second, and with 0 gives the console back", () => {
  const m = start({}, { matrix: false });
  const STUB = 0x0080;
  const TABLE = 0x3000;
  const callHook = (hl) => {
    [0x06, CRT, 0x21, hl & 0xff, hl >> 8, 0x0e, ABI.TN_DRVR, 0xcd, m.sym("TEC_SVC") & 0xff, m.sym("TEC_SVC") >> 8, 0x18, 0xfe].forEach((v, i) => m.write(STUB + i, v));
    m.cpu.cpu.sp = 0x0100;
    m.cpu.cpu.pc = STUB;
    m.runUntil(() => m.pc === STUB + 10, 1_000_000, "TN_DRVR");
    const c = m.cpu.cpu;
    return { hl: (c.h << 8) | c.l, carry: c.flags.C };
  };
  assert.equal(word(m, m.sym("VDVEC")), 0, "no table on a serial board");
  assert.equal(callHook(TABLE).carry, 1, "and no keyboard, no table");
  m.write(m.sym("CONDEV"), m.read(m.sym("CONDEV")) | 1);
  assert.deepEqual(callHook(TABLE), { hl: m.sym("LINEBUF"), carry: 0 });
  assert.equal(word(m, m.sym("VDVEC")), TABLE);
  assert.deepEqual(callHook(TABLE + 0x100), { hl: TABLE + 0x100, carry: 1 }, "a second table refused, HL as given");
  assert.equal(word(m, m.sym("VDVEC")), TABLE, "and the first kept");
  m.write(m.sym("CONMOD"), CRT);
  callHook(0);
  assert.deepEqual([word(m, m.sym("VDVEC")), m.read(m.sym("CONMOD"))], [0, 0], "the table dropped, the console serial");
  assert.deepEqual(callHook(TABLE + 0x100), { hl: m.sym("LINEBUF"), carry: 0 }, "and a table taken again");
  assert.deepEqual(m.violations, []);
});

test("a claimed VDP takes no row-move call: VDP.SVC's code isn't entered while a program owns it", () => {
  const m = start(at(80));
  hw(m, VIDEO, 1);
  const base = m.read(m.sym("SVCHEAD")) << 8, end = base + 0x300; // VDP.SVC's three pages
  assert.equal(word(m, m.sym("VDVEC")), svcAt(m, "VDBLK"));
  let entered = 0;
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc >= base && m.pc < end) entered += 1;
    return step();
  };
  const STUB = 0x0060;
  [0xcd, m.sym("BCONST") & 0xff, m.sym("BCONST") >> 8, 0x18, 0xfe].forEach((v, i) => m.write(STUB + i, v));
  Object.assign(m.cpu.cpu, { sp: 0x0100, pc: STUB });
  m.runUntil(() => m.pc === STUB + 3, 20_000_000, "BCONST");
  assert.equal(entered, 0);
});

test("the take runs only for a service with its table in its own page", async () => {
  const m = start(both([], { "RES.SVC": await service("res") }));
  say(m, "CON TTY");
  say(m, "RES.SVC");
  assert.equal(m.read(m.sym("CONMOD")), 0, "any other service leaves the console");
});

const VREG1 = (m) => m.tec1g.state.display.tms9918.stateSnapshot().registers[1];

test("a claim with VDP.SVC's console on CRT:: nothing drawn, and release restores it", () => {
  const m = start(at(40));
  assert.equal(hw(m, VIDEO, 1), 0);
  gfx(m, VDPREG, { a: 0xc0, b: 1 });
  assert.equal(VREG1(m), 0xc0, "the program's mode");
  assert.equal(hw(m, VIDEO, 0), 0);
  assert.equal(VREG1(m), 0xd0, "text mode back");
});

test("a claim with VDP.SVC in, on UC1:: release restores the VDP, and the LCD stays the console", () => {
  const m = start(both([]));
  assert.doesNotMatch(say(m, "VDP.SVC"), /VDP\.SVC\?/);
  assert.equal(m.read(m.sym("CONMOD")), CRT, "it took the console");
  say(m, "CON UC1");
  assert.equal(m.read(m.sym("CONMOD")), UC1, "and gave it to the LCD");
  hw(m, VIDEO, 1);
  gfx(m, VDPREG, { a: 0xc0, b: 1 });
  assert.equal(hw(m, VIDEO, 0), 0);
  assert.equal(VREG1(m), 0xd0);
  assert.equal(m.read(m.sym("CONMOD")), UC1);
});

test("a claim with no console on the VDP, with no matrix keyboard or no VDP.SVC: refused by nothing, and nothing is restored", () => {
  for (const opts of [{ matrix: false }, {}]) {
    const m = start({}, opts);
    assert.equal(word(m, m.sym("VDVEC")), 0, "no VDP driver");
    const before = VREG1(m);
    const bdos = word(m, 6);
    let wild = 0;
    const step = m.step.bind(m);
    m.step = () => {
      if (m.pc === bdos) wild += 1; // through word 0's sixth byte
      return step();
    };
    assert.equal(hw(m, VIDEO, 1), 0, JSON.stringify(opts));
    assert.equal(m.read(m.sym("VCLAIM")) !== 0, true, "claimed on the cold probe alone");
    assert.equal(hw(m, VIDEO, 0), 0);
    assert.equal(VREG1(m), before);
    assert.deepEqual([m.traps, wild], [0, 0]);
  }
});

test("a program reading VRAM on VDP.SVC's console sees the names and patterns it saw", () => {
  const m = start(at(80));
  const v = m.tec1g.state.display.tms9918.stateSnapshot().vram;
  assert.deepEqual([...v.slice(0x41 * 8, 0x41 * 8 + 8)], [...Machine.font.subarray(0x21 * 8, 0x22 * 8)]);
  assert.ok([...v.slice(0x1000, 0x1000 + 80 * 24)].includes(0x41), "the screen's A> in the name table");
});

/** What fn writes to the VDP's control port. */
function ports(m, fn) {
  const seen = [];
  const io = m.cpu.hardware.ioWrite;
  m.cpu.hardware.ioWrite = (port, value) => {
    if ((port & 0xff) === 0xbf) seen.push(value & 0xff);
    io(port, value);
  };
  try {
    return [fn(), seen];
  } finally {
    m.cpu.hardware.ioWrite = io;
  }
}

const WIDTHS = [[80, 0xd0], [40, 0xd0], [32, 0xc0]];
const vram = (m) => m.tec1g.state.display.tms9918.stateSnapshot().vram;
const cold = (m, off) => hw(m, VIDEO, off);
const ramAt = (m, a, n) => Array.from({ length: n }, (_, i) => m.read(a + i));

for (const [cols, r1] of WIDTHS) {
  test(`at ${cols} columns: each graphics entry against VRAM under a claim, then release and warm boot give the text back`, () => {
    const m = start(at(cols));
    assert.notEqual(vdpTable(m, ABI.VDPVER), null, "the record's version 4, with the width");
    assert.equal(vdpTable(m, ABI.VDPVER + 1), null, "and no higher");
    assert.equal(vdpTable(m), svcAt(m, "VDBLK"), "the table is VDP.SVC's block");
    assert.equal(cold(m, 1), 0);
    gfx(m, VDPREG, { a: 0x1c, b: 7 });
    assert.equal(m.tec1g.state.display.tms9918.stateSnapshot().registers[7], 0x1c);
    gfx(m, VDPFIL, { a: 0x5a, d: 1, e: 0x2c, h: 0x30, l: 0 });
    const filled = vram(m);
    assert.ok(filled.slice(0x3000, 0x3000 + 300).every((b) => b === 0x5a));
    assert.equal(filled[0x3000 + 300], 0, "the fill stops at its count");
    gfx(m, VDPFIL, { a: 0xa5, d: 0, e: 0, h: 0x30, l: 0 });
    assert.equal(vram(m)[0x3000], 0x5a, "a count of zero fills nothing");
    const data = Array.from({ length: 300 }, (_, i) => (i * 3) & 0xff);
    data.forEach((v, i) => m.write(0x2100 + i, v));
    const [, wrote] = ports(m, () => gfx(m, VDPWR, { b: 1, c: 0x2c, d: 0x21, e: 0, h: 0x32, l: 0 }));
    assert.deepEqual(wrote.slice(0, 2), [0x00, 0x72], "the VDP is told a write");
    assert.deepEqual([...vram(m).slice(0x3200, 0x3200 + 300)], data);
    const [, read] = ports(m, () => gfx(m, VDPRD, { b: 1, c: 0x2c, d: 0x28, e: 0, h: 0x32, l: 0 }));
    assert.deepEqual(read.slice(0, 2), [0x00, 0x32], "the VDP is told a read");
    assert.deepEqual(ramAt(m, 0x2800, 300), data, "VRAM read back");
    m.write(0x2100, data[0] ^ 0xff);
    gfx(m, VDPWR, { b: 0, c: 0, d: 0x21, e: 0, h: 0x32, l: 0 });
    assert.equal(vram(m)[0x3200], data[0], "a count of zero writes nothing");
    m.write(0x2900, 0x77);
    gfx(m, VDPRD, { b: 0, c: 0, d: 0x29, e: 0, h: 0x32, l: 0 });
    assert.equal(m.read(0x2900), 0x77, "a count of zero reads nothing");
    assert.equal(cold(m, 0), 0);
    assert.equal(VREG1(m), r1, "release: text mode");
    assert.equal(m.tec1g.state.display.tms9918.stateSnapshot().registers[7], 0x31);
    cold(m, 1);
    gfx(m, VDPREG, { a: 0xe2, b: 1 });
    m.cpu.cpu.pc = 0;
    m.mark = m.output.length;
    m.runUntil(() => m.waitingForInput() && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 200_000_000, "warm boot");
    assert.equal(m.read(m.sym("VCLAIM")), 0, "program exit releases");
    assert.equal(VREG1(m), r1, "warm boot: text mode");
    assert.deepEqual(m.violations, []);
  });

  test(`at ${cols} columns: the whole pattern table after the take, CONSWV, a release and a warm boot`, () => {
    const m = start(at(cols));
    const want = Array.from({ length: 256 }, (_, code) => {
      const c = code & 0x7f;
      const glyph = [...Machine.font.subarray(c < 0x20 ? 0 : (c - 0x20) * 8, c < 0x20 ? 8 : (c - 0x20) * 8 + 8)];
      return code & 0x80 ? glyph.map((v) => ~v & 0xff) : glyph;
    }).flat();
    const patterns = (label) => assert.deepEqual([...vram(m).slice(0, 0x800)], want, label);
    const wreck = () => vram(m).fill(0, 0, 0x800);
    assert.equal(m.tec1g.state.display.tms9918.stateSnapshot().registers[7], 0x31, "cold boot palette");
    patterns("after the take");
    wreck();
    say(m, "CON TTY");
    say(m, "CON CRT");
    assert.equal(m.read(m.sym("CONMOD")), CRT);
    patterns("after CONSWV");
    cold(m, 1);
    wreck();
    cold(m, 0);
    patterns("after a release");
    wreck();
    m.cpu.cpu.pc = 0;
    m.mark = m.output.length;
    m.runUntil(() => m.waitingForInput() && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 200_000_000, "warm boot");
    patterns("after a warm boot");
  });
}


test("INIT failing leaves no record and the old ceiling", () => {
  for (const [name, opts, files] of [["VDP.SVC", { tms: false, glcd: false }, { "VDP.SVC": VDP_SVC }], ["VDP.SVC", { matrix: false }, { "VDP.SVC": VDP_SVC }]]) {
    const plain = word(start({}, opts), 6);
    const m = start({ ...files, "STARTUP.CMD": startupFile(name) }, opts);
    assert.equal(m.read(m.sym("SVCRC")), 1, `${name}'s INIT ran and failed`);
    assert.deepEqual([word(m, 6), m.read(m.sym("SVCHEAD")), word(m, m.sym("REGHEAD")), word(m, m.sym("VDVEC")), word(m, m.sym("GLVEC"))], [plain, 0, 0, 0, 0], `${name} ${JSON.stringify(opts)}`);
  }
});

const ROW = "A program's row 3...";
const writeRow3 = (m) => {
  [...ROW].forEach((ch, i) => m.write(0x2000 + i, ch.charCodeAt(0)));
  assert.equal(callAt(m, m.sym("TEC_SVC"), { b: 3, c: ABI.TN_LCD, h: 0x20, l: 0 }).a, 0);
  assert.equal(lcdRow(m, 3), ROW);
};

// These run on the serial terminal, CON TTY, with the matrix keyboard there
// for a take.

test("row 3: a take leaves a program's row alone, with nothing up", () => {
  const m = start({ "VDP.SVC": VDP_SVC }, { glcd: false });
  say(m, "CON TTY");
  writeRow3(m);
  say(m, "CON VDP");
  assert.equal(m.read(m0(m)), CRT);
  assert.equal(lcdRow(m, 3), ROW);
});

// The ROM writes no word on the LCD (ABI 6.7): a failed CON VDP leaves row 3
// as it was, and INFO's HWBWRD stays 0.

test("row 3: a failed CON VDP on the serial terminal writes nothing there, a program's row stays, and the VDP's driver typed takes the console", () => {
  const m = start({ "VDPX.SVC": VDP_SVC });
  const info = () => callAt(m, m.sym("TEC_SVC"), { c: HWINFO }).b & HWBWRD;
  say(m, "CON TTY");
  say(m, "CON VDP");
  assert.equal(m.read(m0(m)), 0, "the serial terminal stays");
  assert.equal(lcdRow(m, 3), "", "no word");
  assert.equal(info(), 0);
  writeRow3(m);
  say(m, "CON VDP");
  assert.equal(lcdRow(m, 3), ROW, "a program's row stays");
  assert.equal(word(m, 6), TPA_NONE + 0x100, "nothing loaded");
  assert.doesNotMatch(say(m, "VDPX.SVC"), /VDPX\.SVC\?/, "no refusal");
  assert.equal(word(m, 6), TPA_VDP + 0x100, "it loaded");
  assert.equal(m.read(3) & 3, CRT, "and took the console");
  assert.equal(lcdRow(m, 3), ROW);
  assert.equal(info(), 0);
});

test("row 3: a failed CON VDP in the file leaves the LCD blank with the serial terminal the console; on the LCD's console the line is quiet", () => {
  const m = start({ "STARTUP.CMD": startupFile("CON VDP") }, { matrix: false });
  assert.equal(m.read(m0(m)), 0);
  assert.equal(m.read(m.sym("CONDEV")) & HWBWRD, 0);
  assert.equal(lcdRow(m, 3), "");
  const lcd = start({ "STARTUP.CMD": startupFile("CON VDP") });
  assert.deepEqual([lcd.read(m0(lcd)), lcd.read(lcd.sym("CONDEV")) & HWBWRD], [UC1, 0]);
  assert.doesNotMatch(lcd.text(0), /VDP\?/, "the file's quiet path, and the LCD's rows the console's");
});

test("the probe needs both patterns: a VDP that answers one way is not present", () => {
  const m = new Machine({ ...romFor(), sdImage: standardCard(), clock: TEST_CLOCK, tms: true, matrix: true });
  const read = m.cpu.hardware.ioRead;
  m.cpu.hardware.ioRead = (port) => ((port & 0xff) === 0xbe ? 0x5a : read(port));
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  assert.equal(m.read(m.sym("CONDEV")) & 2, 0);
});


/** A card for the page's VDP: the standard card with VDP.SVC on A:, as the starter card has it. */
const vdpCard = () => {
  const image = standardCard();
  volume(image, "A").write("VDP.SVC", VDP_SVC);
  return image;
};

test("the web host: a stored card with an old VDP.SVC says so and offers a new starter", () => {
  const image = standardCard();
  const a = volume(image, "A");
  const old = Uint8Array.from(VDP_SVC);
  old[1] = 2;
  a.write("VDP.SVC", old);
  a.write("STARTUP.CMD", startupFile("PICO.SVC", "DIR"));
  const before = image.slice();
  assert.match(cardProblem(image, "tms"), /VDP\.SVC is format 2, from an older Tecos.*A new starter card/);
  assert.deepEqual(prepareCard(image, "tms", "80").changed, false);
  assert.deepEqual(image, before, "the card as it was");
  assert.equal(cardProblem(image, "lcd"), null, "the LCD's console is the ROM's: the page asks for no file");
  assert.match(cardProblem(image, "glcd"), /no GLCD\.SVC/, "the GLCD's is GLCD.SVC's since KD-488");
  a.write("GLCD.SVC", OLD_GLCD);
  assert.equal(cardProblem(image, "glcd"), null, "an old one of this format the page can't tell: the ROM refuses it at load (glcd-legacy)");
  assert.equal(cardProblem(image, "lcd"), null, "and doesn't matter to the LCD");
  a.write("GLCD.SVC", GLCD_SVC);
  assert.equal(cardProblem(image, "glcd"), null);
  a.write("VDP.SVC", VDP_SVC);
  assert.equal(cardProblem(image, "tms"), null);
});

test("the web host: power-on writes the width's CON VDP line and no file, says what a card lacks, and a card with no drive A doesn't stop it", () => {
  const image = standardCard();
  assert.match(cardProblem(image, "tms"), /no VDP\.SVC: it boots as its STARTUP\.CMD says/);
  assert.match(cardProblem(image, "glcd"), /no GLCD\.SVC: it boots as its STARTUP\.CMD says/);
  assert.equal(cardProblem(image, "lcd"), null);
  assert.match(prepareCard(new Uint8Array(4096), "tms", "80").problem, /no drive A/);
  assert.match(prepareCard(new Uint8Array(4096), "glcd", "80").problem, /no drive A/);
  const a = volume(image, "A");
  a.write("STARTUP.CMD", startupFile("PICO.SVC", "GLCD.SVC", "DIR"));
  const lacking = image.slice();
  assert.equal(prepareCard(image, "tms", "40").changed, false, "a card with no VDP.SVC is left as it was");
  assert.deepEqual(image, lacking);
  a.write("VDP.SVC", VDP_SVC);
  const names = () => volume(image, "A").list().map((f) => f.name).sort();
  const had = names();
  assert.deepEqual(prepareCard(image, "tms", "40"), { problem: null, note: null, changed: true }, "the width's line");
  assert.equal(startupText(image), "CON VDP 40\r\nDIR\r\n");
  assert.deepEqual(names(), had, "no file written");
  assert.equal(prepareCard(image, "tms", "40").changed, false);
  assert.deepEqual(prepareCard(image, "tms", "32"), { problem: null, note: null, changed: true }, "a width change");
  assert.equal(startupText(image), "CON VDP 32\r\nDIR\r\n");
  assert.deepEqual(prepareCard(image, "tms", "80"), { problem: null, note: null, changed: true }, "explicit 80 line");
  assert.equal(startupText(image), "CON VDP 80\r\nDIR\r\n");
  assert.deepEqual(prepareCard(image, "lcd", "40"), { problem: null, note: null, changed: true }, "the LCD's console is the ROM's: no display line");
  assert.equal(startupText(image), "DIR\r\n");
  assert.deepEqual(names(), had, "and no file written for it");
  assert.equal(prepareCard(image, "lcd", "40").changed, false);
  assert.equal(prepareCard(image, "glcd", "40").changed, false, "a card with no GLCD.SVC is left as it was");
  a.write("GLCD.SVC", GLCD_SVC);
  assert.deepEqual(prepareCard(image, "glcd", "40"), { problem: null, note: null, changed: true }, "the GLCD's line, with no width");
  assert.equal(startupText(image), "CON GLCD\r\nDIR\r\n");
  assert.deepEqual(prepareCard(image, "tms", "32"), { problem: null, note: null, changed: true }, "and the VDP's in its place");
  assert.equal(startupText(image), "CON VDP 32\r\nDIR\r\n");
});

test("the web host: a card whose STARTUP.CMD is read-only keeps it, and the page says why it boots as it is (KE-AR10)", () => {
  const image = vdpCard();
  volume(image, "A").write("STARTUP.CMD", startupFile("DIR"), { readOnly: true });
  const before = Uint8Array.from(image);
  assert.deepEqual(prepareCard(image, "tms", "40"), {
    problem: "This card's STARTUP.CMD is read-only, so the page can't set its display line; it boots as it is",
    note: null,
    changed: false,
  });
  assert.deepEqual(image, before, "the card byte for byte");
  assert.match(prepareCard(image, "tms", "80").problem, /read-only/, "explicit 80 also needs its line");
  assert.deepEqual(prepareCard(image, "lcd", "80"), { problem: null, note: null, changed: false }, "the LCD needs no line, so nothing to write");
  const older = vdpCard();
  volume(older, "A").write("STARTUP.CMD", startupFile("CON PICO 40", "DIR"), { readOnly: true });
  const old = Uint8Array.from(older);
  assert.match(prepareCard(older, "lcd", "80").problem, /read-only/, "an old card's CON PICO line can't be taken out");
  assert.deepEqual(older, old);
});

test("the web host: a user's CON CRT width line goes with the page's own, so the selector's width stands", () => {
  const image = vdpCard();
  const a = volume(image, "A");
  a.write("STARTUP.CMD", startupFile("CON CRT 32", "DIR!CON CRT: 40!DIR B:", "con vdp 40", "CON PICO 32"));
  assert.deepEqual(prepareCard(image, "tms", "80"), { problem: null, note: null, changed: true });
  assert.equal(startupText(image), "CON VDP 80\r\nDIR!DIR B:\r\n", "explicit 80 line");
  a.write("STARTUP.CMD", startupFile("CON CRT 32", "DIR"));
  prepareCard(image, "tms", "40");
  assert.equal(startupText(image), "CON VDP 40\r\nDIR\r\n", "the selector's 40 alone");
  a.write("STARTUP.CMD", startupFile("CON CRT", "CON UC1", "CON LCD", "CON GLCD", "CON TTY", "DIR"));
  prepareCard(image, "tms", "80");
  assert.equal(startupText(image), "CON VDP 80\r\nCON TTY\r\nDIR\r\n", "a line choosing a display goes too, since KD-488, so the selector's display stands; CON TTY isn't one");
  a.write("STARTUP.CMD", startupFile("CON VDP 40", "CON CRT 32", "DIR"));
  prepareCard(image, "lcd", "80");
  assert.equal(startupText(image), "DIR\r\n", "for the LCD every width line goes");
});

const startupText = (image) => Buffer.from(volume(image, "A").read("STARTUP.CMD")).toString("latin1").split("\x1a")[0];

test("the web host: a chained startup line loses its display pieces and keeps the rest", () => {
  const image = vdpCard();
  const a = volume(image, "A");
  a.write("STARTUP.CMD", startupFile("PICO.SVC!GLCD.SVC!DIR", "DIR!:GLCD.SVC!DIR B:", "PICO40.SVC!CON PICO 32!VDP.SVC", "PICO32.SVC!CON VDP 40"));
  assert.deepEqual(prepareCard(image, "tms"), { problem: null, note: null, changed: true });
  assert.equal(startupText(image), "CON VDP 80\r\nDIR\r\nDIR!DIR B:\r\n");
  assert.equal(prepareCard(image, "tms").changed, false);
  assert.deepEqual(prepareCard(image, "lcd"), { problem: null, note: null, changed: true });
  assert.equal(startupText(image), "DIR\r\nDIR!DIR B:\r\n");
  assert.equal(prepareCard(image, "lcd").changed, false);
});

test("the web host: a kept piece keeps its own separator when one before it goes, and an older card's colon becomes &", () => {
  const cases = [
    ["X!:PICO.SVC!Y", "X!Y"],
    ["X!PICO.SVC!:Y", "X &Y"],
    ["X!:PICO.SVC!:Y", "X &Y"],
    ["X!:PICO.SVC!GLCD.SVC!Y", "X!Y"],
    ["X!PICO.SVC!:GLCD.SVC!Y", "X!Y"],
    ["X &PICO.SVC &Y", "X &PICO.SVC &Y"],
    ["X!:VDP.SVC!:Y", "X &Y"],
    ["X &CON VDP 40 &Y", "X &CON VDP 40 &Y"],
    [":X", "X"],
  ];
  for (const [line, want] of cases) {
    const image = vdpCard();
    const a = volume(image, "A");
    a.write("STARTUP.CMD", startupFile(line));
    prepareCard(image, "tms");
    assert.equal(startupText(image), `CON VDP 80\r\n${want}\r\n`, line);
    assert.equal(prepareCard(image, "tms").changed, false, line);
    prepareCard(image, "lcd");
    assert.equal(startupText(image), `${want}\r\n`, `${line}, for the LCD`);
  }
});

test("the web host: each line's first piece starts unconditionally, an older card's colon there gone", () => {
  const cases = [
    [["PICO.SVC", ":VOLS"], "VOLS"],
    [["DIR", "PICO.SVC", ":VOLS", ":DIR B:"], "DIR\r\nVOLS\r\nDIR B:"],
    [["X!:PICO.SVC", ":Y"], "X\r\nY"],
    [["X!:PICO.SVC", "Y"], "X\r\nY"],
    [["X!PICO.SVC", ":Y"], "X\r\nY"],
  ];
  for (const [lines, want] of cases) {
    const image = vdpCard();
    const a = volume(image, "A");
    a.write("STARTUP.CMD", startupFile(...lines));
    prepareCard(image, "tms");
    assert.equal(startupText(image), `CON VDP 80\r\n${want}\r\n`, lines.join("|"));
  }
});

test("the web host: VOLS on the line after an old PICO.SVC line runs, with no old display line left", () => {
  const image = vdpCard();
  const a = volume(image, "A");
  a.write("VOLS.COM", Uint8Array.from([0xc9]));
  a.write("SHELL.COM", SHELL_COM);
  a.write("STARTUP.CMD", startupFile("PICO.SVC", ":VOLS"));
  prepareCard(image, "tms");
  assert.equal(startupText(image), "CON VDP 80\r\nVOLS\r\n");
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, tms: true, matrix: true, glcd: false });
  m.runUntil(() => m.ready() && /A(:\S*)?>$/.test(m.text(0)), 800_000_000, "the prompt after the file");
  assert.match(m.text(0), />VOLS\r/);
  assert.doesNotMatch(m.text(0), /PICO\.SVC|VDP\.SVC|GLCD\.SVC|VOLS\?/);
  assert.deepEqual([m.read(m0(m)), m.read(m.sym("VWID"))], [CRT, 80], "CON VDP 80 made the VDP the console");
});

test("the web host: the piece after a display piece loses its colon and runs", () => {
  const image = vdpCard();
  const a = volume(image, "A");
  a.write("VOLS.COM", Uint8Array.from([0xc9]));
  a.write("SHELL.COM", SHELL_COM);
  a.write("STARTUP.CMD", startupFile("PICO.SVC!:VOLS", "DIR!GLCD.SVC!PICO.SVC!:DIR B:!:DIR A:"));
  prepareCard(image, "tms", "40");
  assert.equal(startupText(image), "CON VDP 40\r\nVOLS\r\nDIR &DIR B: &DIR A:\r\n");
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, tms: true, matrix: true, glcd: false });
  m.runUntil(() => m.ready() && /A(:\S*)?>$/.test(m.text(0)), 800_000_000, "the prompt after the file");
  assert.match(m.text(0), />CON VDP 40\r[\s\S]*>VOLS\r/, "VOLS runs after the display's line");
  assert.doesNotMatch(m.text(0), /VOLS\?/);
});

test("the web host: a card with .DRV files is refused in its own words and left alone", () => {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("PICO.DRV", BAD);
  a.write("VDP.DRV", VDP_SVC);
  a.write("GLCD.DRV", OLD_GLCD);
  a.write("STARTUP.CMD", startupFile("PICO.DRV", "VDP.DRV", "GLCD.DRV", "MY.DRV"));
  const before = image.slice();
  const { problem, changed } = prepareCard(image, "tms");
  assert.match(problem, /older Tecos: this ROM doesn't load VDP\.DRV.*A new starter card has VDP\.SVC/);
  assert.equal(changed, false);
  assert.deepEqual(image, before);
});

test("the web host: an old card's words name the display asked for, or else what it has", () => {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("PICO.DRV", BAD);
  assert.match(cardProblem(image, "tms"), /doesn't load PICO\.DRV.*has VDP\.SVC/, "what it has: the retired file's own name");
  a.write("VDP.DRV", VDP_SVC);
  assert.match(cardProblem(image, "tms"), /doesn't load VDP\.DRV/, "the display asked for");
  assert.equal(cardProblem(image, "lcd"), null, "the LCD's console is the ROM's: the page asks for no file");
  assert.match(cardProblem(image, "glcd"), /doesn't load .*\.DRV.*has GLCD\.SVC/, "and the GLCD's names GLCD.SVC");
  const before = image.slice();
  assert.equal(prepareCard(image, "tms", "40").changed, false, "an older card isn't given a driver");
  assert.deepEqual(image, before);
});

test("the web host: a card whose files were renamed by hand has its .DRV display lines taken out", () => {
  const image = vdpCard();
  const a = volume(image, "A");
  a.write("STARTUP.CMD", startupFile("PICO.DRV", "GLCD.DRV", "VDP.DRV", "PICO40.DRV", "MY.DRV"));
  assert.deepEqual(prepareCard(image, "tms"), { problem: null, note: null, changed: true });
  assert.equal(startupText(image), "CON VDP 80\r\nMY.DRV\r\n");
  a.write("STARTUP.CMD", startupFile("PICO.DRV", "GLCD.DRV", "VDP.DRV", "MY.DRV"));
  assert.deepEqual(prepareCard(image, "lcd"), { problem: null, note: null, changed: true });
  assert.equal(startupText(image), "MY.DRV\r\n");
});

test("a failed CON VDP leaves the console as it was, and a later one takes the VDP", () => {
  const m = start({ "VDP.XXX": VDP_SVC, "SHELL.COM": SHELL_COM });
  assert.equal(m.read(m0(m)), UC1);
  say(m, "CON VDP");
  assert.equal(m.read(m0(m)), UC1, "the console is still the LCD");
  assert.equal(m.read(3) & 3, UC1, "and so is the IOBYTE's CON: field");
  say(m, "A:SHELL.COM REN VDP.SVC=VDP.XXX"); // REN is the shell's
  say(m, "CON VDP");
  assert.equal(m.read(m0(m)), CRT);
  assert.equal(m.read(3) & 3, CRT);
});

test("the web host: the page's card boots on the board with both displays with no line refused (KE-150)", async () => {
  const card = async () => {
    const image = standardCard();
    const a = volume(image, "A");
    for (const f of await displayFiles(ROOT)) a.write(f.name, f.bytes);
    assert.equal(startupText(image), "SHELL.COM\r\nVDP.SVC\r\nGLCD.SVC\r\nHELP /S\r\n", "the starter's own lines, for a real board");
    return image;
  };
  const run = (image) => {
    const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, tms: true, matrix: true, glcd: true });
    m.runUntil(() => m.ready() && /A(:\S*)?>$/.test(m.text(0)), 800_000_000, "the prompt");
    assert.doesNotMatch(m.text(0), /\?\r\n/, "no line refused");
    assert.deepEqual(m.violations, []);
    return m;
  };

  const tms = await card();
  assert.deepEqual(prepareCard(tms, "tms", "80"), { problem: null, note: null, changed: true });
  assert.equal(startupText(tms), "SHELL.COM\r\nCON VDP 80\r\nHELP /S\r\n", "the page explicitly selects 80, after the shell");
  const v = run(tms);
  assert.deepEqual([v.read(m0(v)), v.read(v.sym("VWID"))], [CRT, 80], "the page's VDP the console at its width");
  assert.ok(v.screen().some((l) => /^A(:\S*)?>$/.test(l.trim())), "the prompt on the VDP's screen");

  const glcd = await card();
  assert.deepEqual(prepareCard(glcd, "glcd", "80"), { problem: null, note: null, changed: true });
  assert.equal(startupText(glcd), "SHELL.COM\r\nCON GLCD\r\nHELP /S\r\n", "the shell, then CON GLCD for GLCD.SVC");
  const g = run(glcd);
  assert.deepEqual([g.read(m0(g)), g.read(g.sym("VWID")), g.consoleDisplay()], [UC1, 21, "glcd"], "GLCD.SVC's console");

  const lcd = await card();
  assert.deepEqual(prepareCard(lcd, "lcd", "80"), { problem: null, note: null, changed: true });
  assert.equal(startupText(lcd), "SHELL.COM\r\nHELP /S\r\n", "the shell and help hint on the ROM LCD");
  const l = run(lcd);
  assert.deepEqual([l.read(m0(l)), l.consoleDisplay()], [UC1, "lcd"], "the ROM's LCD console");
});

// KE-154: the page reads user 0 only, leaves a read-only A: and a card it
// can't finish preparing as they are, and the card then boots as it is.
const bootsToPrompt = (image) => {
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, tms: true, matrix: true });
  m.runUntil(() => m.ready() && /A(:\S*)?>$/.test(m.text(0)), 800_000_000, "the prompt");
  return m;
};

test("the web host: a VDP.SVC in user 3 isn't A:'s (KE-154)", () => {
  const image = standardCard();
  volume(image, "A").write("VDP.SVC", VDP_SVC, { user: 3 });
  assert.match(cardProblem(image, "tms"), /no VDP\.SVC/, "user 3's file isn't the one the ROM loads");
  volume(image, "A").write("VDP.SVC", VDP_SVC);
  assert.equal(cardProblem(image, "tms"), null, "user 0's is");
});

test("the web host: a read-only A: is left byte for byte, and the card boots as it is (KE-154)", () => {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A", readOnly: true },
    { geometry: "G8M", label: "WORK", mount: "B" },
  ]);
  volume(image, "A").write("VDP.SVC", VDP_SVC);
  volume(image, "A").write("STARTUP.CMD", startupFile("DIR"));
  const before = image.slice();
  const got = prepareCard(image, "tms", "80");
  assert.equal(got.changed, false);
  assert.match(got.problem, /couldn't be prepared .*read-only.*boots as it is/);
  assert.deepEqual(image, before);
  assert.deepEqual(prepareCard(image, "lcd", "80"), { problem: null, note: null, changed: false }, "the LCD's card needs nothing written");
  assert.deepEqual(image, before);
  assert.match(bootsToPrompt(image).text(0), />DIR\r/, "its own STARTUP.CMD ran");
});

test("the web host: a full directory leaves the card as it was, and it boots (KE-154)", () => {
  const image = vdpCard();
  const a = volume(image, "A"); // no STARTUP.CMD: the width's line needs a new entry
  for (let i = 0; a.list().length < a.entries; i += 1) a.write(`F${i}.DAT`, new Uint8Array());
  const before = image.slice();
  let got;
  assert.doesNotThrow(() => (got = prepareCard(image, "tms", "80")));
  assert.equal(got.changed, false);
  assert.match(got.problem, /couldn't be prepared .*boots as it is/);
  assert.deepEqual(image, before);
  const m = bootsToPrompt(image);
  assert.deepEqual([m.read(m0(m)), m.consoleDisplay()], [UC1, "lcd"], "the unchanged card boots on the ROM's LCD console");
});

// FL-10 (Origo KD-436): the pattern load goes glyph by glyph through FNTGLY.
// 146,793 T at 782b007, from the 768-byte table; within 240,000 while the load
// was the ROM's. Since the swap (KD-485) VDP.SVC loads it, each of the 256
// glyphs through TN_GLYPH and TEC_SVC's dispatch, about 43 T a glyph more
// (11,000 T): 243,357 T at 80 and 40, 244,715 at 32. Each load within 250,000.
test("VDP.SVC's pattern load through TN_GLYPH and FNTGLY takes at most 250,000 T at each width", (t) => {
  const m = boot(standardCard(), { tms: true, matrix: true, width: 40 });
  const calls = callTimes(m, () => svcAt(m, "TMSSET")); // VDP.SVC's since the swap (KD-485)
  for (const w of [80, 40, 32]) {
    calls.length = 0;
    runLine(m, `CON VDP ${w}`);
    assert.equal(calls.length, 1, `CON VDP ${w}: one pattern load`);
    t.diagnostic(`measured: CON VDP ${w} pattern load ${calls[0]} T`);
    assert.ok(calls[0] <= 250_000, `CON VDP ${w}: ${calls[0]} T`);
  }
});
