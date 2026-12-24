// Cooperative integrity checks: ordinary OS entry progresses pending data;
// input, directory and recovery boundaries perform their required flush work.
// Updates already present in a block still coalesce. Byte integrity, write
// ordering and refusal retention are checked before traffic or timing limits.
// Emulator fault controls patch one guarded instruction span at a time.

import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ABI, PUT_COM, ROOT, abi5Declarations, asPinned, beforeLcdApi, boot, putBytes, romFor, standardCard, starterOn, volume, beforeLcdConsole } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";
import { BASEC, BOUNCE, RTL } from "./lib/basec.mjs";
import { check, pinned } from "./lib/inputs.mjs";
import { recoveryInput } from "./lib/public-caller.mjs";
import { BUF, DMA, FCB, FCB2, FCB3, MUTANTS, backlog, card, closed8, dirBlocks, flushRun, pat, rig, same, three } from "./lib/coalesce.mjs";

const sha = (b) => createHash("sha256").update(b).digest("hex");
const readText = (n) => readFileSync(resolve(ROOT, n), "utf8");
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);

// The shell's landing, measured on its own build: the ROM, the TPA, abi.inc,
// the census's BDOS deepest, BDOS 11 with nothing waiting and BDOS 11 after
// each of 32 records, in cycles from the stub.
// abi is the digest of abi.inc's declarations, its comment lines left out.
const LANDING = { used: 14769, tpa: 47273, abi: "7aed95f4062b414350385658a87760e175ffa2041f5576f4f0b27c12e16dba99", bdosDeepest: 32, bdos11: 3814, worst: 7_523_831 };
// Restated at ABI 5.6, as John decided on 2026-11-26, for the CCP's history,
// pager, CLS and prompt (15,878 used, TPA 47,238 and 46,790 at B7C6h before).
// ABI 6.5 (KD-485): the ROM's GLCD console's 209 bytes of the BIOS's state
// in place of the VDP's 96 take 114 from each card's TPA (47,088, 47,152 and
// B930h before). ABI 6.6 (KD-488): the ROM's LCD console's 82 bytes and 8
// more for the CCP's stack in place of the GLCD console's 209 give each card's
// TPA 119 (46,974, 47,038 and B8BEh before).
const INTEGRITY = { used: 16144, tpa: 47094, starter: 47158, entry: 0xb936 }; // ABI 6.3: 3 bytes to the LCD modes; the starter: four drives. LISTEN out gives each one byte (47,093 and 47,157 before)

// Qualified control's costs in this exact returned-input fixture: one empty
// status call, and 32 write/status pairs on each logged drive. The integrity
// ceiling for the file sums only its 128 writes and close.
// worstOnB is the sequential write-behind ROM's measurement (7,610,833
// before, 7,552,243 before the ABI 6.2 ROM with 2 MiB volumes). Measured in
// this fixture: 88dc56d 7,602,993 T, the build 7,599,409 T and its MNC mutant
// 7,605,361 T (+5,952 T, 0.078 %). The build's 3,584 T under 88dc56d are
// four changed paths. Each BDOS 11's entry finds one held pending line and
// skips HKWORK, where 88dc56d's HKONE wrote it: HKONE outside CWRITE 11,968
// -> 0 T, and HKWORK's own work, less HKCHECK's held-line test, 13,280 T
// fewer. CKEY then writes the line through CPOUT and CPFLSH: CKEY outside
// CWRITE 1,824 -> 21,248 T. HKDEL's marker rule adds 70 T to each of the 32
// writes: CWRITE 6,963,968 -> 6,966,208 T. Before HKCHECK's test (5c9071c)
// the build took 7,630,193 T, and with the test on the caller's stack
// (ff17c6f) 7,599,569 T. The cost is an exact cycle count, so B is held
// to 0.05 %, below MNC's.
// The faster card loops of revision 85 take B from 7,599,409 to 6,944,017 T
// and A to 6,947,369 T. MNC takes 6,949,969 T on B.
const QUALIFIED_COST = { bdos11: 3886, worstOnB: 6_944_017, worstOnA: 6_947_369 };
const COST = { emptyIncrease: 360, file16: 30_328_602 };
// Revision 51, BASEC 74da77f on ROM afeeecf7, including command input.
const STARTER_COST = { bounceB: 79_115_388, bounceA: 78_626_661 };

// --- Every landing keeps the version fields --------------------------------

// abi.inc's names before KD-483/KD-484 renamed the PICO the VDP, and the two
// trailing comments KD-485 restated, HWBGLCD's (the GLCD's console is the
// ROM's) and VDPVER's (the record is VDP.SVC's): with them put back, the
// declarations are the landing's to the byte (as mon3.test.mjs's KG58).
// ABI 6.6's display flags (KD-488) are taken back first (beforeLcdConsole).
const prePico = (t) => beforeLcdConsole(t)
  .replace(/\bVDP(REG|FIL|WR|RD|WVER|VER|WID|VRB|TPD|TPS|MNT)\b/g, "PICO$1").replace(/\bVDR(1\d\d)\b/g, "PIR$1").replace(/\bVDNT(\d\d)\b/g, "PINT$1")
  .replace("HWBVDP EQU $02  ; cold VDP probe", "HWBPICO EQU $02  ; cold PICO probe").replace("HWBCLM EQU $10   ; VDP claim held", "HWBCLM EQU $10   ; PICO claim held")
  .replace("HWBGLCD EQU $04  ; ROM GLCD console", "HWBGLCD EQU $04  ; GLCD installed").replace("PICOVER EQU 4    ; VDP.SVC's record", "PICOVER EQU 4    ; current ROM record");

