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
import { SHELL_COM } from "./lib/transient.mjs";

const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const m0 = (m) => m.sym("CONMOD");
const CRT = 1;
const UC1 = 3;

/** VDP.SVC's symbols, as offsets from its first page. */
const SVC = (await makeSvc(resolve(ROOT, "services/vdp.asm"), { work: resolve(ROOT, "build/svc") })).symbols;
/** Where VDP.SVC's symbol NAME is, with VDP.SVC the lowest resident. */
const svcAt = (m, name) => (m.read(m.sym("SVCHEAD")) << 8) + SVC[name];

/** A listing of one name from the bare prompt: DIR is SHELL.COM's, run by name. */
 // its row, which the echoed command cannot give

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

test("a service loading with VDP.SVC in installs, and says nothing", async () => {
  const m = start({ "VDP.SVC": VDP_SVC, "RES.SVC": await service("res"), "STARTUP.CMD": startupFile("VDP.SVC") }, { glcd: false });
  assert.equal(m.read(m0(m)), CRT, "VDP.SVC in");
  assert.doesNotMatch(say(m, "RES.SVC"), /RES\.SVC\?/);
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

/**
 * TPA on the starter card with nothing loaded, and with VDP.SVC in: its three
 * pages under the stub's page. Retaken at the swap (KD-485): the ROM's GLCD
 * console's 209 bytes of state took the place of the VDP's 96 in the BIOS's;
 * and again at KD-488, when the LCD's 82 took the GLCD's place and the CCP's
 * stack grew 8.
 */
const TPA_NONE = 47094; // 47,093 before LISTEN left the BDOS, 46,974 before KD-488, 47,088 before the swap, 47,091 before ABI 6.3, 47,238 before ABI 5.6
const TPA_VDP = 46080; // VDP.SVC's three pages under the stub's page, B500h; GLCD.SVC's four were 45,824

const REF = JSON.parse(readFileSync(resolve(ROOT, "test/vdp-screens.json"), "utf8"));
for (const cols of [80, 40, 32]) {
  if (cols === 32) test(`at ${cols} columns VDP.SVC's screens equal the ROM console's, step by step`, () => {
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

const BAD = new Uint8Array(200).fill(0x55);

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

test("the take runs only for a service with its table in its own page", async () => {
  const m = start(both([], { "RES.SVC": await service("res") }));
  say(m, "CON TTY");
  say(m, "RES.SVC");
  assert.equal(m.read(m.sym("CONMOD")), 0, "any other service leaves the console");
});

const VREG1 = (m) => m.tec1g.state.display.tms9918.stateSnapshot().registers[1];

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
  if (cols === 80) test(`at ${cols} columns: each graphics entry against VRAM under a claim, then release and warm boot give the text back`, () => {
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

}


// These run on the serial terminal, CON TTY, with the matrix keyboard there
// for a take.

// The ROM writes no word on the LCD (ABI 6.7): a failed CON VDP leaves row 3
// as it was, and INFO's HWBWRD stays 0.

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

test("the web host: a card with .DRV files is refused in its own words and left alone", () => {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("PICO.DRV", BAD);
  a.write("VDP.DRV", VDP_SVC);
  a.write("GLCD.DRV", GLCD_SVC);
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

test("the web host: a VDP.SVC in user 3 isn't A:'s (KE-154)", () => {
  const image = standardCard();
  volume(image, "A").write("VDP.SVC", VDP_SVC, { user: 3 });
  assert.match(cardProblem(image, "tms"), /no VDP\.SVC/, "user 3's file isn't the one the ROM loads");
  volume(image, "A").write("VDP.SVC", VDP_SVC);
  assert.equal(cardProblem(image, "tms"), null, "user 0's is");
});

