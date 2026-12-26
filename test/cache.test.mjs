// Thirty complete card blocks cache reads and acknowledged writes. Outer
// API entry attempts pending work; required boundaries drain bounded rounds.
// These tests cover known bytes, metadata publication, failed-write retention,
// card recovery, caller ownership and isolated historical comparisons.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { resolve } from "node:path";
import { createContainer, findVolume, parseContainer } from "../tools/lib/container.mjs";
import { Machine } from "./lib/machine.mjs";
import { ROOT, TEST_CLOCK, boot, program, romFor, standardCard, volume } from "./lib/fixtures.mjs";
import { assembleProgram } from "../tools/lib/assemble.mjs";
import { rig } from "./lib/warmboot.mjs";
import { finishBarePrompt, publicContext, recoveryInput } from "./lib/public-caller.mjs";
import { cacheState, fileBlock, retainedBlocks } from "./lib/cache-pending.mjs";
import { at, shellCard, shellMachine } from "./lib/shell.mjs";
import { transient, withTransient } from "./lib/transient.mjs";

// SHELL.COM's symbols, for where its prompt reads a line.
const COM = (await assembleProgram(resolve(ROOT, "programs/shell.asm"))).symbols;

const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const pattern = (n, f) => Uint8Array.from({ length: n }, (_, i) => f(i) & 0xff);


// The cards whose machines start() logs on B:, so that WORK is written behind.
const ON_B = new WeakSet();
const loggedOnB = (image) => (ON_B.add(image), image);

/** SYSTEM on A: and WORK on B:; start() logs its machine on B: when wb, so that WORK is written behind. */
const card = (wb = true) => {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
  ]);
  return wb ? loggedOnB(image) : image;
};

/** Type D: at M's prompt and run to the next prompt. */
function logOn(m, d) {
  m.mark = m.output.length;
  m.type(`${d}:\r`);
  m.runUntil(() => m.ready() && new RegExp(`\\r\\n${d}(:\\S*)?>$`).test(m.text(m.mark)), 400_000_000, `${d}:`);
}

async function load(image, names, extra = {}) {
  const a = volume(image, "A");
  for (const n of names) a.write(`${n.toUpperCase()}.COM`, (await program(n)).bytes);
  for (const [n, data] of Object.entries(extra)) a.write(n, data);
  return image;
}

/** A machine on IMAGE (with ROM if given), at its first prompt: logged on B: if the card asks it. */
function start(image, { rom, ram96 = false, onSdWrite } = {}) {
  let m;
  if (!rom && !onSdWrite) m = boot(image, { ram96 });
  else {
    const r = rom ?? romFor();
    m = new Machine({ ...r, sdImage: image, clock: TEST_CLOCK, ram96, onSdWrite });
    m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
    m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  }
  if (ON_B.has(image)) logOn(m, "B");
  return m;
}

/**
 * Follow M's card: each SDREAD and SDWRITE (with its block), and each BIOS
 * WRITE with the SDWRITEs made before it returned.
 */
function trace(m) {
  const s = (n) => m.sym(n);
  const t = { reads: 0, writes: [], bwrites: [], outside: 0 };
  const lba = () => word(m, s("SDLBA")) + word(m, s("SDLBA") + 2) * 0x10000;
  let bw = null;
  const step = m.step.bind(m);
  m.step = () => {
    const pc = m.pc;
    const sp = m.cpu.cpu.sp;
    if (pc === s("SDREAD")) t.reads += 1;
    if (pc === s("SDWRITE")) {
      t.writes.push(lba());
      if (bw) bw.sd.push(lba());
      else t.outside += 1;
    }
    if (!bw && pc === s("BWRITE")) bw = { ret: word(m, sp), sp, sd: [] };
    const r = step();
    if (bw && m.pc === bw.ret && m.cpu.cpu.sp === bw.sp + 2) [t.bwrites.push(bw.sd), (bw = null)];
    return r;
  };
  return t;
}

const cmd = (m, line) => m.command(line, { prompt: /\r\n[A-P](:\S*)?>$/, maxCycles: 2_000_000_000 });
const sumOf = (bytes) => {
  const recs = Math.ceil(bytes.length / 128);
  let s = 0;
  for (let i = 0; i < recs * 128; i += 1) s = (s + (bytes[i] ?? 0)) & 0xffff; // the card pads with zeros
  return `SUM ${s.toString(16).toUpperCase().padStart(4, "0")} RECS ${recs.toString(16).toUpperCase().padStart(4, "0")}`;
};

test("a file read again comes from the cache, with no card read, and the same bytes", async () => {
  const image = await load(standardCard(), ["readf", "sum"]);
  const r12 = pattern(12 * 1024, (i) => i * 13 + 5);
  volume(image, "B").write("R12.DAT", r12);
  const m = start(image);
  logOn(m, "B"); // B: logged in: its directory scan fills every line once
  logOn(m, "A");
  const t = trace(m);
  cmd(m, "READF B:R12.DAT");
  const first = t.reads;
  cmd(m, "READF B:R12.DAT");
  assert.ok(first >= 24, `${first} card reads the first time`);
  assert.equal(t.reads - first, 0, "none the second time");
  assert.match(cmd(m, "SUM B:R12.DAT"), new RegExp(sumOf(r12)));
  assert.deepEqual(m.violations, []);
});

test("at every card write while a file is erased and its blocks reused, the volume verifies and no entry names another file's data", async () => {
  const image = await load(withTransient(card()), ["put"]); // ERA is the shell's
  let cuts = 0;
  const problems = [];
  const fill = { "F1.DAT": 0xa1, "F2.DAT": 0xb2 };
  const check = (img) => {
    cuts += 1;
    const b = volume(img, "B");
    problems.push(...b.verify().map((p) => `cut ${cuts}: ${p}`));
    for (const f of b.list())
      if (fill[f.name] !== undefined && !b.read(f.name).every((v) => v === fill[f.name])) problems.push(`cut ${cuts}: ${f.name} names another file's data`);
  };
  const m = start(image, { onSdWrite: check });
  const putFilled = (name, v) => cmd(m, `PUT 12 B:${name} ${v}`);
  putFilled("F1.DAT", 0xa1);
  const blocks = (n) => volume(image, "B").find(n).entries.flatMap((e) => [...e.slots].map(([, k]) => k));
  const f1 = blocks("F1.DAT");
  cmd(m, "ERA B:F1.DAT");
  const at = cuts;
  putFilled("F2.DAT", 0xb2);
  assert.ok(cuts - at >= 4, `${cuts - at} cuts while F2.DAT reuses the blocks`);
  assert.deepEqual(blocks("F2.DAT").slice(0, 1), f1.slice(0, 1), "F2.DAT took F1.DAT's blocks");
  assert.deepEqual(problems, []);
});

/** Finish a known normal input before this test takes ownership of PC/SP. */
function prepareCaller(m, reason) {
  m.runUntil(() => m.ready(), 400_000_000, `${reason}: ordinary input`);
  const receipt = finishBarePrompt(m);
  (m.cacheCallerTransitions ??= []).push({ reason, ...receipt });
  return receipt;
}

/** Run code from 3000h to its final JR $ on a returned public caller. */
function stub(m, code) {
  publicContext(m);
  [...code, 0x18, 0xfe].forEach((v, i) => m.write(0x3000 + i, v));
  m.cpu.cpu.sp = 0x3000;
  m.cpu.cpu.pc = 0x3000;
  m.runUntil(() => m.pc === 0x3000 + code.length, 400_000_000, "the stub");
  assert.equal(m.cpu.cpu.sp, 0x3000, "the synthetic caller regains its original stack");
  publicContext(m);
}
/** BDOS function FN with DE from a stub. */
const bdos = (m, fn, de) => stub(m, [0x0e, fn, 0x11, de & 0xff, de >> 8, 0xcd, 0x05, 0x00]);

/** B:Q.DAT made and four records written, not closed: dirty lines. */
function dirty(m) {
  [2, ...Buffer.from("Q       DAT"), ...new Array(24).fill(0)].forEach((v, i) => m.write(0x5c + i, v));
  bdos(m, 22, 0x5c);
  assert.notEqual(m.cpu.cpu.a, 0xff, "make acknowledged");
  for (let i = 0; i < 128; i += 1) m.write(0x2000 + i, 0xc3);
  bdos(m, 26, 0x2000);
  for (let r = 0; r < 4; r += 1) {
    bdos(m, 21, 0x5c);
    assert.equal(m.cpu.cpu.a, 0, `record ${r} acknowledged`);
    assert.equal(m.read(0x5c + 32), r + 1);
  }
}