test("AC12 version fields", () => {
  const inc = asPinned(prePico(readText("src/abi.inc")));
  const exrmv = inc.match(/\n; Execution record state bit 2[\s\S]*?\nEXRMV EQU 2\n/)[0];
  const page = inc.match(/\n; PAGE: E through the ROM's pager[\s\S]*?\nTNPRMPT EQU 20\n/)[0];
  assert.equal(sha(Buffer.from(abi5Declarations(beforeLcdApi(inc).replace(exrmv, "").replace(page, "").replace(/^; ASCII:[\s\S]*?\nTN_ASCII EQU 21\n\n/m, "").replace("TNCOUNT EQU 22", "TNCOUNT EQU 19")), "utf8")), LANDING.abi, "abi.inc's declarations as at TN_PARSE's landing (ABI 5.4), with EXRMV's block added at 5.5 and TN_PAGE's and TN_PRMPT's at 5.6");
  assert.match(inc, /^SVCFMT EQU 4$/m);
  assert.equal(ABI.TN_COUNT, 32);
  const { rom } = romFor();
  assert.deepEqual([...rom.subarray(3, 8)], [0x54, 0x4e, 0x41, 6, 12], "TNA 6.12 with the RAM entry");
  assert.match(readText("tools/build.mjs"), /^const VERSION = \{ major: 0, minor: 1 \};$/m);
});

// --- The ROM, RAM and TPA --------------------------------------------------

test("AC1 rom and tpa", () => {
  const census = JSON.parse(readText("build/tecos/census.json"));
  const { used, regions } = census.rom;
  // Key translation and the RAM entry (50), and ABI 6.1's character LCD
  // command, wait, byte and string services (63, 58a135c), and ABI 6.3's
  // LCD state, TN_LSAV and the recorded modes (160 net of compaction).
  const serviceAbiBytes = 50 + 63 + 160;
  assert.ok(used - serviceAbiBytes <= INTEGRITY.used, `${used} used, including ${serviceAbiBytes} for the service ABI, the previous integrity ceiling ${INTEGRITY.used}`);
  const gaps = regions.filter((r) => r.label === "free");
  assert.deepEqual(gaps.map((g) => g.end), [0x10000], "one contiguous free tail");
  const { symbols } = romFor();
  const at = symbols.get("CPEND");
  assert.equal(at, symbols.get("WSBASE") + 2, "CPEND is the third relocated cache byte");
  assert.equal(census.ram.tpa.bytes, INTEGRITY.tpa, "the shared recovery allocation");
  assert.equal(census.ram.tpa.card, "twoVolume", "the coalescing reference remains explicit");
  assert.equal(census.ram.cards.twoVolume.tpa, INTEGRITY.tpa);
  assert.equal(census.ram.cards.starter.tpa, INTEGRITY.starter, "the three-drive starter has its own figure");
  assert.equal(census.ram.cards.starter.entry, INTEGRITY.entry);
  const m = boot(standardCard());
  assert.equal(word(m, 6) - 0x100, INTEGRITY.tpa, "(0006h) on the card");
  console.log(`ROM ${used} used (+${used - LANDING.used}), ${16384 - used} free, TPA ${census.ram.tpa.bytes}, CPEND ${at.toString(16)}h`);
});

// --- The flush rule ---------------------------------------------------------

/** The card block that holds record R of the file at FCB in R's machine. */
function lbaOf(r, rec) {
  const start = [...dirBlocks(r.image)][0];
  return start + Math.floor((r.blockOf(rec) * 2048 + (rec & 15) * 128) / 512);
}

const NO_FLUSH = [
  ["nothing", () => {}],
  ["BDOS 2", (r) => r.bdos(2, 0x41)],
  ["BDOS 9", (r) => ([0x41, 0x24].forEach((v, i) => r.m.write(BUF + i, v)), r.bdos(9, BUF))],
  ["BDOS 12", (r) => r.bdos(12, 0)],
  ["BDOS 6 output", (r) => r.bdos(6, 0x41)],
  ["BDOS 20 of a file already open", (r) => r.bdos(20, FCB2)],
  ["a fourth record in the same block", (r) => (r.put(3), r.bdos(21))],
  ["the BIOS's CONST", (r) => r.bios(0x06)],
];
const CONSOLE = [
  ["BDOS 1", (r) => (r.m.enqueueInput("x"), r.bdos(1, 0, true))],
  ["BDOS 6 E=FFh", (r) => r.bdos(6, 0xff)],
  ["BDOS 10", (r) => (r.m.write(BUF, 20), r.m.enqueueInput("x\r"), r.bdos(10, BUF, true))],
  ["BDOS 11", (r) => r.bdos(11, 0)],
];
const CONIN = [["the BIOS's CONIN", (r) => (r.m.enqueueInput("x"), r.bios(0x09, true))]];
const DIRECTORY = [
  ["BDOS 15", (r) => (r.name("Q       DAT", FCB2), r.bdos(15, FCB2))],
  ["BDOS 17", (r) => (r.name("???????????", FCB2), r.bdos(17, FCB2))],
  ["BDOS 35", (r) => (r.name("ZZ      DAT", FCB2), r.bdos(35, FCB2))],
];
/** BDOS 16 of the file's FCB copied to FCB2 with S2's bit 7 set: nothing changed. */
const unmodified = (r) => {
  const s = Array.from({ length: 36 }, (_, i) => r.m.read(FCB + i));
  s[14] |= 0x80;
  s.forEach((v, i) => r.m.write(FCB2 + i, v));
  return r.bdos(16, FCB2);
};
const CLOSE = [
  ["BDOS 16", (r) => r.bdos(16), 2],
  ["BDOS 16 of an unmodified FCB", unmodified],
];
const VOLUMES = [
  ["BDOS 48", (r) => r.bdos(48, 0)],
  ["MOUNT C: ARCHIVE", (r) => r.svc(9, 2, 2)],
]; // service 10, UNMOUNT, is retired at ABI 6.10

/** Full-drain boundaries start with eight acknowledged blocks, not the single
 * latest update left by healthy ordinary-entry progress. */
function fullDrainCall([what, call], rom) {
  const r = backlog({ rom });
  const { before } = r;
  const next = before.round.slice(before.position).find(line => line !== 0xff) ?? before.queue[0];
  const entry = before.entries.find(e => e.line === next);
  assert.ok(entry, "the frozen round's next eligible line belongs to the retained queue");
  const first = r.attempts.length;
  r.backend.refusing = false;
  const result = call(r);
  const after = r.cacheState(), made = r.attempts.slice(first);
  assert.equal(result.a, what === "BDOS 1" || what === "the BIOS's CONIN" ? 0x78 : 0, `${what}: the functional result`);
  if (what === "BDOS 10") assert.deepEqual([r.m.read(BUF + 1), r.m.read(BUF + 2)], [1, 0x78], "the counted input is returned intact");
  if (what === "MOUNT C: ARCHIVE") assert.equal(r.m.read(r.m.sym("DRVIDX") + 2), 3);
  assert.deepEqual([after.depth, after.busy], [0, 0], "the public call returns to its outer caller");
  return { what, r, before, after, made, entry };
}

function checkFullDrain({ what, r, before, after, made, entry }) {
  assert.equal(after.queue.length, 0, `${what}: required drain completes all eight blocks`);
  assert.ok(after.dirty.every(v => !v));
  assert.deepEqual([after.any, after.pending], [0, 0]);
  assert.deepEqual(made.map(a => a.block), [entry.block, ...before.entries.filter(e => e.line !== entry.line).map(e => e.block)], "one ordinary entry attempt precedes the first-dirty full pass");
  assert.ok(made.every(a => a.accepted));
  for (const [block, expected] of r.expected) assert.deepEqual(r.image.slice(block * 512, (block + 1) * 512), expected, "all thirty-two acknowledged records are on the card");
}

const fullDrainRows = (rows, rom) => rows.forEach(row => checkFullDrain(fullDrainCall(row, rom)));

function checkMissingDrain(c) {
  const { r, before, after, made, entry } = c;
  assert.equal(after.queue.length, 7, "the omitted required drain leaves seven valid blocks");
  assert.deepEqual(made.map(a => a.block), [entry.block], "ordinary entry alone commits its actual next eligible line");
  assert.ok(made[0].accepted);
  assert.deepEqual(after.queue, before.queue.filter(line => line !== entry.line));
  assert.equal(after.dirty.filter(Boolean).length, 7, "there is no unqueued dirty block");
  assert.deepEqual(after.entries, before.entries.filter(e => e.line !== entry.line), "the exact intact complement of the entry commit remains queued");
  for (const e of after.entries) {
    assert.equal(e.dirty, 1);
    assert.deepEqual(e.payload, r.expected.get(e.block), "every omitted block remains intact in the queue");
  }
  for (const [block, expected] of r.expected) assert.deepEqual(r.image.slice(block * 512, (block + 1) * 512), block === entry.block ? expected : r.original.slice(block * 512, (block + 1) * 512));
  assert.throws(() => checkFullDrain(c), error => {
    assert.equal(error.code, "ERR_ASSERTION");
    assert.equal(error.message.split("\n")[0], `${c.what}: required drain completes all eight blocks`);
    assert.equal(error.actual, 7);
    assert.equal(error.expected, 0);
    return true;
  });
}

function pendingFrame(r, block, line) {
  const { m } = r;
  assert.equal(m.expand, undefined);
  assert.ok(m.classicBankIn);
  const cache = m.banks[0];
  assert.equal(cache.length, 0x4000);
  const tag = cache.slice(m.sym("CTAB") - 0x8000 + line * 4, m.sym("CTAB") - 0x8000 + (line + 1) * 4);
  const dirty = Array.from(cache.subarray(m.sym("CDIRTY") - 0x8000, m.sym("CDIRTY") - 0x8000 + m.sym("NLINES")));
  return {
    pending: r.pending(),
    depth: m.read(m.sym("HKDEP")), busy: m.read(m.sym("HKBUSY")),
    queue: Array.from({ length: m.read(m.sym("HKCNT")) }, (_, i) => m.read(m.sym("HKQ") + i)),
    block: [...tag].reduce((n, b, i) => n + b * 256 ** i, 0),
    payload: cache.slice(line * 512, (line + 1) * 512),
    dirty, card: r.image.slice(block * 512, (block + 1) * 512),
  };
}

function healthyProgress(rows) {
  for (const [what, call] of rows) {
    const r = three({ open: true });
    const block = lbaOf(r, 0), line = r.pending() - 1;
    assert.ok(line >= 0 && line < r.m.sym("NLINES"));
    const want = new Uint8Array(512);
    for (let k = 0; k < 3; k++) want.set(pat(k), k * 128);
    const old = new Uint8Array(512).fill(0xe5); // as formatted: ordinary entry passed over the pending block
    const before = pendingFrame(r, block, line);
    assert.equal(before.block, block);
    assert.deepEqual([before.pending, before.depth, before.busy], [line + 1, 0, 0]);
    assert.deepEqual(before.queue, [line]);
    assert.equal(before.dirty.filter(Boolean).length, 1);
    assert.equal(before.dirty[line], 1);
    assert.deepEqual(before.payload, want);
    assert.deepEqual(before.card, old);
    assert.equal(r.state(), "---", "earlier ordinary entries passed over the pending block");
    const w0 = r.t.writes.length;
    const result = call(r);
    const after = pendingFrame(r, block, line);
    assert.deepEqual(r.t.writes.slice(w0), [], "ordinary entry passes over the pending block");
    assert.deepEqual(after.card, old);
    const remains = true; // every row leaves the pending block held
    assert.deepEqual(after.queue, remains ? [line] : []);
    assert.equal(after.dirty.filter(Boolean).length, remains ? 1 : 0);
    assert.equal(after.pending, remains ? line + 1 : 0);
    assert.deepEqual([after.depth, after.busy], [0, 0]);
    if (what === "a fourth record in the same block") {
      want.set(pat(3), 384);
      assert.equal(result.a, 0);
      assert.deepEqual(after.payload, want, "the new fourth record is received after the entry commit");
      assert.equal(r.onCard(3), false, "that newly received update has had no later opportunity");
    }
    if (what === "BDOS 12") assert.equal(result.a, 0x22);
    if (what === "BDOS 20 of a file already open" || what === "the BIOS's CONST") assert.equal(result.a, 0);
  }
}

/** Refuse earlier opportunities, recover at the same instruction boundary in
 * positive and omitted-prerequisite images, and copy the first cut before
 * later directory scans can repair it. No continuation or API context is reset. */
function pendingBoundary([what, call], kind, rom, omitted = false) {
  const r = three({ open: true, rom });
  const block = lbaOf(r, 0), line = r.pending() - 1;
  assert.ok(line >= 0 && line < r.m.sym("NLINES"));
  const want = new Uint8Array(512);
  for (let k = 0; k < 3; k++) want.set(pat(k), k * 128);
  const old = new Uint8Array(512).fill(0xe5); // as formatted: ordinary entry passed over the pending block
  const before = pendingFrame(r, block, line);
  assert.deepEqual([before.block, before.pending, before.depth, before.busy], [block, line + 1, 0, 0]);
  assert.deepEqual(before.queue, [line]);
  assert.equal(before.dirty.filter(Boolean).length, 1);
  assert.equal(before.dirty[line], 1);
  assert.deepEqual(before.payload, want);
  assert.deepEqual(before.card, old);
  const start = r.m.sym(kind), release = start + (kind === "READDIR" ? 3 : 0), observe = release + 6;
  const callBytes = name => [0xcd, r.m.sym(name) & 255, r.m.sym(name) >> 8];
  const tail = omitted ? new Array(6).fill(0) : [...callBytes("CPOUT"), 0xc2, r.m.sym("BADSECT") & 255, r.m.sym("BADSECT") >> 8];
  const span = [...(kind === "READDIR" ? callBytes("HKPOINT") : []), ...tail];
  assert.deepEqual(Array.from({ length: span.length }, (_, i) => r.m.read(start + i)), span, "the complete common prerequisite span is bound to this image");
  const fault = r.refuse(), attempts = [];
  const commit = r.m.sd.commitWrite.bind(r.m.sd);
  r.m.sd.commitWrite = () => {
    const { start, buffer } = r.m.sd.writeState;
    const payload = Uint8Array.from(buffer), accepted = !fault.on;
    assert.equal(start / 512, block);
    assert.deepEqual(payload, want);
    attempts.push({ block, payload, accepted });
    commit();
    if (accepted) {
      assert.equal(r.m.sd.pendingResponse[0], 0x05);
      assert.deepEqual(r.image.slice(start, start + 512), want);
    }
  };
  let atRelease, cut;
  const step = r.m.step.bind(r.m);
  r.m.step = () => {
    if (!atRelease && r.m.pc === release) {
      atRelease = pendingFrame(r, block, line);
      assert.deepEqual([atRelease.depth, atRelease.busy, atRelease.pending], [1, 0, line + 1]);
      assert.deepEqual(atRelease.queue, [line]);
      assert.equal(atRelease.block, block);
      assert.equal(atRelease.dirty.filter(Boolean).length, 1);
      assert.deepEqual(atRelease.payload, want);
      assert.deepEqual(atRelease.card, old);
      assert.deepEqual(attempts, [], "ordinary entry and the safe point passed over the pending block");
      fault.on = false;
    }
    if (!cut && r.m.pc === observe) cut = { ...pendingFrame(r, block, line), attempts: attempts.slice() };
    return step();
  };
  const result = call(r);
  r.m.step = step;
  assert.ok(atRelease && cut, "the common release and first continuation are actually reached");
  assert.deepEqual([cut.depth, cut.busy], [1, 0], "the copied cut remains inside its original outer API");
  if (what === "BDOS 35") {
    assert.equal(result.a, 0xff, "function 35's defined completion value");
    assert.deepEqual(Array.from({ length: 3 }, (_, i) => r.m.read(FCB2 + 33 + i)), [0, 0, 0], "the missing ZZ file has zero computed random-record size");
  }
  else assert.ok(result.a >= 0 && result.a <= 3, `${what}: successful slot/no-write result`);
  return { what, r, before, atRelease, cut, block, line, want, old };
}

function checkPendingBoundary(c) {
  assert.equal(c.cut.pending, 0, `${c.what}: the pending block is committed before the first continuation`);
  assert.deepEqual(c.cut.queue, []);
  assert.ok(c.cut.dirty.every(v => !v));
  assert.equal(c.cut.block, c.block);
  assert.deepEqual(c.cut.payload, c.want);
  assert.deepEqual(c.cut.card, c.want);
  assert.deepEqual(c.cut.attempts.filter(a => a.accepted).map(a => a.block), [c.block]);
}

function checkOmittedPending(c) {
  assert.equal(c.cut.pending, c.line + 1);
  assert.deepEqual(c.cut.queue, [c.line]);
  assert.equal(c.cut.dirty.filter(Boolean).length, 1);
  assert.equal(c.cut.dirty[c.line], 1);
  assert.equal(c.cut.block, c.block);
  assert.deepEqual(c.cut.payload, c.want);
  assert.deepEqual(c.cut.card, c.old);
  assert.ok(c.cut.attempts.every(a => !a.accepted));
  assert.throws(() => checkPendingBoundary(c), error => {
    assert.equal(error.code, "ERR_ASSERTION");
    assert.equal(error.message.split("\n")[0], `${c.what}: the pending block is committed before the first continuation`);
    assert.equal(error.actual, c.line + 1);
    assert.equal(error.expected, 0);
    return true;
  });
}

/** These calls deliberately enter the private BIOS handler. They test the
 * pending-block protocol inside one logical operation, before any later
 * public entry can commit or repair its data. BYLINE marks the by-line
 * mutant, whose CPMOVE writes the pending block at records 1 and 2. */
function privateWrite(kind, rom, byline = false) {
  const image = card();
  for (const [drive, value] of [["A", 0x6b], ["B", 0x7d]]) {
    const v = volume(image, drive), off = v.g.dirBlocks * v.blockBytes;
    v.data.fill(value, off, drive === "A" ? v.data.length : off + 512);
  }
  const r = three({ open: true, image, rom });
  const block = lbaOf(r, 0), line = r.pending() - 1;
  assert.ok(line >= 0 && line < r.m.sym("NLINES"));
  const want = new Uint8Array(512);
  for (let k = 0; k < 3; k++) want.set(pat(k), k * 128);
  // As filled: ordinary entry passed over the pending block. The by-line
  // mutant's CPMOVE wrote it with records 0 and 1.
  const old = new Uint8Array(512).fill(0x6b);
  if (byline) { old.fill(0); old.set(want.subarray(0, 256)); }
  const before = pendingFrame(r, block, line);
  assert.deepEqual([before.block, before.pending, before.depth, before.busy], [block, line + 1, 0, 0]);
  assert.deepEqual(before.queue, [line]);
  assert.equal(before.dirty.filter(Boolean).length, 1);
  assert.equal(before.dirty[line], 1);
  assert.deepEqual(before.payload, want);
  assert.deepEqual(before.card, old);
  const aStart = [...dirBlocks(image)][0], relative = block - aStart;
  const key = [r.m.read(r.m.sym("BUFOK")), r.m.read(r.m.sym("BUFDRV")), word(r.m, r.m.sym("BUFBLK"))];
  assert.deepEqual(key, [2, 0, relative], "the actual no-pre-read key belongs to this A block");
  if (kind === "same") assert.notEqual(r.m.read(r.m.sym("CNEXT")), line, "the by-line fault must disagree with the real pending tag");
  const drive = kind === "other" ? "B" : "A", v = volume(image, drive);
  assert.equal(v.d.spt, 64); assert.equal(v.d.off, 0);
  const start = [...dirBlocks(image, drive)][0];
  const targetBlock = kind === "other" ? start + v.g.dirBlocks * v.blockBytes / 512 : block + (kind === "next" ? 1 : 0);
  const slot = kind === "same" ? 3 : 0, record = (targetBlock - start) * 4 + slot;
  if (kind === "next") assert.equal(Math.floor((targetBlock - start) * 512 / v.blockBytes), r.blockOf(0), "the next SD block is inside the already allocated file block");
  const targetOld = image.slice(targetBlock * 512, (targetBlock + 1) * 512);
  if (kind !== "same") assert.ok(targetOld.every(b => b === (kind === "next" ? 0x6b : 0x7d)));
  const targetWant = kind === "same" ? Uint8Array.from(want) : kind === "next" ? new Uint8Array(512) : Uint8Array.from(targetOld);
  const update = kind === "same" ? 3 : kind === "next" ? 4 : 9;
  targetWant.set(pat(update), slot * 128);
  r.put(update);
  const putWord = (name, value) => { r.m.write(r.m.sym(name), value & 255); r.m.write(r.m.sym(name) + 1, value >> 8); };
  r.m.write(r.m.sym("DSKCUR"), drive === "A" ? 0 : 1);
  putWord("DSKTRK", Math.floor(record / 64)); putWord("DSKSEC", record % 64); putWord("DSKDMA", DMA);
  const expectedMap = { drive: drive === "A" ? 0 : 1, track: Math.floor(record / 64), sector: record % 64, dma: DMA, offset: targetBlock - start, slot, absolute: targetBlock, preRead: kind === "next" ? 1 : 0 };
  const mapping = () => ({ drive: r.m.read(r.m.sym("DSKCUR")), track: word(r.m, r.m.sym("DSKTRK")), sector: word(r.m, r.m.sym("DSKSEC")), dma: word(r.m, r.m.sym("DSKDMA")), offset: word(r.m, r.m.sym("BLKOFF")), slot: r.m.read(r.m.sym("BLKSLOT")), absolute: word(r.m, r.m.sym("SDLBA")) + word(r.m, r.m.sym("SDLBA") + 2) * 65536, preRead: r.m.cpu.cpu.c });
  const made = [], maps = [];
  const commit = r.m.sd.commitWrite.bind(r.m.sd);
  r.m.sd.commitWrite = () => {
    const { start, buffer } = r.m.sd.writeState;
    const payload = Uint8Array.from(buffer);
    assert.equal(start / 512, block);
    assert.deepEqual(payload, want, "only already received data is committed before the private boundary");
    commit();
    assert.equal(r.m.sd.pendingResponse[0], 0x05);
    assert.deepEqual(image.slice(start, start + 512), want);
    made.push({ block, payload });
  };
  const step = r.m.step.bind(r.m), w0 = r.t.writes.length, rd0 = r.t.reads.length;
  r.m.step = () => {
    assert.notEqual(r.m.pc, r.m.sym("HKENTER"), "this test must not silently become an outer API call");
    if (r.m.pc === r.m.sym("BWGET") || r.m.pc === r.m.sym("CWRBH")) {
      assert.deepEqual([r.m.read(r.m.sym("HKDEP")), r.m.read(r.m.sym("HKBUSY"))], [0, 0]);
      const observed = mapping();
      assert.deepEqual(observed, expectedMap, "writeback must preserve the independently staged mapping and pre-read choice");
      maps.push({ pc: r.m.pc, ...observed });
    }
    return step();
  };
  const entry = r.m.sym("BWRITE");
  const result = r.stub([0x0e, 0, 0xcd, entry & 255, entry >> 8]);
  r.m.step = step;
  assert.equal(result.a, 0);
  assert.equal(r.m.cpu.cpu.sp, 0x3000);
  assert.deepEqual(maps.map(x => x.pc), [r.m.sym("BWGET"), r.m.sym("CWRBH")]);
  assert.deepEqual(r.t.writes.slice(w0), made.map(a => a.block));
  assert.deepEqual(r.t.reads.slice(rd0), kind === "other" ? [targetBlock] : [], "only the other drive needs its own neighbour pre-read");
  const oldAfter = pendingFrame(r, block, line);
  const cache = r.m.banks[0];
  const matches = Array.from({ length: r.m.sym("NLINES") }, (_, i) => i).filter(i => [0, 1, 2, 3].reduce((n, k) => n + cache[r.m.sym("CTAB") - 0x8000 + i * 4 + k] * 256 ** k, 0) === targetBlock);
  assert.equal(matches.length, 1);
  const targetLine = matches[0], target = pendingFrame(r, targetBlock, targetLine);
  assert.deepEqual(target.payload, targetWant);
  assert.equal(target.dirty[targetLine], 1);
  return { kind, r, block, line, want, old, before, made, oldAfter, targetBlock, targetLine, target, targetOld, targetWant };
}

function checkPrivateWrite(c) {
  assert.equal(c.made.length, c.kind === "same" ? 0 : 1, `${c.kind}: the private pending prerequisite's write count`);
  assert.deepEqual(c.oldAfter.card, c.kind === "same" ? c.old : c.want);
  assert.deepEqual(c.target.queue, [c.targetLine]);
  assert.equal(c.target.dirty.filter(Boolean).length, 1);
  assert.equal(c.target.pending, c.kind === "other" ? 0 : c.targetLine + 1);
  assert.deepEqual(c.target.card, c.targetOld, "the new received update has no later public opportunity");
}

function checkPrivateOmission(c) {
  assert.equal(c.made.length, 0);
  assert.deepEqual(c.oldAfter.card, c.old);
  assert.deepEqual(c.oldAfter.payload, c.want);
  assert.equal(c.oldAfter.dirty[c.line], 1);
  assert.deepEqual(c.target.queue, [c.line, c.targetLine]);
  assert.equal(c.target.dirty.filter(Boolean).length, 2);
  assert.deepEqual(c.target.card, c.targetOld);
  assert.throws(() => checkPrivateWrite(c), error => {
    assert.equal(error.code, "ERR_ASSERTION");
    assert.equal(error.message.split("\n")[0], `${c.kind}: the private pending prerequisite's write count`);
    assert.equal(error.actual, 0); assert.equal(error.expected, 1);
    return true;
  });
}

function closePublication(rom) {
  const r = three({ open: true, rom }), w0 = r.t.writes.length;
  const file = volume(r.image, "A").find("P.DAT");
  assert.equal(file.records, 0, "the setup has a real unpublished extent");
  assert.equal(file.entries.length, 1);
  const offset = file.entries[0].index * 32;
  const directoryBlock = [...dirBlocks(r.image)][0] + Math.floor(offset / 512);
  const directoryWant = r.image.slice(directoryBlock * 512, (directoryBlock + 1) * 512);
  directoryWant.set(Array.from({ length: 20 }, (_, i) => r.m.read(FCB + 12 + i)), offset % 512 + 12);
  assert.equal(r.state(), "---");
  const result = r.bdos(16);
  assert.ok(result.a >= 0 && result.a <= 3);
  return { r, made: r.t.writes.slice(w0), published: volume(r.image, "A").find("P.DAT").records, directoryBlock, directoryWant, want: Uint8Array.from([0, 1, 2].flatMap(k => [...pat(k)])) };
}

function checkPublication(c) {
  assert.equal(c.published, 3, "the successful close publishes all three records");
  assert.equal(c.made.length, 2);
  assert.equal(c.made[0], lbaOf(c.r, 0));
  assert.ok(dirBlocks(c.r.image).has(c.made[1]));
  assert.equal(c.r.pending(), 0);
  assert.deepEqual(c.r.image.slice(c.directoryBlock * 512, (c.directoryBlock + 1) * 512), c.directoryWant, "the pre-close FCB changes only its own extent fields, preserving all neighbouring entries");
  assert.deepEqual(volume(c.r.image, "A").read("P.DAT"), c.want);
  assert.deepEqual(volume(c.r.image, "A").verify(), []);
}

test("AC2 healthy ordinary and selected opportunities", () => healthyProgress(NO_FLUSH));
test("AC2 console reads flush", () => fullDrainRows(CONSOLE));
test("AC2 bios conin flushes", () => fullDrainRows(CONIN));
test("AC2 directory requests preserve the pending-block prerequisite", () => {
  for (const row of DIRECTORY) checkPendingBoundary(pendingBoundary(row, "READDIR"));
});
test("AC2 close preserves publication and the unmodified pending-block prerequisite", () => {
  checkPublication(closePublication());
  checkPendingBoundary(pendingBoundary(CLOSE[1], "FNCLSE"));
});
test("AC2 private same-block merge and next-block prerequisite", () => {
  for (const kind of ["same", "next"]) checkPrivateWrite(privateWrite(kind));
});
test("AC2 private other-drive prerequisite preserves its neighbours", () => checkPrivateWrite(privateWrite("other")));
test("AC2 function 48 and mount", () => fullDrainRows(VOLUMES));

/** After three records, a warm boot started by GO: the card and its writes when it enters the CCP. */
function warmRow(go) {
  const r = three({ open: true });
  const entry = r.m.sym("CCPENT");
  const w0 = r.t.writes.length;
  let seen = null;
  const step = r.m.step.bind(r.m);
  r.m.step = () => {
    if (seen === null && r.m.pc === entry) seen = { state: r.state(), writes: r.t.writes.length - w0 };
    return step();
  };
  r.warm(() => go(r));
  return seen;
}
const program = (r, code) => {
  [...code].forEach((v, i) => r.m.write(0x3000 + i, v));
  Object.assign(r.m.cpu.cpu, { sp: 0x3000, pc: 0x3000 });
};

test("AC2 warm boot", () => {
  const rows = {
    // ^C typed while A prints is kept, then ends the function 10 line that follows.
    "^C": (r) => {
      r.m.write(0x2000, 20);
      program(r, [0x0e, 2, 0x1e, 0x41, 0xcd, 5, 0, 0x0e, 10, 0x11, 0x00, 0x20, 0xcd, 5, 0, 0x18, 0xfe]);
      r.m.enqueueInput("\x03");
    },
    "JP 0000h": (r) => program(r, [0xc3, 0, 0]),
    "BDOS 0": (r) => program(r, [0x0e, 0, 0xcd, 5, 0]),
    "function 47": (r) => {
      [..."CON"].forEach((c, i) => r.m.write(0x2100 + i, c.charCodeAt(0)));
      r.m.write(0x2103, 0);
      program(r, [0x0e, 26, 0x11, 0x00, 0x21, 0xcd, 5, 0, 0x0e, 47, 0xcd, 5, 0]);
    },
  };
  for (const [what, go] of Object.entries(rows)) assert.deepEqual(warmRow(go), { state: "CCC", writes: 1 }, `${what}: the block on the card as the CCP starts`);
});

test("AC2 directory last", () => {
  const r = three({ open: true });
  const w0 = r.t.writes.length;
  assert.notEqual(r.bdos(16).a, 0xff, "closed");
  const made = r.t.writes.slice(w0);
  assert.equal(made.length, 2, "the close: the block, then the directory");
  assert.equal(made[0], lbaOf(r, 0), "the data block first");
  assert.ok(dirBlocks(r.image).has(made[1]), "then a directory block");
  assert.equal(r.pending(), 0, "nothing pending after the close");
});

test("AC2 mutant: FNSTAT without its call leaves seven blocks after ordinary entry", () => {
  const c = fullDrainCall(CONSOLE[3], MUTANTS.fnstat());
  checkMissingDrain(c);
});
test("AC2 mutant: READDIR without its prerequisite leaves the block pending at the first cut", () => {
  const mut = MUTANTS.readdir();
  for (const row of DIRECTORY) {
    const c = pendingBoundary(row, "READDIR", mut, true);
    checkOmittedPending(c);
  }
});
test("AC2 mutant: FNCLSE without its prerequisite leaves the block pending at the unmodified close", () => {
  const c = pendingBoundary(CLOSE[1], "FNCLSE", MUTANTS.fnclse(), true);
  checkOmittedPending(c);
});
test("AC2 mutant: BCONIN without its call leaves seven blocks after ordinary entry", () => {
  const c = fullDrainCall(CONIN[0], MUTANTS.bconin());
  checkMissingDrain(c);
});
test("AC2 mutant: omitted CPMOVE leaves acknowledged data across private block boundaries", () => {
  const mut = MUTANTS.cpmove();
  for (const kind of ["next", "other"]) {
    const c = privateWrite(kind, mut);
    checkPrivateOmission(c);
  }
});
test("AC2 mutant: coalesced type 1 leaves successful-close metadata unpublished", () => {
  const c = closePublication(MUTANTS.type1());
  assert.equal(c.published, 0);
  assert.deepEqual(c.made, [lbaOf(c.r, 0)]);
  assert.equal(c.r.state(), "CCC", "the data was committed, but its directory was not");
  const line = c.r.pending() - 1;
  assert.ok(line >= 0 && line < c.r.m.sym("NLINES"));
  const cache = c.r.m.banks[0];
  const block = [0, 1, 2, 3].reduce((n, k) => n + cache[c.r.m.sym("CTAB") - 0x8000 + line * 4 + k] * 256 ** k, 0);
  assert.ok(dirBlocks(c.r.image).has(block));
  const pending = pendingFrame(c.r, block, line);
  assert.equal(block, c.directoryBlock);
  assert.deepEqual(pending.payload, c.directoryWant, "the complete pending directory matches independently predicted extent fields and original neighbours");
  assert.deepEqual(pending.queue, [line]);
  assert.equal(pending.dirty.filter(Boolean).length, 1);
  assert.equal(pending.dirty[line], 1);
  const overlay = Uint8Array.from(c.r.image);
  overlay.set(pending.payload, block * 512);
  assert.equal(volume(overlay, "A").find("P.DAT").records, 3);
  assert.deepEqual(volume(overlay, "A").read("P.DAT"), c.want, "the observed pending metadata describes the independently known complete file");
  assert.deepEqual(volume(overlay, "A").verify(), []);
  assert.throws(() => checkPublication(c), error => {
    assert.equal(error.code, "ERR_ASSERTION");
    assert.equal(error.message.split("\n")[0], "the successful close publishes all three records");
    assert.equal(error.actual, 0); assert.equal(error.expected, 3);
    return true;
  });
});

// --- Progressing acknowledged updates --------------------------------------

const knownRecords = count => Uint8Array.from(Array.from({ length: count }, (_, k) => [...pat(k)]).flat());

/** Check the actual accepted block payload against updates acknowledged before
 * this call, then check that publication follows all acknowledged data. */
function acknowledgedWrites(r, drive = "A") {
  const model = new Map(), commits = [], directories = dirBlocks(r.image, drive);
  let closing = false;
  const commit = r.m.sd.commitWrite.bind(r.m.sd);
  r.m.sd.commitWrite = () => {
    const { start, buffer } = r.m.sd.writeState;
    const block = start / 512, payload = Uint8Array.from(buffer);
    if (!directories.has(block)) {
      assert.ok(model.has(block), "data commits belong to an acknowledged block");
      assert.deepEqual(payload, model.get(block), "a commit includes all previously acknowledged updates");
    } else if (closing) {
      for (const [tag, want] of model) assert.deepEqual(r.image.slice(tag * 512, (tag + 1) * 512), want, "acknowledged data precedes directory publication");
    }
    commit();
    assert.equal(r.m.sd.pendingResponse[0], 0x05);
    assert.deepEqual(r.image.slice(start, start + 512), payload);
    commits.push(block);
  };
  return { commits, model, close: () => { closing = true; }, acknowledge: rec => {
    const fs = volume(r.image, drive), at = Math.floor(rec / (fs.blockBytes / 128));
    assert.ok(at < fs.pointers);
    const block = fs.wide ? word(r.m, FCB + 16 + 2 * at) : r.m.read(FCB + 16 + at);
    assert.ok(block >= fs.g.dirBlocks && block <= fs.d.dsm);
    const absolute = [...directories][0] + Math.floor((block * fs.blockBytes + rec % (fs.blockBytes / 128) * 128) / 512);
    if (!model.has(absolute)) model.set(absolute, new Uint8Array(512));
    model.get(absolute).set(pat(rec), (rec & 3) * 128);
  } };
}

/** The 16 KiB file: 128 writes and close, excluding make and readback. */
function file16(rom) {
  const r = rig({ rom }), observed = acknowledgedWrites(r), mark = r.m.output.length;
  r.name("S16     DAT");
  assert.ok(r.bdos(22).a <= 3);
  r.bdos(26, DMA);
  const [w0, rd0] = [r.t.writes.length, r.t.reads.length];
  let cycles = 0;
  for (let k = 0; k < 128; k++) {
    r.put(k);
    const result = r.bdos(21);
    assert.equal(result.a, 0);
    assert.equal(r.m.read(FCB + 32), k + 1);
    cycles += result.cycles;
    observed.acknowledge(k);
  }
  assert.equal(volume(r.image, "A").find("S16.DAT").records, 0, "unclosed file metadata is not published early");
  observed.close();
  const closed = r.bdos(16); assert.ok(closed.a <= 3); cycles += closed.cycles;
  const writes = r.t.writes.slice(w0), reads = r.t.reads.slice(rd0);
  const data = new Set(observed.model.keys()), want = knownRecords(128), fs = volume(r.image, "A"), dir = dirBlocks(r.image);
  assert.equal(data.size, 32);
  assert.deepEqual(fs.read("S16.DAT"), want, "all 16 KiB reach the card before traffic is assessed");
  assert.deepEqual(fs.verify(), []);
  assert.deepEqual(r.t.writes, observed.commits, "each SDWRITE has one accepted backend commit");
  assert.ok(reads.every(block => dir.has(block)), "no data preread during writes or close");
  r.name("S16     DAT", FCB2); assert.ok(r.bdos(15, FCB2).a <= 3);
  const back = [];
  for (let k = 0; k < 128; k++) {
    assert.equal(r.bdos(20, FCB2).a, 0);
    for (let i = 0; i < 128; i++) back.push(r.m.read(DMA + i));
  }
  assert.deepEqual(Uint8Array.from(back), want, "the complete file reads through the cache");
  assert.equal(r.m.text(mark), "");
  const beforeReset = sha(r.image); r.reset();
  assert.deepEqual(volume(r.image, "A").read("S16.DAT"), want);
  assert.deepEqual(volume(r.image, "A").verify(), []); assert.equal(sha(r.image), beforeReset);
  return { cycles, writes, data, dir };
}

function checkFile16(rom) {
  const f = file16(rom);
  assert.equal(f.writes.length, 33, "32 data commits, one for each block, and the directory after make");
  assert.deepEqual(new Set(f.writes.slice(0, -1)), f.data);
  for (const block of f.data) assert.equal(f.writes.filter(b => b === block).length, 1, "each block reaches the card once, with all four records");
  assert.ok(f.dir.has(f.writes.at(-1)), "the directory is last");
  return f;
}

test("AC3 16 KiB file", () => checkFile16());
test("AC3 mutant: by-line pending comparison unnecessarily commits a private same-block merge", () => {
  const c = privateWrite("same", MUTANTS.byline(), true);
  assert.equal(c.made.length, 1);
  assert.deepEqual(c.oldAfter.card, c.want);
  assert.deepEqual(c.target.queue, [c.line]);
  assert.equal(c.target.dirty.filter(Boolean).length, 1);
  assert.equal(c.target.pending, c.line + 1);
  assert.throws(() => checkPrivateWrite(c), error => {
    assert.equal(error.code, "ERR_ASSERTION");
    assert.equal(error.message.split("\n")[0], "same: the private pending prerequisite's write count");
    assert.equal(error.actual, 1); assert.equal(error.expected, 0);
    return true;
  });
});
/**
 * Logged on B:, records 0 to 4 written to A:, the card refusing the write
 * that moves on to the next block, then the retry once it takes writes, and
 * BDOS 11: whether these first five records are on the card at that later
 * input boundary. Ordinary entries and input can repair an earlier omitted
 * private prerequisite; the separate private-boundary controls observe it
 * before that repair. This reading does not compare complete FCB outcomes.
 */
function atKeyWait(rom) {
  const r = three({ rom, budget: BOUND });
  const f = r.refuse();
  r.put(3);
  r.bdos(21);
  r.put(4);
  r.bdos(21); // the build refuses it: FFh
  f.on = false;
  r.bdos(21); // the retry, or a further write if the earlier one succeeded
  r.bdos(11, 0);
  return r.state(5);
}

test("AC3 later public input repairs the private CPMOVE omission", { timeout: 300_000 }, () => {
  assert.equal(atKeyWait(), "CCCCC", "the build: every record on the card at the key wait");
  assert.equal(atKeyWait(MUTANTS.cpmove()), "CCCCC", "later ordinary entry and input recover queued data; the private-boundary negative is checked separately");
});

// The starter card's commands, as the Viewer runs them: the VDP at 40
// columns and the matrix keyboard.
const PINS = [BASEC, RTL, BOUNCE, pinned("TAS.COM")];
// A prompt, with or without the shell's volume label.
const PROMPT = /\r\n\d*[A-P](:\S*)?>$/;
const CARD_SKIP = PINS.some((p) => p.skip);
let starter;
const starterCard = () => {
  if (!starter) {
    execFileSync(process.execPath, ["tools/media.mjs"], { cwd: ROOT, stdio: "ignore" });
    // BOUNCE.BAS, BASEC and its runtime are on the BASIC volume: on A:, as CD A:BASIC leaves it.
    starter = starterOn("BASIC", new Uint8Array(readFileSync(resolve(ROOT, "dist/starter.img"))));
  }
  return new Uint8Array(starter);
};
const traces = new Map();
/**
 * COMMAND on the starter card, logged on LOGGED, B: unless given.
 * Time the complete matrix-typed command through its next prompt, recording
 * each card write's owning BDOS call and every acknowledged write return.
 * Known output and accepted publication are checked before cost or traffic.
 * A PUT command's card has PUT.COM on A: too, which the starter card does not.
 */
function onStarter(command, { logged = "B" } = {}) {
  PINS.forEach(check);
  const key = `${logged} ${command}`;
  if (traces.has(key)) return traces.get(key);
  const image = starterCard(), put = /^put /i.test(command);
  if (put) volume(image, "A").write("PUT.COM", PUT_COM);
  // The VDP's console at 40 columns, as these ceilings were measured: with no
  // GLCD the card's VDP.SVC line makes CRT the console. (With the ROM's GLCD
  // console the same command takes some 7,500,000 T more, the GLCD's drawing.)
  const m = boot(image, { tms: true, matrix: true, width: 40, glcd: false });
  assert.equal(m.read(m.sym("CONMOD")), 1, "CRT:, VDP.SVC's");
  if (logged !== "A") {
    m.mark = m.output.length;
    m.enqueueInput(`${logged}:\r`, "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && m.ready() && PROMPT.test(m.text(m.mark))), 400_000_000, `${logged}:`);
  }
  const [entry, retword, sdw, lba] = [m.sym("BENTRY"), m.sym("RETWORD"), m.sym("SDWRITE"), m.sym("SDLBA")];
  const leave = m.symbols.get("HKLEAVE"), prefix = leave === undefined ? [] : [0xcd, leave & 255, leave >> 8];
  const returning = [...prefix, 0x7d, 0x44, 0xed, 0x7b, m.sym("OLDSP") & 255, m.sym("OLDSP") >> 8, 0xc9];
  assert.deepEqual(Array.from({ length: returning.length }, (_, i) => m.read(retword + i)), returning, "the complete measured return span belongs to this ROM");
  const back = retword + returning.length - 1;
  const t = { writes: [], fn: [], fcb: [], renames: [], w21: [], commits: [], writeEntries: 0 };
  const dir = dirBlocks(image), fileName = put ? "X.COM" : "BOUNCE.COM";
  let on = false, call = null;
  const step = m.step.bind(m);
  m.step = () => {
    const pc = m.pc;
    if (on) {
      if (pc === entry && m.cpu.cpu.c === 21) {
        t.writeEntries++;
        assert.equal(call, null, "an independent write entry is not hidden inside an unfinished call");
      }
      if (pc === entry && !call) {
        const de = (m.cpu.cpu.d << 8) | m.cpu.cpu.e;
        const name = (o) => String.fromCharCode(...Array.from({ length: 11 }, (_, i) => m.read(de + o + i) & 0x7f));
        call = { fn: m.cpu.cpu.c, t0: m.cycles, name: name(1) };
        if (call.fn === 23) t.renames.push({ from: name(1), to: name(17), at: t.writes.length });
      }
      else if (pc === back && call) {
        if (call.fn === 21) { assert.equal(m.cpu.cpu.a, 0); t.w21.push(m.cycles - call.t0); }
        call = null;
      }
      if (pc === sdw) {
        t.writes.push(word(m, lba) + word(m, lba + 2) * 0x10000);
        t.fn.push(call?.fn ?? -1);
        t.fcb.push(call?.name ?? null);
      }
    }
    return step();
  };
  const commit = m.sd.commitWrite.bind(m.sd);
  m.sd.commitWrite = () => {
    const { start, buffer } = m.sd.writeState, payload = Uint8Array.from(buffer);
    commit();
    if (!on) return;
    assert.equal(m.sd.pendingResponse[0], 0x05);
    assert.deepEqual(image.slice(start, start + 512), payload);
    const fs = volume(image, "A"); assert.deepEqual(fs.verify(), []);
    const published = fs.find(fileName) ? fs.read(fileName) : new Uint8Array();
    t.commits.push({ block: start / 512, payload, published });
  };
  const mark = m.output.length, t0 = m.cycles;
  on = true;
  m.enqueueInput(`${command}\r`, "matrix");
  m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && m.ready() && PROMPT.test(m.text(mark))), 4_000_000_000, command);
  on = false;
  const cycles = m.cycles - t0, text = m.text(mark), fs = volume(image, "A"), file = fs.read(fileName);
  assert.deepEqual(fs.verify(), []);
  assert.deepEqual(t.writes, t.commits.map(c => c.block), "every SDWRITE has one accepted complete backend commit");
  assert.ok(t.writeEntries > 0); assert.equal(t.w21.length, t.writeEntries);
  const mean = t.w21.reduce((a, b) => a + b, 0) / t.w21.length; assert.ok(Number.isFinite(mean));
  if (put) {
    assert.equal(file.length, 4096); assert.deepEqual(file, putBytes(16), "all sixteen pages hold PUT's known bytes");
  } else {
    assert.match(text, /COM written\r\n/); assert.equal(file.length, 14080);
    // BOUNCE.BAS from BAZ 3fd4237, its font through ROM 17.
    assert.equal(sha(file), "003e4b875508e77054f43a470570f3435f775e39f7f5391109eda9eef245590e", "the complete pinned compiler result");
  }
  for (const c of t.commits) {
    assert.ok(c.published.length <= file.length);
    assert.deepEqual(c.published, file.slice(0, c.published.length), "every published prefix contains independently known output bytes");
  }
  assert.ok(t.commits.some(c => c.published.length === file.length), "a real commit publishes the complete output");
  console.log(JSON.stringify({ scope: "new-pin starter command measurement", command, logged,
    romSHA256: sha(Uint8Array.from({ length: 0x4000 }, (_, i) => m.read(0xc000 + i))),
    compilerSHA256: sha(readFileSync(PINS[0].path)), runtimeSHA256: sha(readFileSync(PINS[1].path)),
    fileName, fileBytes: file.length, fileSHA256: sha(file), fileBase64: Buffer.from(file).toString("base64"),
    cycles, meanF21: mean, matchedF21: t.w21.length, writeEntries: t.writeEntries, w21: t.w21,
    directoryBlocks: [...dir], writes: t.writes.map((block, i) => ({ block, fn: t.fn[i] })),
    commits: t.commits.map(c => ({ block: c.block, payloadBase64: Buffer.from(c.payload).toString("base64"), publishedBytes: c.published.length, publishedSHA256: sha(c.published) })), text }));
  const out = { ...t, cycles, text, dir, mean };
  traces.set(key, out);
  return out;
}

