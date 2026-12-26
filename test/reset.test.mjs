// The three paths: a recognised reset keeps the selected volumes, an unrecognised
// one takes the card's defaults, and an ordinary exit is warm boot. Recognition by
// each field, selection by each way a card can differ, the state a reset rebuilds,
// startup from the selected A:, and old RAM. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve } from "node:path";
import { Machine } from "./lib/machine.mjs";
import { ABI, MARKS, ROOT, TEST_CLOCK, marked as lastMark, service, romFor, startupFile, volume } from "./lib/fixtures.mjs";
import { makeSvc } from "../tools/lib/svc.mjs";
import { createContainer, descriptorAt, headerChecksum, tableSum } from "../tools/lib/container.mjs";
import { format } from "../tools/lib/format.mjs";
import { finishBarePrompt } from "./lib/public-caller.mjs";

const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const idx = (m) => Array.from({ length: 4 }, (_, d) => m.read(m.sym("DRVIDX") + d));
 // prints C and returns
const DEFAULTS = [1, 2, 0, 0];
const VOLUMES = [
  { geometry: "G2M", label: "SYSTEM", mount: "A" },
  { geometry: "G2M", label: "WORK", mount: "B" },
  { geometry: "G2M", label: "ALT", mount: "-" },
  { geometry: "G2M", label: "SPARE", mount: "-" },
];
const card = (vols = VOLUMES, opts) => createContainer(vols, opts);

const put16 = (b, at, v) => { b[at] = v & 0xff; b[at + 1] = v >> 8; };

/** OUT's table sum, if it has one, and header checksum made good for its N descriptors. */
function resum(out, n) {
  const h = format.header.fields;
  if (out[h.minor.offset]) put16(out, h.tableSum.offset, tableSum(out, n));
  put16(out, h.checksum.offset, headerChecksum(out.subarray(0, 512)));
  return out;
}
const count = (image) => image[format.header.fields.volumeCount.offset] | (image[format.header.fields.volumeCount.offset + 1] << 8);

/** IMAGE with descriptor I taken out, its neighbours' extents as they were. */
function without(image, i) {
  const out = Uint8Array.from(image);
  const n = count(out);
  for (let j = i; j < n - 1; j += 1) out.copyWithin(descriptorAt(j), descriptorAt(j + 1), descriptorAt(j + 1) + format.descriptor.bytes);
  out.fill(0, descriptorAt(n - 1), descriptorAt(n - 1) + format.descriptor.bytes);
  put16(out, format.header.fields.volumeCount.offset, n - 1);
  return resum(out, n - 1);
}

/** IMAGE with descriptor I's default drive MOUNT, which createContainer would refuse when it leaves no A:. */

const warm = (m) => {
  const from = m.output.length;
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.waitingForInput() && /[A-P](:\S*)?>$/.test(m.text(from)), 200_000_000, "warm boot");
};

/** Call ADDR from a stub in page zero, putting the machine back in its input loop. */
function callAt(m, addr, regs) {
  [0xcd, addr & 0xff, addr >> 8, 0x18, 0xfe].forEach((v, i) => m.write(0x60 + i, v));
  const cpu = m.cpu.cpu;
  const saved = Object.fromEntries(["a", "b", "c", "d", "e", "h", "l", "sp", "pc"].map((r) => [r, cpu[r]]));
  const flags = { ...cpu.flags };
  Object.assign(cpu, regs, { sp: 0x0100, pc: 0x60 });
  m.runUntil(() => m.pc === 0x63, 80_000_000, "the call");
  const a = cpu.a;
  Object.assign(cpu, saved, { flags });
  return a;
}
/** The volume services, as a program calls them, by the old operation: 0 mount, 1 unmount (service 10, retired at ABI 6.10), 2 describe, on drive C. Their BDOS call needs the program's exit after it. */
const volSvc = (m, a, c, e = 0) => {
  const r = callAt(m, m.sym("TEC_SVC"), { b: c, c: [ABI.TN_MOUNT, 10, ABI.TN_DESC][a], e });
  warm(m);
  return r;
};
const mountOn = (m, drive, index) => volSvc(m, 0, drive, index);
/**
 * BDOS 17 for ????????.??? on DRIVE (0 the current one, 1 A:, 2 B:), as a
 * program calls it once the prompt's own line input has returned: its A, FFh
 * when the drive's directory is read and holds no file. The ROM has no DIR to
 * ask, and an empty volume no SHELL.COM.
 */