/** Records 0 to 2 hold the block from ordinary entry and record 3 fills it:
 * no version has reached the card and the full block is queued. */
function latestBlock(m, image) {
  const earlier = Uint8Array.from(image);
  dirty(m);
  const block = fileBlock(m, image, 3), payload = new Uint8Array(512).fill(0xc3);
  const state = cacheState(m);
  assert.equal(state.entries.length, 1); assert.equal(state.entries[0].block, block);
  assert.equal(state.entries[0].dirty, 1); assert.deepEqual(state.entries[0].payload, payload);
  assert.deepEqual([state.pending, state.any, state.depth, state.busy], [0, 1, 0, 0]);
  const previous = earlier.slice(block * 512, (block + 1) * 512);
  assert.deepEqual(image.slice(block * 512, (block + 1) * 512), previous, "the held block's four records stay in RAM");
  const expectedImage = Uint8Array.from(image); expectedImage.set(payload, block * 512);
  return { block, payload, expectedImage, state };
}

/** Warm boot is a nonreturning operation; stop at normal counted input. */
function normalWarm(m) {
  const mark = m.output.length; m.cpu.cpu.pc = 0;
  const ownedInput = () => {
    if (!m.classicBankIn || !m.ready() || m.read(m.sym("ERRMODE")) !== 0 || m.read(m.sym("HKDEP")) !== 1 || m.read(m.sym("HKBUSY"))) return false;
    const saved = word(m, m.sym("OLDSP")), back = word(m, saved);
    return saved === m.sym("CSTKTOP") - 2 && m.lineBuf === m.sym("CMDBUF") &&
      [0x0e, 10, 0xcd, 5, 0].every((v, i) => m.read(back - 5 + i) === v);
  };
  m.runUntil(() => ownedInput() && /\r\n[A-P](:\S*)?>$/.test(m.text(mark)), 400_000_000, "actual ordinary counted input after warm boot");
  assert.ok(ownedInput());
  return m.text(mark);
}

const durable = state => ({ queue: state.queue, entries: state.entries, dirty: state.dirty });


/** Read-only ordinary counted-input ownership, including its actual call site. */
function ordinaryInput(m) {
  if (!m.classicBankIn || !m.ready() || m.read(m.sym("ERRMODE")) !== 0 || m.read(m.sym("HKDEP")) !== 1 || m.read(m.sym("HKBUSY"))) return false;
  const saved = word(m, m.sym("OLDSP")), back = word(m, saved);
  return saved === m.sym("CSTKTOP") - 2 && m.lineBuf === m.sym("CMDBUF") &&
    [0x0e, 10, 0xcd, 5, 0].every((v, i) => m.read(back - 5 + i) === v);
}

function lifecycleWarm(m) {
  const mark = m.output.length; m.cpu.cpu.pc = 0;
  m.runUntil(() => recoveryInput(m) || (ordinaryInput(m) && /\r\n[A-P](:\S*)?>$/.test(m.text(mark))), 400_000_000, "actual normal or bootstrap owner after card lifecycle warm");
  return { outcome: recoveryInput(m) ? "recovery" : "normal", text: m.text(mark) };
}

/** Observe attempted ROM dispatches without changing card or guest state. */
function lifecycleTrace(m) {
  const events = { initializations: 0, writes: 0 };
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === m.sym("SDINIT")) events.initializations++;
    if (m.pc === m.sym("SDWRITE")) events.writes++;
    return step();
  };
  return events;
}

test("a removed card retains acknowledged pending data while the normal console remains usable", async () => {
  const image = card(), m = start(image);
  prepareCaller(m, "removed-card caller");
  const pending = latestBlock(m, image), before = Uint8Array.from(image), events = lifecycleTrace(m);
  m.swapCard(null);
  const warm = lifecycleWarm(m);
  assert.equal(warm.outcome, "normal");
  assert.equal(warm.text.match(/Write pending/g)?.length, 1); assert.doesNotMatch(warm.text, /Write lost/);
  assert.deepEqual(durable(cacheState(m)), durable(pending.state)); assert.deepEqual(image, before);
  assert.equal(events.initializations, 0); assert.ok(events.writes > 0);
  const attempted = events.writes, out = cmd(m, "CON");
  m.runUntil(() => ordinaryInput(m), 400_000_000, "CON returns to actual ordinary input without a card");
  assert.match(out, /\r\n[A-P](:\S*)?>$/); assert.doesNotMatch(out, /Write pending|Write lost/);
  assert.ok(events.writes > attempted, "normal API activity retries the retained write");
  assert.equal(events.initializations, 0); assert.equal(m.sd, null);
  assert.deepEqual(durable(cacheState(m)), durable(pending.state)); assert.deepEqual(image, before);
  assert.deepEqual(m.violations, []);
});

/**
 * Card writes for which FAIL(block, data) gives "fail" or "commit" are
 * answered with a write error; "commit" writes the block first, as a card
 * that took the data and then failed.
 */
function failing(m, fail) {
  const sd = m.sd;
  const commit = sd.commitWrite.bind(sd);
  sd.commitWrite = () => {
    const w = sd.writeState;
    const how = w && fail(w.start / 512, w.buffer);
    if (!how) return commit();
    if (how === "commit") commit();
    sd.writeState = null;
    sd.pendingResponse = [0x0d, 0xff];
    sd.delayBytes = 1;
  };
}

/** SYSTEM on A:, WORK on B:, and ARCHIVE, index 2, on no drive; C: has a slot. start() logs on B: when wb. */
const card3 = (wb = true) => {
  const image = createContainer(
    [
      { geometry: "G1M", label: "SYSTEM", mount: "A" },
      { geometry: "G8M", label: "WORK", mount: "B" },
      { geometry: "G8M", label: "ARCHIVE", mount: "-" },
    ],
    { drives: 3 },
  );
  return wb ? loggedOnB(image) : image;
};

/** NPR's run on B:, written behind (logged on B:) or coalesced; G.DAT's records back from the card. */

test("MOUNT writes the dirty lines before it changes a drive", async () => {
  const image = card3();
  const m = start(image, { ram96: true });
  prepareCaller(m, "initial synthetic caller");
  dirty(m);
  const table = m.sym("CTAB") - 0x8000;
  const d = m.sym("CDIRTY") - 0x8000;
  const line = Array.from({ length: 30 }, (_, i) => i).find((i) => m.expand[1][d + i]);
  const lba = [0, 1, 2, 3].reduce((a, k) => a + m.expand[1][table + 4 * line + k] * 256 ** k, 0);
  stub(m, [0x06, 1, 0x0e, 9, 0x1e, 2, 0xcd, m.sym("TEC_SVC") & 0xff, m.sym("TEC_SVC") >> 8]); // TN_MOUNT B: with index 2, ARCHIVE
  assert.equal(m.cpu.cpu.a, 0, "mounted");
  assert.ok(image.slice(lba * 512, lba * 512 + 512).every((v) => v === 0xc3), "Q.DAT's records on the card before the drive changed");
});

test("a volume remounted on another drive, with another on its old drive, reads back right", async () => {
  const image = await load(card3(false), ["mount", "sum"]);
  const work = pattern(6 * 1024, (i) => i * 5 + 1);
  const arch = pattern(6 * 1024, (i) => i * 9 + 2);
  volume(image, "B").write("R.DAT", work);
  volume(image, "ARCHIVE").write("R.DAT", arch);
  const m = start(image);
  assert.match(cmd(m, "SUM B:R.DAT"), new RegExp(sumOf(work)));
  assert.match(cmd(m, "MOUNT B: ARCHIVE"), /B: ARCHIVE/);
  assert.match(cmd(m, "SUM B:R.DAT"), new RegExp(sumOf(arch)), "B:'s new volume, not the lines of its old one");
  assert.match(cmd(m, "MOUNT C: WORK"), /C: WORK/);
  assert.match(cmd(m, "SUM C:R.DAT"), new RegExp(sumOf(work)), "WORK on C:");
  assert.deepEqual(m.violations, []);
});

/** Where 128 bytes of V lie in IMAGE, or -1. */