function checkBounceWrites(b, logged = "B") {
  const data = b.writes.map((block, i) => [block, b.fn[i]]).filter(([block]) => !b.dir.has(block));
  const times = data.reduce((n, [block]) => n.set(block, (n.get(block) ?? 0) + 1), new Map());
  // The independently hash-checked 14,080-byte COM has 110 CP/M records:
  // 27 complete 512-byte blocks and a final block of two. Logged on B:,
  // A:'s final block is the pending block when BASEC closes its unmodified
  // source between those two records, and that close writes it, so it
  // reaches the card twice. Logged on A:, that close leaves the held line.
  const twice = logged === "A" ? 0 : 1;
  assert.equal(times.size, 28);
  assert.deepEqual([...times.values()].sort((a,b)=>a-b), [...Array(28 - twice).fill(1), ...Array(twice).fill(2)],
    "each block reaches the card once, the final block twice logged on B:");
  // On a 2 MiB volume one directory entry holds the file, which now stays
  // within one 16 KiB logical extent, so the directory is committed three times.
  assert.equal(data.length, 28 + twice); assert.equal(b.writes.length - data.length, 3);
  if (twice) {
    // The twice-written block is the output's final block, written first by
    // BASEC's close of its source with record 108, then with records 108 and
    // 109 at the output's close.
    const file = b.commits.find((c) => c.published.length === 14080).published;
    const at = [...b.writes.keys()].filter((i) => times.get(b.writes[i]) === 2);
    assert.equal(at.length, 2);
    const [first, second] = at.map((i) => ({ fn: b.fn[i], fcb: b.fcb[i], payload: b.commits[i].payload }));
    assert.deepEqual([first.fn, first.fcb], [16, "BOUNCE  BAS"], "the first write is the source's close");
    // BASEC closes its output under a temporary name and then renames it.
    const output = b.renames.find((n) => n.to === "BOUNCE  COM");
    assert.ok(output && output.at > at[1], "the output is renamed BOUNCE.COM after its close");
    assert.deepEqual([second.fn, second.fcb], [16, output.from], "the second write is the output's close");
    assert.ok(at[1] > at[0]);
    assert.deepEqual(first.payload.subarray(0, 128), file.subarray(108 * 128, 109 * 128));
    assert.deepEqual(second.payload.subarray(0, 256), file.subarray(108 * 128), "the output's final two records");
  }
  assert.ok(b.writes.length <= 168, `${b.writes.length} BOUNCE card writes`);
}