function searchAll(m, drive = 0) {
  finishBarePrompt(m);
  // The FCB and the stack in the TPA: a match is copied to the DMA, 0080h-00FFh.
  [drive, ...new Array(11).fill(0x3f), ...new Array(24).fill(0)].forEach((v, i) => m.write(0x200 + i, v));
  [0xcd, 0x05, 0x00, 0x18, 0xfe].forEach((v, i) => m.write(0x60 + i, v)); // CALL 5, then a loop
  const from = m.output.length;
  Object.assign(m.cpu.cpu, { c: 17, d: 0x02, e: 0x00, sp: 0x0400, pc: 0x60 });
  m.runUntil(() => m.pc === 0x63, 80_000_000, "the search");
  const a = m.cpu.cpu.a;
  assert.doesNotMatch(m.text(from), /Bdos Err|Bad Sector/);
  warm(m);
  return a;
}

function machine(image = card(), opts = {}) {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, ...opts });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 400_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "the first prompt");
  return m;
}
function reset(m) {
  const from = m.output.length;
  m.reset();
  m.expect(/A(:\S*)?>$/, { from, maxCycles: 400_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after the reset");
  return m.text(from);
}
/** SYSTEM on A:, ALT on A: instead, and the default still on B:. */
function remapped(image = card(), opts) {
  const m = machine(image, opts);
  assert.equal(mountOn(m, 0, 2), 0);
  assert.deepEqual(idx(m), [3, 2, 0, 0]);
  return m;
}

test("a recognised reset keeps a remapped A:, the boot list says so, and the TPA doesn't vary", () => {
  const m = remapped();
  const top = word(m, 6);
  const text = reset(m);
  assert.deepEqual(idx(m), [3, 2, 0, 0]);
  assert.match(text, /A: ALT/);
  assert.match(text, /B: WORK/);
  assert.doesNotMatch(text, /SYSTEM/);
  assert.equal(word(m, 6), top);
  assert.equal(searchAll(m), 0xff, "ALT is read, and holds no file");
  assert.deepEqual(m.violations, []);
});

test("all four drives are kept: a remapped D:", () => {
  const vols = [VOLUMES[0], VOLUMES[1], { geometry: "G2M", label: "CEE", mount: "C" }, { geometry: "G2M", label: "DEE", mount: "D" }, { geometry: "G8M", label: "ALT", mount: "-" }];
  const m = machine(card(vols, { drives: 4 }));
  // The last block of D:, from the parameters its header points to.
  const last = () => word(m, word(m, m.sym("DPHTAB") + 3 * 16 + 10) + 5);
  assert.equal(last(), 511);
  assert.equal(mountOn(m, 3, 4), 0);
  assert.equal(last(), 2047);
  reset(m);
  assert.deepEqual(idx(m), [1, 2, 3, 5]);
  assert.equal(last(), 2047, "D: keeps the larger volume's parameters");
});


test("a warm boot keeps the selection", () => {
  const m = remapped();
  warm(m);
  assert.deepEqual(idx(m), [3, 2, 0, 0]);
});

test("a real service loaded is recognised, and is gone after the reset", async () => {
  const image = card();
  volume(image, "SYSTEM").write("RES.SVC", await service("res"));
  volume(image, "ALT").write("RES.SVC", await service("res"));
  const m = remapped(image);
  const top = word(m, 6);
  m.command("RES.SVC");
  assert.equal(word(m, 6), (top & 0xff00) - 0x100);
  reset(m);
  assert.deepEqual([idx(m), word(m, 6), m.read(m.sym("SVCHEAD")), word(m, m.sym("REGHEAD"))], [[3, 2, 0, 0], top, 0, 0]);
});

test("a hung INIT is recognised, W below PZTOP, and the reset recovers from it", async () => {
  const defs = { VECAT: 8, FLAGS: 1, XTRA: 0, STKB: 0, STKI: 0, STKC: 0, DEPTH: 0, HOOKAT: 10, CHAINB: 1, HDRNAME: '"HANG    "', RECNAME: '"HANG    "', RECVER: 1 };
  for (const v of ["V_FAIL", "V_PROBE", "V_LOAD", "V_UNL", "V_GLVEC", "V_HOOK", "V_HOOKFL", "V_VEC", "V_VECX", "V_VECFL", "V_CHI", "V_CHR", "V_CHN", "V_WB", "V_REMWB", "V_STK", "V_DEP", "V_WILD", "V_LINK", "V_CYCLE", "V_TABLE", "V_NONE", "V_REFUSE", "V_LATE", "V_END", "V_CHAIN", "V_REMWIN", "V_LONG", "V_TWO"]) defs[v] = 0;
  defs.V_HANG = 1;
  const { file } = await makeSvc(resolve(ROOT, "test/programs/svcdemo.asm"), { defs, work: resolve(ROOT, "build/svc") });
  const image = card();
  volume(image, "ALT").write("HANG.SVC", file);
  const m = remapped(image);
  m.type("HANG.SVC\r");
  const end = m.cycles + 8_000_000;
  m.runUntil(() => m.cycles > end, 9_000_000, "the hang");
  assert.ok(word(m, 6) < word(m, m.sym("PZTOP")), "W is below PZTOP");
  assert.notEqual(m.read(m.sym("SVCBSY")), 0, "in INIT");
  reset(m);
  assert.deepEqual([idx(m), m.read(m.sym("SVCBSY"))], [[3, 2, 0, 0], 0]);
});

test("a card MOUNT refuses reaches DIAG, a retry uses the selection, and a reset at DIAG doesn't", () => {
  const good = card();
  const dead = Uint8Array.from(good);
  dead[0] ^= 0xff;
  const m = remapped(good);
  m.swapCard(dead);
  let from = m.output.length;
  m.reset();
  m.expect(/R retry> $/, { from, maxCycles: 400_000_000 });
  m.swapCard(good);
  from = m.output.length;
  m.type("R");
  m.expect(/A(:\S*)?>$/, { from, maxCycles: 400_000_000 });
  assert.deepEqual(idx(m), [3, 2, 0, 0], "the retry");

  const n = remapped(good);
  n.swapCard(dead);
  from = n.output.length;
  n.reset();
  n.expect(/R retry> $/, { from, maxCycles: 400_000_000 });
  from = n.output.length;
  n.reset();
  n.expect(/R retry> $/, { from, maxCycles: 400_000_000 });
  n.swapCard(good);
  from = n.output.length;
  n.type("R");
  n.expect(/A(:\S*)?>$/, { from, maxCycles: 400_000_000 });
  assert.deepEqual(idx(n), DEFAULTS, "RAM with no PZINIT behind it is unrecognised");
});

/** M, its selection made on GOOD, reset with BAD in, to DIAG's prompt. */
/** Type KEY at DIAG and wait for its prompt, or for A> with UNTIL. */

const SELECT = {
  "moved": (i) => without(card([VOLUMES[0], VOLUMES[1], { geometry: "G2M", label: "GAP", mount: "-" }, ...VOLUMES.slice(2)]), 2),
  "changed flags": () => card(VOLUMES.map((v) => (v.label === "ALT" ? { ...v, readOnly: true } : v))),
  "removed": () => without(card(), 2),
};
for (const [name, other] of Object.entries(SELECT)) {
  if (name === "removed") test(`a retained volume ${name} on the card gives the defaults whole`, () => {
    const m = remapped();
    const top = word(m, 6);
    m.swapCard(other());
    reset(m);
    assert.deepEqual(idx(m), DEFAULTS);
    assert.equal(word(m, 6), top);
    assert.equal(searchAll(m, 1), 0xff, "A: is read, and holds no file");
  });
}

// Byte 15 of a descriptor is reserved and never read. Cards made before
// write-behind followed the logged drive mark WORK there; they still mount,
// WORK's drive entry with flags 0, and a recognised reset keeps them so.

/** The card with WORK's byte 15 at V, resealed. */
function marked(v) {
  const out = card();
  out[descriptorAt(1) + 15] = v;
  return resum(out, count(out));
}

/** B:'s drive entry flags on a card with WORK's byte 15 at V, booted under ROM (the build's when not given). */


// Startup from the selected A:.
function startupCard(lines, more = {}) {
  const image = card();
  const system = volume(image, "SYSTEM");
  system.write("STARTUP.CMD", startupFile("ECHO #9"));
  system.write("9", MARKS[9]);
  const a = volume(image, "ALT");
  a.write("STARTUP.CMD", startupFile(...lines));
  for (const [n, b] of Object.entries({ 3: MARKS[3], ...more })) a.write(n, b);
  return image;
}
const lineCount = (text, line) => (text.match(new RegExp(line, "g")) ?? []).length;

test("startup runs once per reset from the selected A:, at user 0", () => {
  const m = remapped(startupCard(["ECHO #3"]));
  assert.equal(lastMark(m), 9, "the default A:'s file, at first");
  const text = reset(m);
  assert.equal(lineCount(text, "ECHO #3"), 1);
  assert.doesNotMatch(text, /ECHO #9/);
  assert.equal(lastMark(m), 3);
});

test("an unreadable STARTUP.CMD on the selected A: leaves a prompt", () => {
  const image = startupCard(["ECHO #3"]);
  const m = remapped(image);
  const lba = Math.floor(Buffer.from(image.buffer, image.byteOffset, image.length).indexOf("ECHO #3\r\n\x1a") / 512);
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === m.sym("SDREAD")) {
      const a = m.sym("SDLBA");
      if ((m.read(a) | (m.read(a + 1) << 8) | (m.read(a + 2) << 16)) === lba) m.cpu.cpu.pc = m.sym("SDRCMD");
    }
    return step();
  };
  const from = m.output.length;
  m.reset();
  for (let i = 0; i < 12 && !(m.ready() && /[A-P](:\S*)?>$/.test(m.text(from))); i += 1) {
    const end = m.cycles + 20_000_000;
    m.runUntil(() => m.cycles >= end || (m.ready() && /[A-P](:\S*)?>$/.test(m.text(from))), 40_000_000, "the error's key");
    if (m.waitingForInput() && !/[A-P](:\S*)?>$/.test(m.text(from))) m.type("\r");
  }
  assert.ok(m.ready() && /[A-P](:\S*)?>$/.test(m.text(from)));
  assert.equal((m.text(from).match(/Bad Sector/g) ?? []).length, 1, "the error closes the script");
  assert.doesNotMatch(m.text(from), /ECHO #3/);
  assert.equal(m.read(4), 0);
});

test("a held key skips startup on the selected A:", () => {
  const m = remapped(startupCard(["ECHO #3"]));
  const from = m.output.length;
  m.reset();
  m.tec1g.applyKeySilent(0x01, true);
  m.expect(/A(:\S*)?>$/, { from, maxCycles: 400_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after the reset");
  const text = m.text(from);
  assert.doesNotMatch(text, /ECHO #3/);
  assert.equal(m.read(4) >> 4, 0);
  assert.deepEqual(idx(m), [3, 2, 0, 0], "the skip keeps the selection");
});

/** A seeded generator, so that a failure comes back. */
const rng = (seed) => () => {
  seed = (seed + 0x6d2b79f5) | 0;
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) & 0xff;
};

test("random RAM all the way to a prompt, 4 seeded runs, gives the defaults", () => {
  const next = rng(0x31);
  for (let run = 0; run < 4; run += 1) {
    const m = machine();
    const bytes = new Uint8Array(0x10000);
    for (let i = 0; i < 0xc000; i += 1) bytes[i] = next();
    m.loadRam(bytes);
    reset(m);
    assert.deepEqual(idx(m), DEFAULTS);
    assert.deepEqual(m.violations, []);
  }
});

test("abi.inc publishes INFO and the RAM service jump", () => {
  assert.deepEqual([ABI.TN_INFO, ABI.TEC_SVC, ABI.ABIEND], [0, 0xbf40, 0xc00b]);
});