test("function 48 commits healthy data, reports refused full drains, and retains data through warm boot for retry", async () => {
  const image = card(), m = start(image);
  prepareCaller(m, "healthy function 48 caller");
  const healthy = latestBlock(m, image);
  bdos(m, 48, 0); assert.equal(m.cpu.cpu.a, 0);
  assert.deepEqual(image, healthy.expectedImage); assert.equal(cacheState(m).queue.length, 0);

  const failed = card(), n = start(failed);
  prepareCaller(n, "refused full-drain caller");
  const p = retainedBlocks({ m: n, image: failed, call: (fn, de) => bdos(n, fn, de) });
  bdos(n, 48, 0); assert.equal(n.cpu.cpu.a, 0xff, "failed required flush returns FF");
  assert.deepEqual(durable(p.state()), durable(p.before)); assert.deepEqual(failed, p.original);
  const firstWarm = normalWarm(n);
  assert.equal(firstWarm.match(/Write pending/g)?.length, 1); assert.doesNotMatch(firstWarm, /Write lost/);
  assert.deepEqual(durable(p.state()), durable(p.before)); assert.deepEqual(failed, p.original);
  assert.doesNotMatch(normalWarm(n), /Write pending|Write lost/, "the pending episode is reported once");
  assert.deepEqual(durable(p.state()), durable(p.before)); assert.deepEqual(failed, p.original);
  prepareCaller(n, "snapshot complete, finish input while refusal persists");
  assert.deepEqual(durable(p.state()), durable(p.before)); assert.deepEqual(failed, p.original);
  let released = 0;
  const step = n.step.bind(n), at = n.sym("FNFLSH"), target = n.sym("VFLUSH");
  assert.deepEqual([n.read(at), n.read(at + 1), n.read(at + 2)], [0xcd, target & 255, target >> 8]);
  const attemptStart = p.attempts.length;
  n.step = () => {
    if (n.pc === at) {
      assert.equal(n.read(n.sym("HKDEP")), 1); assert.equal(n.read(n.sym("HKBUSY")), 0);
      assert.deepEqual(durable(p.state()), durable(p.before)); assert.deepEqual(failed, p.original);
      released++; p.backend.accepts = () => true;
    }
    return step();
  };
  bdos(n, 48, 0); n.step = step;
  assert.equal(released, 1); assert.equal(n.cpu.cpu.a, 0);
  const attempts = p.attempts.slice(attemptStart);
  assert.ok(attempts.some(a => !a.accepted), "ordinary entry encountered refusal before functional release");
  assert.deepEqual(attempts.filter(a => a.accepted).map(a => a.block), [...p.expected.keys()], "required flush commits both queued blocks");
  assert.deepEqual(failed, p.expectedImage); assert.equal(p.state().queue.length, 0);
  assert.ok(p.state().dirty.every(v => !v));
  assert.deepEqual([p.state().pending, p.state().any, p.state().depth, p.state().busy], [0, 0, 0, 0]);
});

/** BIOS entry N (0 cold boot, 9 SELDSK, ...) with BC from a stub. */

/** Card block LBA's reads fail at SDREAD, as a card that won't give it. */

// KE-AR7: a write that reads its block first, to any block but the key's own,
// ends the run of blocks cleared rather than read, so the key never names a
// block before one already written. Random writes into a new allocation block
// out of order: its first card block, its last, those between in turn, then
// the last again. Each geometry, written through and written behind.
const recordOf = (r) => Uint8Array.from({ length: 128 }, (_, k) => (r * 131 + k * 7 + 1) & 0xff);
for (const [geometry, wb] of [["G1M", true], ["G8M", true]])
  test(`random writes out of order into a new ${geometry} allocation block, ${wb ? "written behind" : "written through"}, keep every record, from the BDOS and on the card (KE-AR7)`, () => {
    const image = createContainer([
      { geometry: "G1M", label: "SYSTEM", mount: "A" },
      { geometry, label: "WORK", mount: "B" },
    ]);
    const r = rig(image);
    const m = r.m;
    if (wb) {
      logOn(m, "B");
      r.commandNormalization = finishBarePrompt(m);
    }
    const n = geometry === "G1M" ? 4 : 8; // card blocks of 4 records an allocation block
    const order = [0, 4 * (n - 1), ...Array.from({ length: n - 2 }, (_, i) => 4 * (i + 1)), 4 * (n - 1) + 1];
    const rr = (rec) => [rec & 0xff, rec >> 8, 0].forEach((v, i) => m.write(0x5c + 33 + i, v));
    r.fcb(2, "RAND    DAT");
    assert.equal(r.bdos(22), 0, "made");
    for (const rec of order) {
      recordOf(rec).forEach((v, k) => m.write(0x80 + k, v));
      rr(rec);
      assert.equal(r.bdos(34), 0, `record ${rec} written`);
    }
    assert.notEqual(r.bdos(16), 255, "closed");
    r.fcb(2, "RAND    DAT");
    assert.notEqual(r.bdos(15), 255, "opened");
    for (const rec of order) {
      rr(rec);
      assert.equal(r.bdos(33), 0, `record ${rec} read`);
      assert.deepEqual(Uint8Array.from({ length: 128 }, (_, k) => m.read(0x80 + k)), recordOf(rec), `record ${rec}, from the BDOS`);
    }
    r.warm();
    const card = volume(image, "B").read("RAND.DAT");
    for (const rec of order) assert.deepEqual(card.subarray(rec * 128, rec * 128 + 128), recordOf(rec), `record ${rec}, on the card`);
  });

// KE-AR8: a directory write on the volume written behind whose data lines
// fail leaves those lines dirty and drops only its own, so a close retried
// fails again until the card takes the data; warm boot retains pending data.
/** WB.DAT made on B: (G8M, written behind, logged) and records 0-7 written, with function 45 in FFh mode; the card refuses B:'s data blocks while refuse() says so. */
function closing(refuse) {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
  ]);
  const r = rig(image);
  const m = r.m;
  logOn(m, "B");
  r.commandNormalization = finishBarePrompt(m);
  r.call(5, { c: 45, de: 0xff });
  r.fcb(2, "WB      DAT");
  assert.equal(r.bdos(22), 0, "made");
  for (let rec = 0; rec < 8; rec += 1) {
    recordOf(rec).forEach((v, k) => m.write(0x80 + k, v));
    assert.equal(r.bdos(21), 0, `record ${rec}`);
  }
  const b = parseContainer(image).volumes[1];
  const data = (block) => block >= b.start + 32 && block < b.start + b.length; // past G8M's 32 directory blocks
  const refusals = [];
  failing(m, (block, payload) => {
    if (!refuse() || !data(block)) return;
    refusals.push({ block, payload: Array.from(payload) });
    return "fail";
  });
  return { r, m, image, refusals };
}

function pendingWriteState(m, image) {
  assert.equal(m.expand, undefined, "this observation uses the default physical bank model");
  assert.ok(m.classicBankIn, "observe the returned caller or actual classic input");
  const bank = m.banks[0];
  assert.equal(bank.length, 0x4000);
  const count = m.read(m.sym("HKCNT"));
  assert.ok(count <= m.sym("NLINES"));
  const queue = Array.from({ length: count }, (_, i) => m.read(m.sym("HKQ") + i));
  const dirtyVector = Array.from(bank.subarray(m.sym("CDIRTY") - 0x8000, m.sym("CDIRTY") - 0x8000 + m.sym("NLINES")));
  const entries = queue.map(line => {
    assert.ok(line < m.sym("NLINES"));
    const tag = Array.from(bank.subarray(m.sym("CTAB") - 0x8000 + line * 4, m.sym("CTAB") - 0x8000 + (line + 1) * 4));
    return { line, tag, block: tag.reduce((n, b, i) => n + b * 256 ** i, 0), dirty: dirtyVector[line], payload: Array.from(bank.subarray(line * 512, (line + 1) * 512)) };
  });
  const ephemeral = Object.fromEntries(["HKRPOS", "HKRLEN", "HKDEP", "HKBUSY", "HKERR", "CPEND", "CANY"].map(name => [name, m.read(m.sym(name))]));
  ephemeral.round = Array.from({ length: ephemeral.HKRLEN }, (_, i) => m.read(m.sym("HKROUND") + i));
  return { durable: { queue, dirtyVector, entries }, ephemeral, cardSHA256: createHash("sha256").update(image).digest("hex"), directoryRecords: volume(image, "B").find("WB.DAT")?.records ?? null };
}