function checkPutWrites(s) {
  const data = s.writes.filter(block => !s.dir.has(block)), times = new Map();
  for (const block of data) times.set(block, (times.get(block) ?? 0) + 1);
  assert.equal(times.size, 8); assert.ok([...times.values()].every(n => n === 1));
  assert.equal(data.length, 8); assert.equal(s.writes.length - data.length, 2);
  assert.ok(s.writes.length <= 34, `${s.writes.length} PUT card writes`);
}

test("AC3 bounce writes", { skip: CARD_SKIP, timeout: 900_000 }, () => {
  const b = onStarter("basec a:bounce"); checkBounceWrites(b);
  console.log(`BASEC BOUNCE: ${b.writes.length} card writes`);
});

test("AC3 put", { skip: CARD_SKIP, timeout: 300_000 }, () => {
  const s = onStarter("put 16 a:x.com"); checkPutWrites(s);
  console.log(`PUT 16 X.COM: ${s.writes.length} card writes, ${s.cycles} cycles`);
});

/** Compare the complete physical allocation, including bytes past logical EOF.
 * Existing unwritten records retain the card's nonzero formatting pattern. */
function bdos40New(rom, seed = 0xe5) {
  const image = card(), initial = volume(image, "A");
  initial.data.fill(seed, initial.g.dirBlocks * initial.blockBytes);
  const preboot = Uint8Array.from(image), r = closed8({ rom, image }), fs = volume(image, "A"), start = [...dirBlocks(image)][0];
  assert.equal(fs.blockBytes, 2048); assert.deepEqual(fs.read("F.DAT"), knownRecords(8));
  const before = Uint8Array.from(image), originalFile = fs.find("F.DAT"), used = fs.usedBlocks();
  assert.equal(originalFile.entries.length, 1);
  const oldBlock = word(r.m, FCB + 16), oldAt = (start + oldBlock * 4) * 512;
  const oldRaw = before.slice(oldAt, oldAt + 2048);
  assert.deepEqual(oldRaw.slice(0, 1024), knownRecords(8));
  assert.deepEqual(oldRaw.slice(1024), preboot.slice(oldAt + 1024, oldAt + 2048));
  assert.ok(oldRaw.slice(1024).every(v => v === seed));
  const rawWant = new Uint8Array(2048); rawWant.set(pat(40), 1024); rawWant.set(pat(41), 1152);
  const fileWant = new Uint8Array(42 * 128); fileWant.set(oldRaw); fileWant.set(rawWant.slice(0, 1280), 32 * 128);
  const w0 = r.t.writes.length, mark = r.m.output.length;
  r.put(40); r.setR(40); const a = r.bdos(40).a; assert.equal(a, 0);
  const first = r.t.writes.length - w0, block = word(r.m, FCB + 20);
  assert.ok(block >= fs.g.dirBlocks && block <= fs.d.dsm && !used.has(block));
  assert.equal(word(r.m, FCB + 16), oldBlock); assert.equal(word(r.m, FCB + 18), 0);
  const absolute = (start + block * 4) * 512;
  assert.deepEqual(before.slice(absolute, absolute + 2048), preboot.slice(absolute, absolute + 2048));
  assert.ok(before.slice(absolute, absolute + 2048).every(v => v === seed));
  r.put(41); r.setR(41); assert.equal(r.bdos(40).a, 0); assert.equal(word(r.m, FCB + 20), block);
  const second = r.t.writes.length - w0 - first;
  const index = originalFile.entries[0].index, directory = start + Math.floor(index * 32 / 512);
  const dirWant = before.slice(directory * 512, (directory + 1) * 512);
  dirWant.set(Array.from({ length: 20 }, (_, i) => r.m.read(FCB + 12 + i)), index * 32 % 512 + 12);
  const close = r.bdos(16).a; assert.ok(close <= 3);
  const atClose = r.t.writes.length - w0 - first - second, file = fs.read("F.DAT"), raw = image.slice(absolute, absolute + 2048);
  assert.deepEqual(file, fileWant); assert.deepEqual(raw, rawWant);
  const expectedImage = Uint8Array.from(before); expectedImage.set(rawWant, absolute); expectedImage.set(dirWant, directory * 512);
  assert.deepEqual(image, expectedImage, "all old allocation, directory neighbours and other card bytes are preserved");
  assert.deepEqual(fs.verify(), []); assert.equal(r.m.text(mark), "");
  const beforeReset = sha(image); r.reset();
  assert.deepEqual(volume(image, "A").read("F.DAT"), fileWant);
  assert.deepEqual(image.slice(absolute, absolute + 2048), rawWant); assert.equal(sha(image), beforeReset);
  return { a, first, second, close, atClose, records: file.length / 128,
    written: same(file.slice(40 * 128, 41 * 128), pat(40)) && same(file.slice(41 * 128), pat(41)),
    zeros: raw.slice(1280).every(v => v === 0), verify: volume(image, "A").verify() };
}

