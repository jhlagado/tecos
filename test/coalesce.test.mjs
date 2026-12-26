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
import { ABI, PUT_COM, ROOT, abi5Declarations, asPinned, beforeLcdApi, boot, putBytes, romFor, starterOn, volume, beforeLcdConsole } from "./lib/fixtures.mjs";
import { BASEC, BOUNCE, RTL } from "./lib/basec.mjs";
import { check, pinned } from "./lib/inputs.mjs";
import { DMA, MUTANTS, card, dirBlocks, flushRun, pat, rig, same, three } from "./lib/coalesce.mjs";

const sha = (b) => createHash("sha256").update(b).digest("hex");
const readText = (n) => readFileSync(resolve(ROOT, n), "utf8");
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);

// The shell's landing, measured on its own build: the ROM, the TPA, abi.inc,
// the census's BDOS deepest, BDOS 11 with nothing waiting and BDOS 11 after
// each of 32 records, in cycles from the stub.
// abi is the digest of abi.inc's declarations, its comment lines left out.
const LANDING = { used: 14769, tpa: 47273, abi: "7aed95f4062b414350385658a87760e175ffa2041f5576f4f0b27c12e16dba99", bdosDeepest: 32, bdos11: 3814, worst: 7_523_831 };
 // ABI 6.3: 3 bytes to the LCD modes; the starter: four drives. LISTEN out gives each one byte (47,093 and 47,157 before)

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

// --- The flush rule ---------------------------------------------------------

/** The card block that holds record R of the file at FCB in R's machine. */
function lbaOf(r, rec) {
  const start = [...dirBlocks(r.image)][0];
  return start + Math.floor((r.blockOf(rec) * 2048 + (rec & 15) * 128) / 512);
}

/** BDOS 16 of the file's FCB copied to FCB2 with S2's bit 7 set: nothing changed. */
 // service 10, UNMOUNT, is retired at ABI 6.10

/** Full-drain boundaries start with eight acknowledged blocks, not the single
 * latest update left by healthy ordinary-entry progress. */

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

/** Refuse earlier opportunities, recover at the same instruction boundary in
 * positive and omitted-prerequisite images, and copy the first cut before
 * later directory scans can repair it. No continuation or API context is reset. */

/** These calls deliberately enter the private BIOS handler. They test the
 * pending-block protocol inside one logical operation, before any later
 * public entry can commit or repair its data. BYLINE marks the by-line
 * mutant, whose CPMOVE writes the pending block at records 1 and 2. */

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


// --- Progressing acknowledged updates --------------------------------------

/** Check the actual accepted block payload against updates acknowledged before
 * this call, then check that publication follows all acknowledged data. */

/** The 16 KiB file: 128 writes and close, excluding make and readback. */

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

/** Compare the complete physical allocation, including bytes past logical EOF.
 * Existing unwritten records retain the card's nonzero formatting pattern. */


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

/** A real private next-block request is refused before its data is accepted.
 * This failure path never reaches CWRBH and leaves the original FCB untouched. */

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

// --- Reset with a block pending -----------------------------------------------

/** Record 1 of a closed eight-record file rewritten by FN (34 or 40), BDOS 11 then if FLUSH, then reset: old or new on the card. */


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

/** Time only each write/status pair; closing and verifying happen afterwards. */

/** A refused full input pass must attempt each initial eligible line once. */

// --- What stays ---------------------------------------------------------------

/** Ordinary entries progress logged-drive data; close publishes its directory. */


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

// --- Sequential write-behind ----------------------------------------------------

/** Each block's count of card writes in WRITES. */

/**
 * P.DAT made on A:, logged on LOGGED, and records 0 to N-1 written, each
 * followed by BDOS 12, a light call: the card writes from the first record
 * on and the records on the card after each light call.
 */

/** C records on the card of TOTAL, then -. */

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


/** A warm boot after the held line, stopped as it enters the CCP: no console
 * read has run, so only CWBOOT can have written the line. */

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