test("a refused close retains acknowledged data through warm boot without publishing directory records (KE-AR8)", () => {
  const { r, m, image, refusals } = closing(() => true);
  const beforeClose = pendingWriteState(m, image);
  const disk = volume(image, "B");
  const b = parseContainer(image).volumes[1];
  const allocated = word(m, 0x5c + 16);
  const lastBlock = b.start + allocated * disk.blockBytes / 512 + 1;
  const received = Array.from({ length: 4 }, (_, i) => Array.from(recordOf(i + 4))).flat();
  assert.equal(beforeClose.durable.entries.length, 1, "earlier API calls committed preceding work; the final updated block remains queued");
  assert.equal(beforeClose.durable.entries[0].block, lastBlock, "the queued tag identifies records 4 to 7 in this file");
  assert.deepEqual(beforeClose.durable.entries[0].payload, received, "all acknowledged records in the final block are retained");
  assert.equal(beforeClose.durable.dirtyVector.filter(Boolean).length, 1, "the full dirty vector has no unobserved dirty line");
  assert.equal(beforeClose.durable.entries[0].dirty, 1);
  assert.equal(beforeClose.ephemeral.HKDEP, 0);
  assert.equal(beforeClose.ephemeral.HKBUSY, 0);
  assert.notDeepEqual(Array.from(image.subarray(lastBlock * 512 + 384, (lastBlock + 1) * 512)), Array.from(recordOf(7)), "the final acknowledged record is still off-card");
  assert.equal(r.bdos(16), 0xff, "the close fails");
  const beforeWarm = pendingWriteState(m, image);
  assert.deepEqual(beforeWarm.durable, beforeClose.durable, "failed close preserves queue, tags, all dirty bits and full payload");
  assert.equal(beforeWarm.cardSHA256, beforeClose.cardSHA256);
  assert.equal(beforeWarm.ephemeral.HKDEP, 0);
  assert.equal(beforeWarm.ephemeral.HKBUSY, 0);
  const refusedBeforeWarm = refusals.length;
  assert.ok(refusedBeforeWarm > 0, "the close actually reached the refusing backend");
  const warm = r.warm();
  const afterWarm = pendingWriteState(m, image);
  assert.deepEqual(afterWarm.durable, beforeWarm.durable, "warm boot retains all acknowledged data without dropping a line");
  assert.equal(afterWarm.cardSHA256, beforeWarm.cardSHA256);
  assert.ok(refusals.length > refusedBeforeWarm, "warm boot also encountered actual backend refusal");
  assert.ok(refusals.every(({ block, payload }) => block === lastBlock && Buffer.from(payload).equals(Buffer.from(received))), "every refused write contained the complete queued payload");
  assert.equal(warm.outcome, "normal", "valid default disk state can coexist with retained pending data");
  assert.equal(warm.text, m.text(m.mark));
  assert.match(warm.text, /\r\nB:WORK>$/);
  assert.equal(warm.text.match(/Write pending/g)?.length, 1, "one pending notice rather than a loss report");
  assert.doesNotMatch(warm.text, /Write lost/);
  assert.equal(afterWarm.ephemeral.HKDEP, 1, "the new counted input owns the API context");
  assert.equal(afterWarm.ephemeral.HKBUSY, 0);
  const oldsp = word(m, m.sym("OLDSP"));
  assert.equal(oldsp, m.sym("CSTKTOP") - 2);
  const back = word(m, oldsp);
  assert.deepEqual(Array.from({ length: 5 }, (_, i) => m.read(back - 5 + i)), [0x0e, 10, 0xcd, 5, 0], "actual CCP counted-input call site");
  const f = volume(image, "B").find("WB.DAT");
  assert.ok(!f || f.records === 0, `the card's entry names ${f?.records} records`);
  console.log(JSON.stringify({ scope: "late-armed backend refusal after eight accepted records", queuedBlocks: afterWarm.durable.entries.map(({ block }) => block), refusals: refusals.length, beforeWarmRefusals: refusedBeforeWarm, warm, cardSHA256: afterWarm.cardSHA256, directoryRecords: f?.records ?? null }));
});

// --- Write-behind follows the logged drive ------------------------------------
//
// The logged drive selects held-write ownership; other drives select the
// pending coalesced line. Outer API entry attempts pending work, console
// reads drain changed lines, metadata publishes after data, and a drive
// change requests a flush. These rows run on a four-drive card,
// bare or under SHELL.COM; each mutant is the build's ROM patched.

const four = () =>
  createContainer(
    [
      { geometry: "G1M", label: "SYSTEM", mount: "A" },
      { geometry: "G8M", label: "WORK", mount: "B" },
      { geometry: "G1M", label: "PROJECTS", mount: "C" },
      { geometry: "G1M", label: "GAMES" },
      { geometry: "G1M", label: "SPARE" },
    ],
    { drives: 4 },
  );
// A prompt, bare or under the shell, with or without a volume label.
const ANY_PROMPT = /\r\n\d*[A-P](:\S*)?>$/;
const lo = (v) => v & 0xff;
const hi = (v) => v >> 8;

/**
 * WK: makes the file its FCB at 005Ch names, writes 32 records (eight
 * blocks), waits at BDOS 1, then returns by RET or, with JP, by a jump to
 * the CCP's MAINLOOP, as a program that comes back with no warm boot. PRE is
 * code run first.
 */
const wk = (mainloop, { pre = [], jp = false, saveFCB } = {}) =>
  Uint8Array.from([
    ...pre,
    0x11, 0x5c, 0x00, 0x0e, 22, 0xcd, 0x05, 0x00, 0x06, 32,
    0xc5, 0x11, 0x5c, 0x00, 0x0e, 21, 0xcd, 0x05, 0x00, 0xc1, 0x10, 0xf4,
    0x0e, 1, 0xcd, 0x05, 0x00,
    ...(saveFCB === undefined ? [] : [0x21, 0x5c, 0, 0x11, lo(saveFCB), hi(saveFCB), 0x01, 36, 0, 0xed, 0xb0]),
    ...(jp ? [0xc3, lo(mainloop), hi(mainloop)] : [0xc9]),
  ]);
const selectFirst = (d) => [0x1e, d, 0x0e, 14, 0xcd, 0x05, 0x00]; // BDOS 14, E = d
const pageZeroDrive = (d) => [0x3e, d, 0x32, 0x04, 0x00]; // LD A,d; LD (0004h),A

/** The card refusing every block write while the flag's on is true. */

/** A four-drive card with FILES on A:, booted under ROM (the build's when not given), bare or with SHELL.COM: the machine, its card writes and a run to the prompt. */
function wbMachine(files, { rom, bare = false, image = four() } = {}) {
  const writes = { n: 0 };
  shellCard(files, { startup: bare ? [] : ["SHELL.COM"], image });
  const m = shellMachine(image, { ...(rom ?? {}), onSdWrite: () => (writes.n += 1) });
  return { m, writes, image, run: (l) => at(m, l, { re: ANY_PROMPT }) };
}

const KEYWAIT_PROOFS = new WeakMap();