test("AC3 bdos 40", () => {
  for (const seed of [0xe5, 0x6b]) assert.deepEqual(bdos40New(undefined, seed), { a: 0, first: 4, second: 0, close: 0, atClose: 2, records: 42, written: true, zeros: true, verify: [] });
});
test("AC3 mutant: BWGET without CPMOVE makes no card write at BDOS 40 before the close", () => {
  assert.equal(bdos40New(MUTANTS.cpmove()).first, 0);
});

// --- The directory at every cut ---------------------------------------------

/**
 * On A: with its free blocks filled with 6Bh: F.DAT of 40 records by BDOS
 * 21 and closed, records 1, 20 and 39 rewritten in place by BDOS 34, record
 * 60 at a new block by BDOS 40, and the close. At each card write the image
 * verifies and no entry names a record not yet written. Records 40 to 47 lie
 * in a block the file had but never wrote there, as on any CP/M disk, and
 * are not checked.
 */
function cuts(rom) {
  const image = card();
  const v = volume(image, "A");
  v.data.fill(0x6b, v.g.dirBlocks * v.blockBytes);
  const allowed = new Map();
  const allow = (k, p) => (allowed.get(k) ?? allowed.set(k, []).get(k)).push(p);
  const zero = new Uint8Array(128);
  let n = 0;
  const problems = [];
  const check = (img) => {
    n += 1;
    const a = volume(img, "A");
    problems.push(...a.verify().map((p) => `cut ${n}: ${p}`));
    const f = a.find("F.DAT");
    if (!f) return;
    const d = a.read("F.DAT");
    for (let k = 0; k < f.records; k += 1) {
      if (allowed.has(k) && !allowed.get(k).some((p) => same(d.subarray(k * 128, k * 128 + 128), p))) problems.push(`cut ${n}: record ${k} named, not written`);
    }
  };
  const r = rig({ rom, image });
  r.m.sd.onWrite = check;
  const step = (fn, k, salt = 0) => {
    allow(k, pat(k, salt));
    r.put(k, salt);
    fn();
  };
  r.name("F       DAT");
  r.bdos(22);
  r.bdos(26, DMA);
  for (let k = 0; k < 40; k += 1) step(() => r.bdos(21), k);
  r.bdos(16);
  r.name("F       DAT");
  r.bdos(15);
  for (const k of [1, 20, 39]) step(() => (r.setR(k), r.bdos(34)), k, 50);
  for (let k = 48; k < 64; k += 1) allow(k, zero);
  step(() => (r.setR(60), r.bdos(40)), 60);
  r.bdos(16);
  return { cuts: n, problems };
}

test("AC4 directory last at every cut", () => {
  const c = cuts();
  assert.deepEqual(c.problems, []);
  assert.equal(c.cuts, 20, "every one of the 20 accepted card writes is checked");
});
test("AC4 directory prerequisites and later input repair the CPMOVE omission", { timeout: 300_000 }, () => {
  assert.deepEqual(cuts(MUTANTS.cpmove()).problems, [], "the close's flush-first write keeps the directory last even so");
  assert.equal(atKeyWait(MUTANTS.cpmove()), "CCCCC", "the later input has repaired the omitted private boundary, not demonstrated the old loss fault");
});
test("AC4 mutants: FNCLSE and READDIR without their calls still keep the directory last, every directory write passing CPMOVE", () => {
  for (const m of [MUTANTS.fnclse(), MUTANTS.readdir()]) assert.deepEqual(cuts(m).problems, []);
});

/** A real private next-block request is refused before its data is accepted.
 * This failure path never reaches CWRBH and leaves the original FCB untouched. */
function refusedPrivateMove(rom) {
  const r = three({ open: true, rom });
  const block = lbaOf(r, 0), line = r.pending() - 1;
  assert.ok(line >= 0 && line < r.m.sym("NLINES"));
  const want = new Uint8Array(512);
  for (let k = 0; k < 3; k++) want.set(pat(k), k * 128);
  const old = new Uint8Array(512).fill(0xe5); // as formatted: ordinary entry passed over the pending block
  const before = pendingFrame(r, block, line);
  assert.deepEqual([before.block, before.pending, before.depth, before.busy], [block, line + 1, 0, 0]);
  assert.deepEqual(before.queue, [line]);
  assert.equal(before.dirty.filter(Boolean).length, 1);
  assert.equal(before.dirty[line], 1);
  assert.deepEqual(before.payload, want); assert.deepEqual(before.card, old);
  const original = Uint8Array.from(r.image), fcb = Array.from({ length: 36 }, (_, i) => r.m.read(FCB + i));
  const start = [...dirBlocks(r.image)][0], target = block + 1;
  const record = (target - start) * 4;
  const putWord = (name, value) => { r.m.write(r.m.sym(name), value & 255); r.m.write(r.m.sym(name) + 1, value >> 8); };
  r.put(4); r.m.write(r.m.sym("DSKCUR"), 0);
  putWord("DSKTRK", Math.floor(record / 64)); putWord("DSKSEC", record % 64); putWord("DSKDMA", DMA);
  r.refuse();
  const attempts = [], commit = r.m.sd.commitWrite.bind(r.m.sd);
  r.m.sd.commitWrite = () => {
    const { start, buffer } = r.m.sd.writeState;
    assert.equal(start / 512, block);
    assert.deepEqual(Uint8Array.from(buffer), want);
    attempts.push(block);
    commit();
    assert.equal(r.m.sd.pendingResponse[0], 0x0d);
  };
  const step = r.m.step.bind(r.m);
  let mapped = 0;
  r.m.step = () => {
    assert.notEqual(r.m.pc, r.m.sym("HKENTER"));
    assert.notEqual(r.m.pc, r.m.sym("CWRBH"), "a refused pending prerequisite cannot accept the new record");
    if (r.m.pc === r.m.sym("BWGET")) {
      mapped++;
      assert.deepEqual([r.m.read(r.m.sym("DSKCUR")), word(r.m, r.m.sym("BLKOFF")), r.m.read(r.m.sym("BLKSLOT")), word(r.m, r.m.sym("SDLBA")) + word(r.m, r.m.sym("SDLBA") + 2) * 65536], [0, target - start, 0, target]);
    }
    return step();
  };
  const entry = r.m.sym("BWRITE");
  const result = r.stub([0x0e, 0, 0xcd, entry & 255, entry >> 8]);
  r.m.step = step;
  assert.equal(result.a, 1);
  assert.equal(r.m.cpu.cpu.sp, 0x3000);
  assert.equal(mapped, 1); assert.deepEqual(attempts, [block]);
  assert.deepEqual(r.image, original);
  assert.deepEqual(Array.from({ length: 36 }, (_, i) => r.m.read(FCB + i)), fcb);
  const after = pendingFrame(r, block, line);
  assert.deepEqual([after.block, after.depth, after.busy], [block, 0, 0]);
  assert.deepEqual(after.queue, [line]);
  assert.equal(after.dirty.filter(Boolean).length, 1); assert.equal(after.dirty[line], 1);
  assert.deepEqual(after.payload, want); assert.deepEqual(after.card, old);
  return { r, line, after };
}