/** Observe a real WK programme through its owned F1 body. */
function wkSession(line, { logged = "A", pre = [], rom, target, defaultDrive = logged, pageZeroDrive: expectedPageZero, refuseUntilInput = false, jp = false, saveFCB, bare = false, files = {}, launch = line } = {}) {
  const explicit = /\s([A-P]):/.exec(line)?.[1];
  target ??= explicit ?? defaultDrive;
  const drive = target.charCodeAt(0) - 65, expectedDefault = defaultDrive.charCodeAt(0) - 65;
  if (refuseUntilInput) {
    assert.equal(target, logged, "the retained-backlog case uses actual logged ownership");
    assert.deepEqual(pre, [0x1e, 0xff, 0x0e, 45, 0xcd, 5, 0], "the programme explicitly selects silent returned errors");
  }
  const sym = (rom ?? romFor()).symbols, bytes = wk(sym.get("MAINLOOP"), { pre, jp, saveFCB });
  const made = 0x100 + pre.length + 8, wrote = 0x100 + pre.length + 19;
  const { m, writes, image, run } = wbMachine({ ...files, "WK.COM": bytes }, { rom, bare });
  if (logged !== "A") run(`${logged}:`);
  assert.equal(volume(image, target).find("W.DAT"), undefined, "the independent target has no pre-existing output file");
  const expected = new Map(), attempts = [], acknowledgements = [];
  let entered = 0, running = false, make = null, original, committed, input, initialUsed, allocationBytes, f1CallerSP, programmeSP;
  const allocated = new Map();
  let holding = refuseUntilInput, returnedKey = 0, directory = null;
  const driveState = () => {
    assert.equal(m.read(m.sym("CURDRV")), drive, "working drive matches the independent case");
    assert.equal(m.read(m.sym("DSKCUR")), drive);
    const dph = m.sym("DPHTAB") + 16 * drive;
    assert.equal(word(m, m.sym("DPHPTR")), dph);
    assert.equal(word(m, m.sym("DPBPTR")), word(m, dph + 10));
    assert.equal(m.read(m.sym("DEFDRV")), expectedDefault, "explicit FCB work preserves the selected default");
    assert.equal(word(m, m.sym("DEFDPB")), word(m, m.sym("DPHTAB") + 16 * expectedDefault + 10));
    assert.equal(m.read(m.sym("BOOTDRV")), logged.charCodeAt(0) - 65, "logged drive comes from the external prompt setup");
    if (expectedPageZero !== undefined) assert.equal(m.read(4) & 15, expectedPageZero);
    assert.equal(m.read(0x5c) & 31, explicit ? explicit.charCodeAt(0) - 64 : 0);
  };
  const inputOwner = () => {
    assert.ok(m.classicBankIn);
    assert.equal(m.read(m.sym("HKDEP")), 1); assert.equal(m.read(m.sym("HKBUSY")), 0);
    assert.notEqual(f1CallerSP, undefined);
    assert.equal(word(m, m.sym("OLDSP")), f1CallerSP);
    assert.equal(word(m, f1CallerSP), 0x100 + pre.length + 27);
  };
  const snapshot = label => {
    assert.ok(original && input); assert.ok(m.classicBankIn);
    const state = cacheState(m);
    for (const entry of state.entries) {
      const metadata = directory && entry.block === directory.block;
      assert.ok(expected.has(entry.block) || metadata, `${label}: no unrelated queued block`);
      assert.deepEqual(entry.payload, metadata ? directory.payload : expected.get(entry.block)); assert.equal(entry.dirty, 1);
    }
    const missing = [];
    for (const [block, payload] of expected) {
      if (!same(image.slice(block * 512, (block + 1) * 512), payload)) {
        missing.push(block);
        assert.ok(state.entries.some(entry => entry.block === block), `${label}: every off-card acknowledgment has an owned cache line`);
      }
    }
    assert.deepEqual(image, committed, `${label}: only accepted known versions changed the complete card`);
    assert.equal(volume(image, target).find("W.DAT").records, directory?.published ? 32 : 0, "only the predicted accepted directory publication changes the record count");
    return { state, missing, cardSHA256: createHash("sha256").update(image).digest("hex") };
  };
  const sd = m.sd, commit = sd.commitWrite.bind(sd);
  sd.commitWrite = () => {
    if (!original) return commit();
    const { start, buffer } = sd.writeState, block = start / 512, payload = Uint8Array.from(buffer);
    const metadata = directory && block === directory.block;
    assert.ok(expected.has(block) || metadata, "only acknowledged data or the independently predicted directory block is attempted");
    assert.deepEqual(payload, metadata ? directory.payload : expected.get(block));
    const accepted = !holding;
    let publication = null;
    if (metadata && accepted && !directory.published) publication = {
      block, missingBefore: [...expected].filter(([b, bytes]) => !same(image.slice(b * 512, (b + 1) * 512), bytes)).map(([b]) => b),
      recordsBefore: volume(image, target).find("W.DAT").records, beforeSHA256: createHash("sha256").update(image).digest("hex") };
    if (accepted) {
      commit(); assert.equal(sd.pendingResponse[0], 0x05); committed.set(payload, start);
      if (metadata) {
        directory.published = true;
        if (publication) directory.observe({ ...publication, recordsAfter: volume(image, target).find("W.DAT").records,
          afterSHA256: createHash("sha256").update(image).digest("hex"), payloadSHA256: createHash("sha256").update(payload).digest("hex") });
      }
    } else { sd.writeState = null; sd.pendingResponse = [0x0d, 0xff]; sd.delayBytes = 1; }
    assert.deepEqual(image, committed);
    attempts.push({ block, payload, accepted, kind: metadata ? "directory" : "data" });
  };
  let beforeEntry = null;
  const step = m.step.bind(m);
  m.step = () => {
    // SHELL.COM is loaded at 0100h too, for each prompt: only WK's own entry
    // counts, and SHELL.COM's entry after WK ends WK's run.
    if (m.pc === 0x100) {
      running = bytes.every((v, i) => m.read(0x100 + i) === v);
      if (running) {
        publicContext(m); entered++;
        assert.equal(entered, 1); programmeSP = m.cpu.cpu.sp;
      }
    }
    if (!running) return step();
    if (entered && refuseUntilInput && m.pc === 0x100 + pre.length) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, programmeSP); assert.equal(m.cpu.cpu.a, 0);
      assert.equal(m.read(m.sym("ERRMODE")), 0xff);
    }
    if (entered && m.pc === 0x100 + pre.length + 27) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, programmeSP); assert.equal(m.cpu.cpu.a, 0x78);
      returnedKey++; assert.equal(returnedKey, 1);
    }
    if (entered && defaultDrive !== logged && m.pc === 0x100 + pre.length) {
      assert.deepEqual(pre, selectFirst(expectedDefault)); publicContext(m);
      assert.equal(m.cpu.cpu.a, 0, "the explicit programme F14 selection succeeded");
      assert.equal(m.read(m.sym("DEFDRV")), expectedDefault);
    }
    if (entered && m.pc === made) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, programmeSP); assert.equal(make, null); assert.ok(m.cpu.cpu.a <= 3);
      assert.equal(m.read(0x5c + 32), 0); assert.equal(m.read(0x5c + 15), 0);
      assert.equal(volume(image, target).find("W.DAT").records, 0);
      make = { a: m.cpu.cpu.a, fcb: Uint8Array.from({ length: 36 }, (_, i) => m.read(0x5c + i)) };
    }
    if (entered && m.pc === m.sym("BENTRY") && m.cpu.cpu.c === 21) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, programmeSP - 4); assert.equal(word(m, m.cpu.cpu.sp), wrote);
      assert.equal((m.cpu.cpu.d << 8) | m.cpu.cpu.e, 0x5c);
      assert.equal(word(m, m.sym("CURDMA")), 0x80);
      if (!original) {
        assert.ok(make); assert.equal(acknowledgements.length, 0); assert.equal(cacheState(m).queue.length, 0);
        const file = volume(image, target).find("W.DAT"); assert.ok(file && file.records === 0);
        original = Uint8Array.from(image); committed = Uint8Array.from(image);
        const initialFS = volume(original, target);
        initialUsed = new Set(initialFS.usedBlocks()); allocationBytes = initialFS.blockBytes;
        assert.equal(initialFS.wide, true);
        input = Uint8Array.from({ length: 128 }, (_, i) => m.read(0x80 + i));
        assert.ok(input.some(value => value !== 0), "the last update is not a vacuous all-zero record");
      }
      assert.deepEqual(Uint8Array.from({ length: 128 }, (_, i) => m.read(0x80 + i)), input);
    }
    if (entered && m.pc === wrote) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, programmeSP - 2); driveState();
      const record = acknowledgements.length;
      assert.ok(record < 32); assert.equal(m.cpu.cpu.a, 0); assert.equal(m.read(0x5c + 32), record + 1);
      const slot = Math.floor(record / (allocationBytes / 128));
      assert.ok(slot < 8);
      const allocation = word(m, 0x5c + 16 + 2 * slot);
      if (!allocated.has(slot)) {
        assert.ok(!initialUsed.has(allocation), "a new FCB slot uses storage free in the immutable initial directory");
        assert.ok(![...allocated.values()].includes(allocation), "distinct FCB slots cannot alias an allocation");
        allocated.set(slot, allocation);
      } else assert.equal(allocation, allocated.get(slot), "an allocated slot remains stable");
      for (const [knownSlot, knownAllocation] of allocated) assert.equal(word(m, 0x5c + 16 + 2 * knownSlot), knownAllocation);
      const block = fileBlock(m, original, record, 0x5c, target);
      if (!expected.has(block)) expected.set(block, new Uint8Array(512));
      expected.get(block).set(input, (record & 3) * 128);
      acknowledgements.push({ record, a: m.cpu.cpu.a, cr: m.read(0x5c + 32), block, fcb: Uint8Array.from({ length: 36 }, (_, i) => m.read(0x5c + i)) });
      snapshot(`record ${record} returned`);
    }
    if (entered && m.pc === m.sym("BENTRY") && m.cpu.cpu.c === 1) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, programmeSP - 2); assert.equal(word(m, m.cpu.cpu.sp), 0x100 + pre.length + 27);
      assert.equal(f1CallerSP, undefined); f1CallerSP = m.cpu.cpu.sp;
      assert.equal(acknowledgements.length, 32); assert.equal(expected.size, 8); driveState();
      beforeEntry = snapshot("before F1 ordinary entry");
      if (refuseUntilInput) {
        assert.equal(holding, true); assert.equal(m.read(m.sym("ERRMODE")), 0xff);
        assert.deepEqual(beforeEntry.state.entries.map(e => e.block), [...expected.keys()]);
        assert.deepEqual(beforeEntry.missing, [...expected.keys()]); assert.equal(beforeEntry.state.queue.length, 8);
        assert.deepEqual(image, original);
        assert.ok(attempts.length > 0 && attempts.every(a => !a.accepted), "the real card refused earlier acknowledged updates");
      } else {
        assert.equal(beforeEntry.state.queue.length, 1); assert.equal(beforeEntry.missing.length, 1);
        const last = acknowledgements.at(-1).block;
        assert.equal(beforeEntry.state.entries[0].block, last); assert.equal(beforeEntry.missing[0], last);
        // Records 28 to 30 held the last block from ordinary entry.
        assert.deepEqual(image.slice(last * 512, (last + 1) * 512), original.slice(last * 512, (last + 1) * 512));
      }
    }
    return step();
  };
  const n0 = writes.n;
  m.mark = m.output.length; m.type(`${launch}\r`);
  m.runUntil(() => m.pc === sym.get("FNCIN"), 400_000_000, "real WK BDOS1 body after ordinary entry");
  assert.ok(beforeEntry); assert.equal(entered, 1); inputOwner();
  assert.equal(m.cpu.cpu.sp, m.sym("STKTOP") - 2); assert.equal(word(m, m.cpu.cpu.sp), m.sym("RETA"));
  const before = writes.n - n0, body = snapshot("FNCIN body");
  return { m, sym, writes, image, target, logged, defaultDrive, refuseUntilInput, beforeEntry, body, before, n0, expected, original, input, inputOwner, snapshot, attempts, step, entered, make, allocated, initialUsed, f1CallerSP, acknowledgements,
    get holding() { return holding; }, releaseCard() { holding = false; }, get returnedKey() { return returnedKey; },
    registerDirectory({ block, payload, observe }) {
      assert.equal(directory, null); assert.ok(original); assert.ok(!expected.has(block));
      assert.equal(payload.length, 512); assert.equal(typeof observe, "function");
      directory = { block, payload: Uint8Array.from(payload), observe, published: false };
    } };
}