/** Acknowledged data must retain cache ownership after refused maintenance.
 * The functional result is checked independently, including the refusal
 * function48's own pass meets in the discard mutation. */
function refusedPending(what, call, expectedReturn, rom) {
  const r = three({ open: true, rom });
  const block = lbaOf(r, 0), line = r.pending() - 1;
  assert.ok(line >= 0 && line < r.m.sym("NLINES"));
  const want = new Uint8Array(512);
  for (let k = 0; k < 3; k++) want.set(pat(k), k * 128);
  const old = new Uint8Array(512).fill(0xe5); // as formatted: ordinary entry passed over the pending block
  const before = pendingFrame(r, block, line);
  assert.deepEqual([before.block, before.pending, before.depth, before.busy], [block, line + 1, 0, 0]);
  assert.deepEqual(before.queue, [line]);
  assert.equal(before.dirty.filter(Boolean).length, 1); assert.equal(before.dirty[line], 1);
  assert.deepEqual(before.payload, want); assert.deepEqual(before.card, old);
  const original = Uint8Array.from(r.image), fault = r.refuse(), attempts = [];
  const commit = r.m.sd.commitWrite.bind(r.m.sd);
  r.m.sd.commitWrite = () => {
    const { start, buffer } = r.m.sd.writeState;
    assert.equal(start / 512, block);
    assert.deepEqual(Uint8Array.from(buffer), want);
    attempts.push(block);
    commit();
    assert.equal(r.m.sd.pendingResponse[0], 0x0d);
  };
  const result = call(r);
  r.m.sd.commitWrite = commit;
  assert.equal(result.a, expectedReturn, `${what}: its actual functional result`);
  assert.ok(attempts.length > 0, "real backend refusals were reached");
  assert.deepEqual(r.image, original);
  const after = pendingFrame(r, block, line);
  assert.deepEqual([after.depth, after.busy], [0, 0]);
  assert.deepEqual(after.card, old);
  return { what, r, fault, line, block, want, old, before, after };
}

function checkRetainedPending(c) {
  assert.deepEqual(c.after.queue, [c.line], `${c.what}: acknowledged data retains cache ownership`);
  assert.equal(c.after.pending, c.line + 1);
  assert.equal(c.after.block, c.block);
  assert.equal(c.after.dirty.filter(Boolean).length, 1); assert.equal(c.after.dirty[c.line], 1);
  assert.deepEqual(c.after.payload, c.want);
}

// --- Failures and a card changed ---------------------------------------------

// Each machine here may run at most this many cycles, so that a hang fails.
const BOUND = 1_500_000_000;
const named = (r) => volume(r.image, "A").find("P.DAT")?.records ?? -1;

function movesOn(rom) {
  const r = three({ rom, budget: BOUND });
  const f = r.refuse();
  r.put(3);
  assert.equal(r.bdos(21).a, 0, "record 3, in the pending block: 0");
  assert.equal(r.m.read(FCB + 32), 4);
  r.put(4);
  const fail = r.bdos(21);
  assert.deepEqual([fail.a, fail.h], [0xff, 1], "record 4, the next block: FFh, H = 1");
  assert.equal(r.m.read(FCB + 32), 4, "the FCB on record 4");
  f.on = false;
  assert.equal(r.bdos(21).a, 0, "the retry once the card takes writes");
  assert.equal(r.bdos(16).a, 0);
  assert.equal(r.state(5), "CCCCC", "every record on the card after the close");
}

test("AC5 failed flush as writing moves on", { timeout: 300_000 }, () => movesOn());
test("AC5 mutant: early CPEND clear loses the marker of a refused private prerequisite", { timeout: 300_000 }, () => {
  const checkMarker = c => assert.equal(c.after.pending, c.line + 1, "a refused private write retains its pending marker");
  checkMarker(refusedPrivateMove());
  const c = refusedPrivateMove(MUTANTS.cpendearly());
  assert.equal(c.after.pending, 0, "the independent dirty queue still retains data, but its pending marker was cleared");
  assert.throws(() => checkMarker(c), error => {
    assert.equal(error.code, "ERR_ASSERTION");
    assert.equal(error.message.split("\n")[0], "a refused private write retains its pending marker");
    assert.equal(error.actual, 0); assert.equal(error.expected, c.line + 1);
    return true;
  });
});

function keepsBlock(rom) {
  const drvtab = (r) => Array.from({ length: 32 }, (_, i) => r.m.read(r.m.sym("DRVTAB") + i));
  for (const [what, call, a] of [
    ["BDOS 48", (r) => r.bdos(48, 0), 0xff],
    ["MOUNT C: ARCHIVE", (r) => r.svc(9, 2, 2), ABI.TN_EBAD],
  ]) {
    const r = three({ rom, budget: BOUND });
    const drives = drvtab(r);
    const f = r.refuse();
    assert.equal(call(r).a, a, `${what}: refused`);
    assert.deepEqual(drvtab(r), drives, `${what}: the drives as they were`);
    const c = r.bdos(16);
    assert.deepEqual([c.a, c.h], [0xff, 1], `${what}: the close fails while the card refuses`);
    assert.equal(named(r), 0, `${what}: the card's directory names no record`);
    f.on = false;
    assert.equal(r.bdos(16).a, 0, `${what}: the close once the card takes writes`);
    assert.equal(named(r), 3, `${what}: three records named`);
    assert.equal(r.state(), "CCC", `${what}: all three on the card`);
  }
}

test("AC5 function 48 and mount keep the block", { timeout: 300_000 }, () => keepsBlock());
test("AC5 CFLALL alias retains failures; actual discard fault loses acknowledged ownership", { timeout: 300_000 }, () => {
  keepsBlock(MUTANTS.cflall());
  checkRetainedPending(refusedPending("BDOS 48", r => r.bdos(48, 0), 0xff));
  // Ordinary entry passed over the pending block, so function 48's own pass
  // meets the refusal and reports it, though the mutant drops the line.
  const c = refusedPending("BDOS 48", r => r.bdos(48, 0), 0xff, MUTANTS.dropFailed());
  assert.deepEqual(c.after.queue, []);
  assert.equal(c.after.pending, 0); assert.ok(c.after.dirty.every(v => !v));
  assert.equal(c.after.block, 0xffffffff, "the tag was invalidated, not its physical payload erased");
  assert.deepEqual(c.after.payload, c.want);
  assert.throws(() => checkRetainedPending(c), error => {
    assert.equal(error.code, "ERR_ASSERTION");
    assert.equal(error.message.split("\n")[0], "BDOS 48: acknowledged data retains cache ownership");
    assert.deepEqual(error.actual, []); assert.deepEqual(error.expected, [c.line]);
    return true;
  });
});

test("AC5 console read keeps the block", { timeout: 300_000 }, () => {
  for (const [what, read, a] of [
    ["BDOS 1", (r) => (r.m.enqueueInput("x"), r.bdos(1, 0, true)), 0x78],
    ["the BIOS's CONIN", (r) => (r.m.enqueueInput("x"), r.bios(0x09, true)), 0x78],
    ["BDOS 11", (r) => r.bdos(11, 0), 0],
  ]) {
    const c = refusedPending(what, read, a);
    checkRetainedPending(c);
    c.fault.on = false;
    const closed = c.r.bdos(16);
    assert.ok(closed.a >= 0 && closed.a <= 3, `${what}: the healthy close succeeds`);
    assert.deepEqual(volume(c.r.image, "A").read("P.DAT"), c.want.slice(0, 384));
    assert.deepEqual(volume(c.r.image, "A").verify(), []);
    assert.equal(c.r.pending(), 0);
  }
});

test("AC5 card changed retains pending ownership until explicit reset", { timeout: 300_000 }, () => {
  for (const [what, other] of [["another card", () => card()], ["the same card", img => img]]) {
    const r = three({ budget: BOUND }), block = lbaOf(r, 0), line = r.pending() - 1;
    assert.ok(line >= 0 && line < r.m.sym("NLINES"));
    const want = new Uint8Array(512);
    for (let k = 0; k < 3; k++) want.set(pat(k), k * 128);
    const before = pendingFrame(r, block, line);
    assert.deepEqual(before.payload, want);
    assert.deepEqual(before.queue, [line]);
    assert.equal(before.block, block); assert.equal(before.dirty[line], 1);
    assert.equal(before.dirty.filter(Boolean).length, 1);
    let initializations = 0, accepted = 0;
    const dispatch = { warm: 0, diskReset: 0 };
    const step = r.m.step.bind(r.m);
    r.m.step = () => {
      if (r.m.pc === r.m.sym("SDINIT")) initializations++;
      if (r.m.pc === r.m.sym("WBOOTR")) dispatch.warm++;
      if (r.m.pc === r.m.sym("FNRESET")) dispatch.diskReset++;
      return step();
    };
    r.m.sd = null;
    assert.equal(r.bdos(11, 0).a, 0, `${what}: status still returns with the card absent`);
    const img = other(r.image), copy = Uint8Array.from(img);
    r.m.swapCard(img);
    assert.equal(r.m.sd.ready, false, "insertion does not initialize the controller");
    const commit = r.m.sd.commitWrite.bind(r.m.sd);
    r.m.sd.commitWrite = () => {
      commit();
      if (r.m.sd.pendingResponse[0] === 0x05) accepted++;
    };
    r.m.enqueueInput("x");
    assert.equal(r.bdos(1, 0, true).a, 0x78, `${what}: input returns its owned key`);
    for (let n = 0; n < 2; n++) {
      const closed = r.bdos(16);
      assert.deepEqual([closed.a, closed.h], [0xff, 1]);
    }
    const output = r.warm();
    assert.match(output, /Write pending/);
    assert.match(output, /Disk reset failed\r\nEnter retries/);
    assert.doesNotMatch(output, /Write lost/);
    assert.ok(recoveryInput(r.m), "this is the actual retry console, not normal command dispatch");
    const retained = pendingFrame(r, block, line);
    assert.deepEqual([retained.depth, retained.busy, retained.pending], [1, 0, line + 1]);
    assert.deepEqual(retained.queue, before.queue); assert.deepEqual(retained.dirty, before.dirty);
    assert.equal(retained.block, block); assert.deepEqual(retained.payload, want);
    assert.equal(initializations, 0); assert.equal(accepted, 0);
    assert.deepEqual(img, copy, "no cached payload is replayed onto the inserted card");
    const attempts = r.t.writes.length, idleDispatch = { ...dispatch }, until = r.m.cycles + 1_000_000;
    r.m.runUntil(() => r.m.cycles >= until, 1_100_000, "passive recovery wait without an acknowledgement");
    r.m.runUntil(() => recoveryInput(r.m), 1_000_000, "the same recovery input owner");
    assert.equal(r.t.writes.length, attempts, "waiting does not automatically retry");
    assert.deepEqual(dispatch, idleDispatch, "waiting does not dispatch another warm boot or disk reset");
    assert.equal(initializations, 0); assert.equal(accepted, 0);
    const idle = pendingFrame(r, block, line);
    assert.deepEqual([idle.pending, idle.block, idle.queue, idle.dirty, idle.payload], [retained.pending, retained.block, retained.queue, retained.dirty, retained.payload]);
    assert.deepEqual(img, copy);
    r.reset();
    assert.ok(initializations > 0, "the explicit reset now initializes the card");
    const cold = pendingFrame(r, block, line);
    assert.deepEqual(cold.queue, []); assert.ok(cold.dirty.every(v => !v));
    assert.deepEqual([cold.pending, cold.depth, cold.busy], [0, 1, 0]);
    assert.equal(r.m.lineBuf, r.m.sym("CMDBUF"));
    assert.deepEqual(img, copy, "the reset boot reads without replaying discarded ownership");
    assert.deepEqual(volume(img, "A").verify(), []);
  }
});

// --- Reset with a block pending -----------------------------------------------

/** Record 1 of a closed eight-record file rewritten by FN (34 or 40), BDOS 11 then if FLUSH, then reset: old or new on the card. */
function inPlace(fn, flush, rom) {
  const r = closed8({ rom });
  r.put(1, 99);
  r.setR(1);
  assert.equal(r.bdos(fn).a, 0);
  if (flush) r.bdos(11, 0);
  r.reset();
  const rec = volume(r.image, "A").read("F.DAT").subarray(128, 256);
  return same(rec, pat(1, 99)) ? "new" : same(rec, pat(1)) ? "old" : "other";
}

test("AC6 reset discards the latest pending update and unclosed metadata", () => {
  assert.equal(inPlace(34, false), "old", "BDOS 34 in place, then reset");
  const r = three(), block = lbaOf(r, 0), line = r.pending() - 1;
  assert.ok(line >= 0 && line < r.m.sym("NLINES"));
  // No record reached the card: ordinary entry passed over the pending block.
  const expected = new Uint8Array(512).fill(0xe5);
  const before = pendingFrame(r, block, line);
  const pending = new Uint8Array(512);
  for (let k = 0; k < 3; k++) pending.set(pat(k), k * 128);
  assert.deepEqual(before.card, expected); assert.deepEqual(before.payload, pending);
  assert.deepEqual(before.queue, [line]); assert.equal(before.dirty[line], 1);
  r.reset();
  const after = pendingFrame(r, block, line);
  assert.deepEqual(after.card, expected, "use the captured absolute block, never the reset FCB map");
  assert.deepEqual(after.queue, []); assert.ok(after.dirty.every(v => !v));
  assert.equal(after.pending, 0);
  assert.equal(named(r), 0, "the unclosed new extent still names no records");
  assert.deepEqual(volume(r.image, "A").verify(), []);
});

test("AC6 reset after a console read", () => {
  assert.equal(inPlace(34, true), "new");
});
test("AC6 omitted FNSTAT drain leaves seven acknowledged blocks exposed to reset", () => {
  const c = fullDrainCall(CONSOLE[3], MUTANTS.fnstat());
  checkMissingDrain(c);
  const beforeReset = Uint8Array.from(c.r.image);
  c.r.reset();
  assert.deepEqual(c.r.image, beforeReset, "reset does not flush the discarded dirty queue");
  for (const [block, expected] of c.r.expected) assert.deepEqual(c.r.image.slice(block * 512, (block + 1) * 512), block === c.entry.block ? expected : c.r.original.slice(block * 512, (block + 1) * 512), "only the real entry-committed block survived");
  const after = c.r.cacheState();
  assert.deepEqual(after.queue, []); assert.ok(after.dirty.every(v => !v));
  assert.equal(after.pending, 0);
  assert.equal(named(c.r), 0, "raw record durability does not publish the unclosed file");
  assert.deepEqual(volume(c.r.image, "A").verify(), []);
});

test("AC6 bdos 40", () => {
  assert.equal(inPlace(40, false), "old", "BDOS 40 in place, then reset");
  assert.equal(inPlace(40, true), "new", "with BDOS 11 before the reset");
  const r = closed8();
  r.put(40);
  r.setR(40);
  r.bdos(40);
  r.reset();
  assert.equal(volume(r.image, "A").find("F.DAT").records, 8, "a new block, then reset: the file's eight records");
  assert.deepEqual(volume(r.image, "A").verify(), []);
});

// --- Speed --------------------------------------------------------------------

// Historical whole-command comparison from the shell's landing.
// Current starter ceilings are checked after the known-output proof.
const BOUNCE_BASE = 103_285_677;

test("AC7 bounce speed", { skip: CARD_SKIP, timeout: 900_000 }, () => {
  const b = onStarter("basec a:bounce");
  assert.ok(b.cycles <= STARTER_COST.bounceB, `${b.cycles} T, ${(b.cycles / 4e6).toFixed(2)} s at 4 MHz`);
  assert.ok(b.mean <= 80_000, `BDOS 21: ${Math.round(b.mean)} T each, of ${b.w21.length}`);
  console.log(`BASEC BOUNCE: ${b.cycles} T, ${((100 * b.cycles) / BOUNCE_BASE).toFixed(2)} % of the historical shell landing; ${b.w21.length} matched BDOS 21 calls, ${Math.round(b.mean)} T each`);
});

// The starter's same compiler and PUT workflows, logged on A:BASIC.
test("S2-11 starter workloads logged on A:", { skip: CARD_SKIP, timeout: 900_000 }, (t) => {
  const b = onStarter("basec bounce", { logged: "A" }); checkBounceWrites(b, "A");
  assert.ok(b.cycles <= STARTER_COST.bounceA, `BASEC BOUNCE: ${b.cycles} T`);
  const s = onStarter("put 16 x.com", { logged: "A" }); checkPutWrites(s);
  t.diagnostic(JSON.stringify({ bounce: { seconds: +(b.cycles / 4e6).toFixed(2), writes: b.writes.length }, put16: { seconds: +(s.cycles / 4e6).toFixed(2), writes: s.writes.length } }));
});

test("AC7 file speed", () => {
  const f = checkFile16();
  assert.ok(f.cycles <= COST.file16, `${f.cycles} T`);
  console.log(`16 KiB file: ${f.cycles} T, ${f.writes.length} card writes`);
});

function consoleCost(rom, logged = "B") {
  const r = rig({ rom, logged }), before = sha(r.image), mark = r.m.output.length;
  const result = r.bdos(11, 0);
  assert.equal(result.a, 0); assert.equal(r.m.cpu.cpu.sp, 0x3000);
  assert.deepEqual(r.t.writes, []); assert.deepEqual(r.t.reads, []);
  assert.equal(sha(r.image), before); assert.equal(r.m.text(mark), "");
  return result.cycles;
}

function checkConsoleCost(t) {
  assert.ok(t - QUALIFIED_COST.bdos11 <= COST.emptyIncrease, `empty status cost: ${t} T exceeds qualified + ${COST.emptyIncrease} T`);
}

test("AC7 console cost", () => {
  for (const logged of ["B", "A"]) {
    const t = consoleCost(undefined, logged); checkConsoleCost(t);
    console.log(`BDOS 11 with nothing pending, logged ${logged}: ${t} T (+${t - QUALIFIED_COST.bdos11})`);
  }
});
for (const [name, build] of [["CPOUT without its fast CPEND test", MUTANTS.nofast], ["CKEY without its CANY test", MUTANTS.mnc]]) {
  test(`AC7 mutant: ${name} exceeds the empty status ceiling`, () => {
    const rom = build();
    for (const logged of ["B", "A"]) {
      checkConsoleCost(consoleCost(undefined, logged));
      const t = consoleCost(rom, logged);
      assert.throws(() => checkConsoleCost(t), error => error.code === "ERR_ASSERTION" && error.message.startsWith("empty status cost:"));
    }
  });
}

/** Time only each write/status pair; closing and verifying happen afterwards. */
function worstCase(logged, rom) {
  const r = rig({ rom, logged }), observed = acknowledgedWrites(r), mark = r.m.output.length;
  r.name("S11     DAT"); assert.ok(r.bdos(22).a <= 3); r.bdos(26, DMA);
  const w0 = r.t.writes.length;
  let t = 0;
  for (let k = 0; k < 32; k++) {
    r.put(k); const write = r.bdos(21); assert.equal(write.a, 0);
    assert.equal(r.m.read(FCB + 32), k + 1); observed.acknowledge(k);
    const poll = r.bdos(11, 0); assert.equal(poll.a, 0);
    t += write.cycles + poll.cycles;
    for (let i = 0; i <= k; i++) assert.ok(r.onCard(i), "every acknowledged record reaches the card by the poll");
    assert.equal(r.pending(), 0);
  }
  const timedWrites = r.t.writes.length - w0;
  assert.equal(volume(r.image, "A").find("S11.DAT").records, 0, "polling commits data without publishing an unclosed file");
  observed.close(); assert.ok(r.bdos(16).a <= 3);
  assert.deepEqual(volume(r.image, "A").read("S11.DAT"), knownRecords(32));
  assert.deepEqual(volume(r.image, "A").verify(), []);
  assert.deepEqual(r.t.writes, observed.commits); assert.equal(r.m.text(mark), "");
  assert.equal(timedWrites, 32);
  return t;
}

function checkWorst(t, base, bound) {
  const over = (t / base - 1) * 100;
  assert.ok(over <= bound, `write/status cost: ${t} T, ${over.toFixed(5)} % over qualified ${base}`);
}

test("AC7 worst case", () => checkWorst(worstCase("B"), QUALIFIED_COST.worstOnB, 0.05));
test("AC7 mutant: CKEY without CANY exceeds the write/status B ceiling", () => {
  checkWorst(worstCase("B"), QUALIFIED_COST.worstOnB, 0.05);
  const t = worstCase("B", MUTANTS.mnc());
  assert.throws(() => checkWorst(t, QUALIFIED_COST.worstOnB, 0.05), error => error.code === "ERR_ASSERTION" && error.message.startsWith("write/status cost:"));
});
test("AC7 worst case logged", () => checkWorst(worstCase("A"), QUALIFIED_COST.worstOnA, 5));

/** A refused full input pass must attempt each initial eligible line once. */
function refusedInputPass(rom) {
  const r = backlog({ rom }), before = r.cacheState(), start = r.attempts.length, mark = r.m.output.length;
  const next = before.round.slice(before.position).find(line => line !== 255) ?? before.queue[0];
  const entry = before.entries.find(e => e.line === next); assert.ok(entry);
  const functional = [], passes = [], step = r.m.step.bind(r.m);
  r.m.step = () => {
    if (r.m.pc === r.m.sym("FNSTAT")) {
      assert.deepEqual([r.m.read(r.m.sym("HKDEP")), r.m.read(r.m.sym("HKBUSY"))], [1, 0]);
      functional.push(r.attempts.length - start);
    }
    if (r.m.pc === r.m.sym("CFLUSH")) {
      assert.deepEqual([r.m.read(r.m.sym("HKDEP")), r.m.read(r.m.sym("HKBUSY")), r.m.cpu.cpu.a], [1, 0, r.m.sym("NLINES")]);
      passes.push(r.attempts.length - start);
    }
    return step();
  };
  assert.equal(r.bdos(11, 0).a, 0); r.m.step = step;
  assert.equal(r.m.cpu.cpu.sp, 0x3000); assert.equal(r.m.text(mark), "");
  assert.deepEqual(functional, [1]);
  const after = r.cacheState(), made = r.attempts.slice(start);
  assert.deepEqual([after.depth, after.busy, after.any, after.pending], [0, 0, 1, 0]);
  for (const key of ["queue", "dirty", "entries"]) assert.deepEqual(after[key], before[key]);
  assert.deepEqual(r.image, r.original); assert.ok(made.every(a => !a.accepted));
  return { before, entry, made, passes };
}

function oneInputPass(c) {
  assert.equal(c.passes.length, 1, "one required input boundary makes one frozen pass");
  assert.deepEqual(c.passes, [1]);
  assert.deepEqual(c.made.map(a => a.block), [c.entry.block, ...c.before.entries.map(e => e.block)]);
}

test("AC7 mutant: duplicated required input pass retries a refused round twice", () => {
  oneInputPass(refusedInputPass());
  const c = refusedInputPass(MUTANTS.mtw());
  assert.deepEqual(c.passes, [1, 1 + c.before.entries.length]);
  assert.deepEqual(c.made.map(a => a.block), [c.entry.block, ...c.before.entries.map(e => e.block), ...c.before.entries.map(e => e.block)]);
  assert.throws(() => oneInputPass(c), error => {
    assert.equal(error.code, "ERR_ASSERTION");
    assert.equal(error.message.split("\n")[0], "one required input boundary makes one frozen pass");
    assert.equal(error.actual, 2); assert.equal(error.expected, 1); return true;
  });
});

// --- What stays ---------------------------------------------------------------

/** Ordinary entries progress logged-drive data; close publishes its directory. */
function writtenBehind(rom) {
  const r = rig({ rom }), observed = acknowledgedWrites(r, "B"), mark = r.m.output.length;
  r.name("W       DAT", FCB, 2); assert.ok(r.bdos(22).a <= 3); r.bdos(26, DMA);
  const w0 = r.t.writes.length;
  for (let k = 0; k < 8; k++) {
    r.put(k); assert.equal(r.bdos(21).a, 0);
    assert.equal(r.m.read(FCB + 32), k + 1); observed.acknowledge(k);
    assert.equal(r.pending(), 0, `B: record ${k}: nothing pending`);
  }
  const beforeClose = r.t.writes.length - w0;
  assert.equal(volume(r.image, "B").find("W.DAT").records, 0, "ordinary progress does not publish the unclosed directory");
  observed.close(); assert.ok(r.bdos(16).a <= 3);
  const made = r.t.writes.slice(w0), fs = volume(r.image, "B"), dir = dirBlocks(r.image, "B");
  assert.deepEqual(fs.read("W.DAT"), knownRecords(8)); assert.deepEqual(fs.verify(), []);
  assert.deepEqual(r.t.writes, observed.commits);
  assert.ok(made.slice(0, -1).every(block => !dir.has(block)) && dir.has(made.at(-1)), "the directory is last");
  assert.equal(r.m.text(mark), "");
  assert.equal(beforeClose, 1, "the first block, full, progresses at the next ordinary entry; the second, full at record 7, waits for the close");
  assert.equal(made.length, 3, "two data blocks then directory after make");
}

test("AC8 the logged drive written behind", { timeout: 300_000 }, () => {
  writtenBehind();
  // COPY, TYPE and DIR under the shell with data on A: and a copy on B:.
  const image = withTransient(card());
  const data = Uint8Array.from({ length: 6000 }, (_, i) => (i * 7 + 1) & 0xff);
  const text = Array.from({ length: 12 }, (_, i) => `line ${i + 1}`).join("\r\n") + "\r\n";
  volume(image, "A").write("DATA.BIN", data);
  volume(image, "A").write("T.TXT", Buffer.from(text + "\x1a", "latin1"));
  const m = boot(image);
  const cmd = (l) => m.command(l, { prompt: PROMPT, maxCycles: 2_000_000_000 });
  cmd("COPY DATA.BIN B:DATA.CPY");
  assert.ok(cmd("TYPE T.TXT").includes(text), "TYPE gives the file's text");
  assert.match(cmd("DIR B:"), /DATA\s*\.?\s*CPY/, "DIR lists the copy");
  m.mark = m.output.length;
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.ready() && PROMPT.test(m.text(m.mark)), 400_000_000, "warm boot");
  assert.ok(same(volume(image, "B").read("DATA.CPY").subarray(0, data.length), data), "COPY's bytes on the card after warm boot");
  assert.ok(same(volume(image, "A").read("DATA.BIN").subarray(0, data.length), data));
});
test("AC8 mutant: BWGET marking the logged drive's writes to coalesce leaves B:'s block pending", () => {
  assert.throws(() => writtenBehind(MUTANTS.wbcoalesce()), /nothing pending/);
});

// --- The program's stack at CONIN ---------------------------------------------