/** Real WK calls, with expected drive selected by the external case, not guest state. */
function keyWait(line, options = {}) {
  const session = wkSession(line, options);
  const { m, sym, writes, image, target, logged, defaultDrive, refuseUntilInput, beforeEntry, body, before, n0, expected, original, input, inputOwner, snapshot, attempts, step, entered, make, allocated, initialUsed, f1CallerSP, acknowledgements } = session;
  let release = null;
  if (refuseUntilInput) {
    assert.equal(session.holding, true); assert.equal(m.read(m.sym("ERRMODE")), 0xff);
    assert.deepEqual(body.state.entries.map(e => e.block), [...expected.keys()]);
    assert.deepEqual(body.missing, [...expected.keys()]); assert.equal(body.state.queue.length, 8);
    assert.deepEqual(image, original); assert.ok(attempts.length > 0 && attempts.every(a => !a.accepted));
    release = { pc: m.pc, callerSP: f1CallerSP, refusedAttempts: attempts.length, queue: body.state.queue.slice(), cardSHA256: body.cardSHA256 };
    session.releaseCard();
  } else if (beforeEntry.state.any) { assert.equal(body.state.queue.length, 0); assert.deepEqual(body.missing, []); }
  else {
    // Ordinary entry passes over another drive's pending block: the console read writes it.
    assert.equal(body.state.queue.length, 1); assert.deepEqual(body.missing, beforeEntry.missing);
  }
  assert.deepEqual(Uint8Array.from({ length: 3 }, (_, i) => m.read(sym.get("FNCIN") + 3 + i)), Uint8Array.from([0xcd, lo(sym.get("GETCHAR")), hi(sym.get("GETCHAR"))]));
  m.runUntil(() => m.pc === sym.get("GETCHAR"), 100_000_000, "F1's actual GETCHAR call");
  inputOwner(); assert.equal(m.cpu.cpu.sp, m.sym("STKTOP") - 4);
  assert.equal(word(m, m.cpu.cpu.sp), sym.get("FNCIN") + 6);
  const getcharSP = m.cpu.cpu.sp;
  m.runUntil(() => m.pc >= sym.get("CINLP") && m.pc < sym.get("CINWE"), 100_000_000, "F1's actual serial input wait");
  inputOwner(); assert.equal(m.cpu.cpu.sp, getcharSP);
  assert.equal(word(m, m.cpu.cpu.sp), sym.get("FNCIN") + 6);
  assert.equal(m.read(m.sym("CONMOD")), 0); assert.equal(m.read(m.sym("PENDING")), 0); assert.equal(m.read(m.sym("RXFULL")), 0);
  const waiting = writes.n - n0, atWait = snapshot("key wait");
  const keyDrained = atWait.state.queue.length === 0 && atWait.missing.length === 0;
  if (!refuseUntilInput) { assert.equal(atWait.state.queue.length, 0); assert.deepEqual(atWait.missing, []); }
  else assert.equal(session.holding, false);
  if (refuseUntilInput) assert.doesNotMatch(m.text(m.mark), /Write pending|Cache clear|Write error|Bdos Err|Disk reset failed/, "silent returned-error mode has not reported a deferred notice at the owned key wait");
  const expectedCard = Uint8Array.from(original);
  for (const [block, payload] of expected) expectedCard.set(payload, block * 512);
  if (!refuseUntilInput || keyDrained) assert.deepEqual(image, expectedCard);
  m.type("x");
  m.runUntil(() => m.ready() && ANY_PROMPT.test(m.text(m.mark)), 400_000_000, "the prompt");
  m.step = step; assert.equal(session.returnedKey, 1);
  assert.doesNotMatch(m.text(m.mark), /Bdos Err|Bad file|Disk reset failed/);
  assert.deepEqual(image, expectedCard); assert.equal(cacheState(m).queue.length, 0);
  assert.deepEqual(volume(image, target).verify(), []); assert.deepEqual(m.violations, []);
  const state = beforeEntry.state, classification = state.any ? "logged" : "coalesced";
  assert.deepEqual([state.pending, state.any], state.any ? [0, 1] : [state.entries[0].line + 1, 0]);
  const result = { before, waiting }, proof = { target, logged, defaultDrive, classification, expectedClassification: target === logged ? "logged" : "coalesced", keyDrained, refusedBacklog: refuseUntilInput };
  KEYWAIT_PROOFS.set(result, proof);
  console.log(JSON.stringify({ scope: "real WK known-byte/API-boundary measurement", line, ...proof, programmeEntries: entered, makeA: make.a, release, acceptedDataWrites: attempts.filter(a => a.accepted).length, refusedDataWrites: attempts.filter(a => !a.accepted).length, returnedKey: session.returnedKey, text: m.text(m.mark), notices: { pending: (m.text(m.mark).match(/Write pending/g) ?? []).length, clear: (m.text(m.mark).match(/Cache clear/g) ?? []).length, error: (m.text(m.mark).match(/Write error/g) ?? []).length }, initialUsedAllocations: [...initialUsed], newAllocations: [...allocated], F1CallerSP: f1CallerSP, GETCHARSP: getcharSP, acknowledgements: acknowledgements.map(a => ({ record: a.record, a: a.a, cr: a.cr, block: a.block })), input: Array.from(input), beforeF1Entry: { queue: state.queue, missing: beforeEntry.missing, CPEND: state.pending, CANY: state.any, cardSHA256: beforeEntry.cardSHA256 }, FNCIN: { queue: body.state.queue, missing: body.missing, cardSHA256: body.cardSHA256 }, keyWait: { queue: atWait.state.queue, missing: atWait.missing, cardSHA256: atWait.cardSHA256 }, ...result }));
  return result;
}

function correctWriteClass(result) {
  const proof = KEYWAIT_PROOFS.get(result); assert.ok(proof);
  return proof.classification === proof.expectedClassification;
}

function expectedWriteClass(result) {
  assert.equal(correctWriteClass(result), true, "write class follows the independent logged/target case");
}

// Card writes from the launch: the make's directory and the data blocks.
// The logged drive's last block, full, is written at F1's entry; another
// drive's pending block is held there and written by the console read.
const COOPERATIVE = { logged: { before: 9, waiting: 9 }, coalesced: { before: 8, waiting: 9 } };
const cooperative = (result) => COOPERATIVE[KEYWAIT_PROOFS.get(result).classification];


test("S2-3 logged A: behind, B: through", () => {
  const a = keyWait("A:WK A:W.DAT"), b = keyWait("A:WK B:W.DAT");
  expectedWriteClass(a); expectedWriteClass(b);
  assert.deepEqual(a, cooperative(a), "logged A work is serviced before the real F1 body");
  assert.deepEqual(b, cooperative(b), "nonlogged B work is serviced by the console read before the key wait");
});

/** The rows of a program's own drives, logged on A:: C: by its FCB, C: by BDOS 14, and 0004h set to B: before writing B:. */

/** Logged on LOGGED, a program writes a record into A:T.DAT's first block and waits at BDOS 1: whether the record is in the card image then. */
const same = (a, b) => Buffer.compare(Buffer.from(a), Buffer.from(b)) === 0;

/** Close a genuine off-logged backlog, observing the first metadata publication. */
function directoryLast({ bare, recover, rom }) {
  const symbols = (rom ?? romFor()).symbols, main = symbols.get("MAINLOOP");
  const p2 = Uint8Array.from([0x1e, 0xfe, 0x0e, 45, 0xcd, 5, 0, 0x11, 0, 0x40, 0x0e, 16, 0xcd, 5, 0, 0x32, 0, 0x41, 0xc3, lo(main), hi(main)]);
  const session = wkSession("A:WK B:W.DAT", { rom, logged: "B", bare, pre: [0x1e, 0xff, 0x0e, 45, 0xcd, 5, 0], refuseUntilInput: true, jp: true, saveFCB: 0x4000, files: { "P2.COM": p2 } });
  const { m, sym, image, expected, original, snapshot, attempts, inputOwner } = session;
  const held = label => {
    const cut = snapshot(label);
    assert.equal(session.holding, true); assert.deepEqual(image, original);
    assert.deepEqual(cut.state.entries.map(e => e.block), [...expected.keys()]); assert.deepEqual(cut.missing, [...expected.keys()]);
    assert.equal(cut.state.queue.length, 8); assert.deepEqual([cut.state.pending, cut.state.any], [0, 1]);
    assert.ok(attempts.length > 0 && attempts.every(a => !a.accepted)); return cut;
  };
  inputOwner(); held("close prefix FNCIN");
  assert.deepEqual(Array.from({ length: 3 }, (_, i) => m.read(sym.get("FNCIN") + 3 + i)), [0xcd, lo(sym.get("GETCHAR")), hi(sym.get("GETCHAR"))]);
  m.runUntil(() => m.pc === sym.get("GETCHAR"), 100_000_000, "close prefix GETCHAR");
  inputOwner(); assert.equal(m.cpu.cpu.sp, sym.get("STKTOP") - 4); assert.equal(word(m, m.cpu.cpu.sp), sym.get("FNCIN") + 6);
  m.runUntil(() => m.pc >= sym.get("CINLP") && m.pc < sym.get("CINWE"), 100_000_000, "close prefix owned serial input");
  inputOwner(); assert.equal(m.cpu.cpu.sp, sym.get("STKTOP") - 4); assert.equal(word(m, m.cpu.cpu.sp), sym.get("FNCIN") + 6);
  held("close prefix wait"); m.type("x");
  m.runUntil(() => m.pc === main, 400_000_000, "real copy-FCB and JP MAINLOOP");
  publicContext(m); assert.equal(session.returnedKey, 1);
  const fcb = session.acknowledgements.at(-1).fcb;
  assert.deepEqual(Uint8Array.from({ length: 36 }, (_, i) => m.read(0x4000 + i)), fcb);
  held("after actual saved FCB");
  const beforePrompts = countedPrompts(m, { bare });
  m.runUntil(() => beforePrompts.ready() && m.text(m.mark).endsWith("B:WORK>"), 400_000_000, "actual B input while data remains refused");
  held("B input before drive change"); const bOwner = { ...beforePrompts.owner, pc: m.pc };
  const bInputId = beforePrompts.count; m.type("A:\r");
  m.runUntil(() => beforePrompts.ready() && beforePrompts.owner.id > bInputId && m.text(m.mark).endsWith("A:SYSTEM>"), 400_000_000, "actual A input after failed private flush");
  held("A input after refused drive change");
  assert.equal(m.read(sym.get("BOOTDRV")), 0); assert.equal(m.read(sym.get("DEFDRV")), 0);
  const aOwner = { ...beforePrompts.owner, pc: m.pc };
  beforePrompts.stop(); m.step = session.step;
  const fs = volume(original, "B"), file = fs.find("W.DAT");
  assert.equal(file.entries.length, 1); assert.equal(file.records, 0);
  const extent = new Uint8Array(20); extent[3] = 32;
  for (const [slot, allocation] of session.allocated) { extent[4 + 2 * slot] = lo(allocation); extent[5 + 2 * slot] = hi(allocation); }
  assert.deepEqual(fcb.slice(12, 32), extent, "known extent and free validated allocation map supply metadata independently");
  const descriptor = findVolume(parseContainer(original), "B"), entryOffset = file.entries[0].index * 32;
  const directoryBlock = descriptor.start + Math.floor(entryOffset / 512), within = entryOffset % 512;
  assert.ok(directoryBlock >= descriptor.start && directoryBlock < descriptor.start + fs.g.dirBlocks * fs.blockBytes / 512);
  const directoryPayload = original.slice(directoryBlock * 512, (directoryBlock + 1) * 512);
  directoryPayload.set(extent, within + 12);
  const expectedFile = new Uint8Array(4096); for (let record = 0; record < 32; record++) expectedFile.set(session.input, record * 128);
  let firstPublication = null;
  session.registerDirectory({ block: directoryBlock, payload: directoryPayload, observe: event => {
    assert.equal(firstPublication, null); assert.equal(event.recordsBefore, 0); assert.equal(event.recordsAfter, 32);
    const data = volume(image, "B").read("W.DAT"); assert.equal(data.length, 4096);
    firstPublication = { ...event, namedDataComplete: same(data, expectedFile) };
    assert.equal(firstPublication.namedDataComplete, event.missingBefore.length === 0);
  } });
  const finalPrompts = countedPrompts(m, { bare, errorMode: 0xfe });
  const rootStep = m.step.bind(m); let p2Entries = 0, p2SP, closeCaller = null, release = null, closeA = null, byClose = null;
  m.step = () => {
    if (m.pc === 0x100) {
      publicContext(m); assert.equal(++p2Entries, 1); p2SP = m.cpu.cpu.sp;
      assert.deepEqual(Uint8Array.from({ length: p2.length }, (_, i) => m.read(0x100 + i)), p2);
    }
    if (p2Entries && m.pc === 0x107) { publicContext(m); assert.equal(m.cpu.cpu.sp, p2SP); assert.equal(m.cpu.cpu.a, 0); assert.equal(m.read(sym.get("ERRMODE")), 0xfe); }
    if (p2Entries && m.pc === sym.get("BENTRY") && m.cpu.cpu.c === 16) {
      publicContext(m); assert.equal(closeCaller, null); assert.equal(m.cpu.cpu.sp, p2SP - 2); assert.equal(word(m, m.cpu.cpu.sp), 0x10f);
      assert.equal(m.cpu.cpu.d << 8 | m.cpu.cpu.e, 0x4000);
      assert.deepEqual(Uint8Array.from({ length: 36 }, (_, i) => m.read(0x4000 + i)), fcb);
      closeCaller = m.cpu.cpu.sp;
    }
    if (p2Entries && m.pc === sym.get("FNCLSE")) {
      assert.notEqual(closeCaller, null); assert.equal(release, null);
      assert.ok(m.classicBankIn); assert.equal(m.read(sym.get("HKDEP")), 1); assert.equal(m.read(sym.get("HKBUSY")), 0);
      assert.equal(word(m, sym.get("OLDSP")), closeCaller); assert.equal(word(m, closeCaller), 0x10f);
      assert.equal(m.cpu.cpu.sp, sym.get("STKTOP") - 2); assert.equal(word(m, m.cpu.cpu.sp), sym.get("RETA"));
      assert.equal(m.read(sym.get("CURDRV")), 1); assert.equal(m.read(sym.get("BOOTDRV")), 0); assert.equal(m.read(sym.get("DEFDRV")), 0);
      assert.equal(word(m, sym.get("DPHPTR")), sym.get("DPHTAB") + 16);
      const cut = held("FNCLSE after ordinary entry still refused");
      release = { pc: m.pc, callerSP: closeCaller, queue: cut.state.queue, missing: cut.missing, cardSHA256: cut.cardSHA256, refusals: attempts.length, recover };
      if (recover) session.releaseCard();
    }
    if (p2Entries && m.pc === 0x10f) { publicContext(m); assert.equal(m.cpu.cpu.sp, p2SP); assert.equal(closeA, null); closeA = m.cpu.cpu.a; byClose = attempts.filter(a => a.accepted).length; }
    return rootStep();
  };
  m.type("A:P2\r");
  // A cache notice prints after any BDOS call's housekeeping, so it may fall
  // between two of the prompt's characters (A:, Cache clear, SYSTEM>), as it
  // could between the old prompt's A and >. The prompt is judged without it.
  const unNoticed = (t) => t.replace(/\r\n(Cache clear|Write pending|Write error)\r\n/g, "");
  m.runUntil(() => finalPrompts.ready() && unNoticed(finalPrompts.owner.textAtEntry).endsWith("A:SYSTEM>"), 400_000_000, "actual A input after close returned");
  const finalOwner = { ...finalPrompts.owner, pc: m.pc }; m.step = session.step;
  assert.equal(p2Entries, 1); assert.ok(release); assert.notEqual(closeA, null); assert.equal(m.read(0x4100), closeA);
  const final = snapshot("after close actual input");
  if (recover) {
    assert.equal(closeA, file.entries[0].index % 4); assert.ok(firstPublication);
    assert.equal(final.state.queue.length, 0); assert.deepEqual(final.missing, []);
    assert.deepEqual(volume(image, "B").read("W.DAT"), expectedFile);
    const expectedCard = Uint8Array.from(original); for (const [block, payload] of expected) expectedCard.set(payload, block * 512); expectedCard.set(directoryPayload, directoryBlock * 512);
    assert.deepEqual(image, expectedCard);
  } else {
    assert.equal(closeA, 0xff); assert.equal(firstPublication, null); held("failed close preserves acknowledged ownership");
    assert.match(m.text(m.mark), /Bdos Err On B: Bad Sector/);
  }
  assert.deepEqual(volume(image, "B").verify(), []); assert.deepEqual(m.violations, []);
  assert.doesNotMatch(m.text(m.mark), /Disk reset failed|Write lost/);
  console.log(JSON.stringify({ scope: "real WK first directory publication", bare, recover, programmeEntries: session.entered, p2Entries, acknowledgements: session.acknowledgements.map(a => ({ record: a.record, a: a.a, cr: a.cr, block: a.block })),
    initialUsedAllocations: [...session.initialUsed], newAllocations: [...session.allocated], input: Array.from(session.input), bOwner, aOwner, finalOwner, release,
    directoryBlock, directoryPayloadSHA256: createHash("sha256").update(directoryPayload).digest("hex"), closeA, byClose, firstPublication,
    accepted: attempts.filter(a => a.accepted).map(a => ({ kind: a.kind, block: a.block })), refusedAttempts: attempts.filter(a => !a.accepted).length,
    final: { queue: final.state.queue, missing: final.missing, cardSHA256: final.cardSHA256 }, text: m.text(m.mark) }));
  return { closeA, byClose, firstPublication, records: volume(image, "B").find("W.DAT").records };
}