/** The flush workload's runs: every stack within its reservation, the BDOS no deeper than at the shell's landing, the census's rule kept, and the program's stack at CONIN. */
function checkFlushStacks(runs) {
  const { rom, symbols } = romFor();
  const lim = rom[symbols.get("SVCLIM") - 0xc000];
  for (const [mode, run] of Object.entries(runs)) {
    for (const k of ["bdos", "ccp", "bios"]) assert.ok(run[k].deepest <= run[k].reserved, `${mode}: ${k} ${run[k].deepest} of ${run[k].reserved}`);
    assert.ok(run.bdos.deepest <= LANDING.bdosDeepest, `${mode}: the BDOS's deepest ${run.bdos.deepest}, at the shell's landing ${LANDING.bdosDeepest}`);
    assert.ok((run.bdos.deepest + lim) * 4 <= run.bdos.reserved * 3, `${mode}: the BDOS's ${run.bdos.deepest} and the services' limit ${lim} take more than three quarters of ${run.bdos.reserved}`);
    const below = run.programStack["BIOS CONIN"] - 2;
    assert.ok(below <= 20, `${mode}: CONIN with a block pending takes ${below} bytes below the return address`);
  }
}

// Refused work on logged A: keeps CONIN's required CFLUSH path active:
// 20 bytes below the return address, the published CONIN caller bound.
// Healthy entry service can commit the pending line before that path.
test("AC10 conin stack", { timeout: 300_000 }, () => {
  const runs = {
    writing: flushRun("writing"),
    refusing: flushRun("refusing"),
    "writing, logged on A:": flushRun("writing", undefined, { logged: "A" }),
    "refusing, logged on A:": flushRun("refusing", undefined, { logged: "A" }),
  };
  checkFlushStacks(runs);
  console.log(JSON.stringify(Object.fromEntries(Object.entries(runs).map(([k, r]) => [k, { bdos: r.bdos.deepest, conin: r.programStack["BIOS CONIN"] - 2 }]))));
});
test("AC10 mutant: extra CPOUT pushes exceed CONIN's caller allowance under refusal", { timeout: 300_000 }, () => {
  const mut = MUTANTS.push3();
  // A refusal keeps the private flush active after ordinary entry service.
  const runs = { refusing: flushRun("refusing", mut) };
  assert.throws(() => checkFlushStacks(runs), /CONIN with a block pending takes 24 bytes/);
  assert.equal(runs.refusing.programStack["BIOS CONIN"] - 2, 24);
  console.log(JSON.stringify({ mutatedRefusal: { bdos: runs.refusing.bdos.deepest, conin: runs.refusing.programStack["BIOS CONIN"] - 2 } }));
});

// --- Sequential write-behind ----------------------------------------------------

/** Each block's count of card writes in WRITES. */
const perBlock = (writes) => [...writes.reduce((n, b) => n.set(b, (n.get(b) ?? 0) + 1), new Map()).values()];

/**
 * P.DAT made on A:, logged on LOGGED, and records 0 to N-1 written, each
 * followed by BDOS 12, a light call: the card writes from the first record
 * on and the records on the card after each light call.
 */
function recordByRecord(rom, logged, n) {
  const r = rig({ rom, logged });
  r.name("P       DAT"); assert.ok(r.bdos(22).a <= 3); r.bdos(26, DMA);
  const w0 = r.t.writes.length, seen = [];
  for (let k = 0; k < n; k++) {
    r.put(k); assert.equal(r.bdos(21).a, 0);
    r.bdos(12);
    seen.push(r.state(n));
  }
  return { r, w0, seen, writes: r.t.writes.slice(w0) };
}

/** C records on the card of TOTAL, then -. */
const filled = (c, total) => "C".repeat(c).padEnd(total, "-");

function checkSequential(s) {
  const dir = dirBlocks(s.r.image);
  assert.ok(s.writes.every((b) => !dir.has(b)), "only data blocks are written before the close");
  assert.deepEqual(perBlock(s.writes), [1, 1, 1, 1], "each logged-drive block reaches the card once");
  assert.deepEqual(s.seen, [...Array(16).keys()].map((k) => filled(4 * Math.floor((k + 1) / 4), 16)), "a block reaches the card at the entry after its last record");
}

test("WB1 a logged-drive block written record by record reaches the card once", () => {
  checkSequential(recordByRecord(undefined, "A", 16));
});
test("WB1 mutant: HKONE without the skip writes each block four times", () => {
  const s = recordByRecord(MUTANTS.noskip(), "A", 16);
  assert.deepEqual(perBlock(s.writes), [4, 4, 4, 4]);
  assert.deepEqual(s.seen, [...Array(16).keys()].map((k) => filled(k + 1, 16)));
  assert.throws(() => checkSequential(s), (error) => error.code === "ERR_ASSERTION" && error.message.startsWith("each logged-drive block reaches the card once"));
});

function checkOtherDrive(s) {
  assert.deepEqual(s.seen, ["--------", "--------", "--------", "--------", "CCCC----", "CCCC----", "CCCC----", "CCCC----"], "the pending block waits for the write that moves on, even when full");
  assert.ok(s.r.bdos(16).a <= 3);
  const writes = s.r.t.writes.slice(s.w0), dir = dirBlocks(s.r.image);
  assert.deepEqual(writes.map((b) => dir.has(b)), [false, false, true], "two data blocks, then the directory");
  assert.deepEqual(perBlock(writes.slice(0, 2)), [1, 1], "another drive's pending block reaches the card once");
  assert.equal(s.r.state(8), "CCCCCCCC");
}

test("WB1 another drive's pending block reaches the card once", () => {
  checkOtherDrive(recordByRecord(undefined, "B", 8));
});
test("WB1 mutant: HKONE without the skip writes another drive's pending block four times", () => {
  const s = recordByRecord(MUTANTS.noskip(), "B", 8);
  assert.deepEqual(perBlock(s.writes), [4, 4]);
  assert.throws(() => checkOtherDrive(s), (error) => error.code === "ERR_ASSERTION");
});

/** Logged on A:, P.DAT made and records 0 and 1 written: its line held. */
function heldLine(rom) {
  const r = rig({ rom, logged: "A", budget: BOUND });
  r.name("P       DAT"); assert.ok(r.bdos(22).a <= 3); r.bdos(26, DMA);
  for (let k = 0; k < 2; k++) { r.put(k); assert.equal(r.bdos(21).a, 0); }
  const any = r.m.read(r.m.sym("CANY")), line = any - 2;
  assert.ok(line >= 0 && line < r.m.sym("NLINES"), "CANY names the line being filled");
  // Records 0 and 1 on the card, - not, by the map taken now: a warm boot
  // can change the FCB.
  const at = r.blockOf(0) * 2048;
  const state = () => [0, 1].map((k) => (same(volume(r.image, "A").data.subarray(at + k * 128, at + k * 128 + 128), pat(k)) ? "C" : "-")).join("");
  assert.equal(state(), "--");
  return { r, line, state, block: lbaOf(r, 0), w0: r.t.writes.length };
}
const queueOf = (m) => Array.from({ length: m.read(m.sym("HKCNT")) }, (_, i) => m.read(m.sym("HKQ") + i));

const HELD_STAYS = [
  ["BDOS 2", (r) => r.bdos(2, 0x41)],
  ["BDOS 9", (r) => ([0x41, 0x24].forEach((v, i) => r.m.write(BUF + i, v)), r.bdos(9, BUF))],
  ["BDOS 12", (r) => r.bdos(12, 0)],
  ["BDOS 6 output", (r) => r.bdos(6, 0x41)],
  ["the BIOS's CONST", (r) => r.bios(0x06)],
  ...DIRECTORY,
  CLOSE[1],
];
const HELD_WRITTEN = [
  ["BDOS 22 of another file", (r) => (r.name("Q       DAT", FCB2), r.bdos(22, FCB2)), true],
  ["BDOS 16", (r) => r.bdos(16), true],
  ...CONSOLE, ...CONIN, ...VOLUMES,
];

test("WB1 light calls, directory reads and an unmodified close leave the held line in RAM", () => {
  for (const [what, call] of HELD_STAYS) {
    const { r, line, state, w0 } = heldLine();
    call(r);
    assert.deepEqual(r.t.writes.slice(w0), [], `${what}: no card write`);
    assert.equal(state(), "--", `${what}: the records stay in RAM`);
    assert.deepEqual(queueOf(r.m), [line]);
    assert.equal(r.m.read(r.m.sym("CANY")), line + 2, `${what}: the line still held`);
  }
});

test("WB1 a directory write, console read, close, function 48 and mount write the held line", () => {
  for (const [what, call, directory] of HELD_WRITTEN) {
    const { r, state, block, w0 } = heldLine();
    call(r);
    const made = r.t.writes.slice(w0), dir = dirBlocks(r.image);
    assert.equal(made[0], block, `${what}: the held block first`);
    assert.equal(made.filter((b) => b === block).length, 1);
    if (directory) assert.ok(dir.has(made.at(-1)), `${what}: then the directory`);
    assert.equal(state(), "CC", `${what}: both records on the card`);
    assert.deepEqual(queueOf(r.m), []);
    assert.equal(r.m.read(r.m.sym("CANY")), 0);
  }
});

/** A warm boot after the held line, stopped as it enters the CCP: no console
 * read has run, so only CWBOOT can have written the line. */
function warmHeld(rom) {
  const { r, state, block, w0 } = heldLine(rom);
  r.toCcp();
  return { state: state(), made: r.t.writes.slice(w0), queue: queueOf(r.m), block };
}

function checkWarmHeld(c) {
  assert.equal(c.state, "CC", "warm boot writes the held line before the CCP starts");
  assert.deepEqual(c.made, [c.block]);
  assert.deepEqual(c.queue, []);
}

test("WB1 warm boot writes the held line before the CCP starts", () => {
  checkWarmHeld(warmHeld());
});
test("WB1 mutant: warm boot without CWBOOT leaves the held line in RAM at the CCP", () => {
  const c = warmHeld(MUTANTS.nocwboot());
  assert.equal(c.state, "--");
  assert.deepEqual(c.made, []);
  assert.equal(c.queue.length, 1);
  assert.throws(() => checkWarmHeld(c), (error) => error.code === "ERR_ASSERTION" && error.message.startsWith("warm boot writes the held line"));
});

/** The held line refused by a console read's pass, then a light call once the card takes writes. */
function refusedHeld(rom) {
  const { r, line, state, block, w0 } = heldLine(rom);
  const f = r.refuse();
  assert.equal(r.bdos(11, 0).a, 0);
  assert.deepEqual(r.t.writes.slice(w0), [block], "the console read's pass tries the held line");
  assert.deepEqual(queueOf(r.m), [line]);
  assert.equal(r.m.read(r.m.sym("CANY")), line + 2, "a refused line keeps its marker");
  assert.notEqual(r.m.read(r.m.sym("HKERR")), 0);
  f.on = false;
  r.bdos(12, 0);
  return { r, line, state, block, made: r.t.writes.slice(w0) };
}

function checkRefusedHeld(c) {
  assert.deepEqual(c.made, [c.block, c.block], "the next entry retries the held line during the failure episode");
  assert.equal(c.state(), "CC");
  assert.deepEqual(queueOf(c.r.m), []);
  assert.equal(c.r.m.read(c.r.m.sym("HKERR")), 0, "the episode closes");
}

test("WB1 a held line refused by a required pass is retried at the next entry", { timeout: 300_000 }, () => {
  checkRefusedHeld(refusedHeld());
});
test("WB1 mutant: a hold during the failure episode leaves the refused line unretried", { timeout: 300_000 }, () => {
  const c = refusedHeld(MUTANTS.episodehold());
  assert.deepEqual(c.made, [c.block]);
  assert.deepEqual(queueOf(c.r.m), [c.line]);
  assert.throws(() => checkRefusedHeld(c), (error) => error.code === "ERR_ASSERTION" && error.message.startsWith("the next entry retries the held line"));
});

// --- Docs ---------------------------------------------------------------------

test("AC11 docs", () => {
  const recovery = readText("docs/recovery.md");
  for (const s of [
    "each admitted outer BDOS, hardware service or returning BIOS call attempts one eligible dirty block before its normal work",
    "updates already received merge into that block without duplicating its entry or moving its first-dirty position",
    "a directory write first tries all other dirty data in a bounded pass, then writes the directory block only if those prerequisites succeeded",
    "prerequisite or metadata failure rejects and drops that unpublished directory image",
    "later retries must not publish rejected metadata",
    "failed acknowledged data remains dirty and queued, including across warm boot",
    "`Write pending`",
    "`Cache clear`",
    "`Write error`",
    "Enter does not initialise a newly inserted card",
    "completed browser persistence are separate stages",
  ]) assert.ok(recovery.replace(/\s+/g, " ").toLowerCase().includes(s.toLowerCase()), `docs/recovery.md: ${s}`);
  assert.doesNotMatch(recovery, /returns success only after the\s+line has gone to the card/, "no write on A: returns only when the card has the block");
  assert.doesNotMatch(recovery, /the others drop it/, "no flush but warm boot drops a failed line");
  assert.doesNotMatch(recovery, /one whose write fails is dropped/, "nor a flush during a cut");
  const compat = readText("docs/compatibility.md");
  for (const s of ["`CONST`", "reader", "`CONIN`", "type 0"]) assert.ok(compat.includes(s), `docs/compatibility.md names ${s}`);
  assert.doesNotMatch(compat, /that line then dropped/, "function 48 keeps a failed line");
  assert.ok(readText("docs/memory-map.md").includes("`CPEND`"), "docs/memory-map.md names CPEND");
});