// The bare prompt's drive change. SHELL.COM submits A: through function 47,
// whose warm boot meets the refused flush and drops the line, as
// docs/recovery.md says: the drive change these rows observe is the CCP's.
test("S2-4 directory last after a failed drive change", () => {
  const result = directoryLast({ bare: true, recover: true });
  assert.equal(result.firstPublication.namedDataComplete, true, "the first published entry names only complete known data");
  assert.equal(result.records, 32); assert.equal(result.byClose, 9, "eight known data blocks and the directory entry complete before close returns");
});

/** Observe actual bare or shell command input without consuming a key. */
function countedPrompts(m, { bare, errorMode = 0xff }) {
  const sym = m.symbols;
  const shellInput = COM.LBUF;
  const expectedInputSP = bare ? sym.get("CSTKTOP") - 2 : COM.STKTOP - 2; // SHELL.COM's stack, in the TPA
  const expectedInputBuffer = bare ? sym.get("CMDBUF") : shellInput;
  assert.equal(transient(m), !bare, "SHELL.COM selected, or the bare prompt");
  assert.equal(word(m, sym.get("FNTAB") + 20), sym.get("FNLINE"));
  let inputCall = null, inputCalls = 0;
  const observeStep = m.step.bind(m);
  m.step = () => {
    if (m.pc === sym.get("BENTRY") && m.cpu.cpu.c === 10) {
      publicContext(m); assert.equal(m.cpu.cpu.sp, expectedInputSP);
      const back = word(m, m.cpu.cpu.sp), buffer = m.cpu.cpu.d << 8 | m.cpu.cpu.e;
      assert.equal(buffer, expectedInputBuffer);
      assert.deepEqual(Array.from({ length: 5 }, (_, i) => m.read(back - 5 + i)), [0x0e, 10, 0xcd, 5, 0]);
      if (bare) {
        assert.equal(m.read(back), 0x18);
        const displacement = m.read(back + 1);
        assert.equal((back + 2 + (displacement < 128 ? displacement : displacement - 256)) & 0xffff, sym.get("MLGOT"));
      } else {
        // SHELL.COM is loaded for each prompt, so its code is read at the call.
        assert.equal(back, COM.TYPED + 14);
        assert.deepEqual(Array.from({ length: 14 }, (_, i) => m.read(COM.TYPED + i)),
          [0xcd, lo(COM.PROMPT), hi(COM.PROMPT), 0x11, lo(shellInput), hi(shellInput), 0x3e, 127, 0x12, 0x0e, 10, 0xcd, 5, 0], "SHELL.COM's line read");
      }
      inputCall = { id: ++inputCalls, sp: m.cpu.cpu.sp, back, buffer, entered: false, textAtEntry: m.text(m.mark) };
    }
    if (inputCall && !inputCall.entered && m.pc === sym.get("FNLINE")) {
      assert.equal(word(m, sym.get("OLDSP")), inputCall.sp); assert.equal(word(m, inputCall.sp), inputCall.back);
      assert.equal(m.cpu.cpu.d << 8 | m.cpu.cpu.e, inputCall.buffer);
      assert.equal(m.read(sym.get("HKDEP")), 1); assert.equal(m.read(sym.get("HKBUSY")), 0);
      inputCall.entered = true;
    }
    return observeStep();
  };
  const ownedPrompt = () => inputCall?.entered && m.classicBankIn && m.ready() && m.pc >= sym.get("CINLP") && m.pc < sym.get("CINWE") &&
    m.read(sym.get("ERRMODE")) === errorMode && m.read(sym.get("HKDEP")) === 1 && m.read(sym.get("HKBUSY")) === 0 &&
    word(m, sym.get("OLDSP")) === inputCall.sp && word(m, inputCall.sp) === inputCall.back && m.lineBuf === inputCall.buffer;
  return { ready: ownedPrompt, get count() { return inputCalls; }, get owner() { return inputCall; }, stop() { m.step = observeStep; } };
}

/** A real refused WK backlog survives through JP MAINLOOP and a drive change. */

