// Cooperative housekeeping: real SPI writes/refusals against seeded cache
// blocks, API context, notices and guest stops. Direct cache setup establishes
// private starting state; final bytes come from the emulated card backend.
// Synthetic RETN NMI probes cover admitted classic-bank points only.
// Guest-stop files already have directory metadata: those tests establish
// record-data persistence, not durability of an unclosed newly created file.

import { test } from "node:test";
import assert from "node:assert/strict";
import { Machine } from "./lib/machine.mjs";
import { GLCD_SVC, VDP_SVC, TEST_CLOCK, romFor, volume } from "./lib/fixtures.mjs";
import { createContainer, parseContainer, findVolume } from "../tools/lib/container.mjs";

const word = (m, a) => m.read(a) | m.read(a + 1) << 8, lba = (m) => [0, 1, 2, 3].reduce((n, i) => n + m.read(m.sym("SDLBA") + i) * 256 ** i, 0);
function fixture(opts = {}) {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
    { geometry: "G1M", label: "SOURCE", mount: "C" },
    { geometry: "G1M", label: "DEMOS", mount: "D" },
    { geometry: "G1M", label: "GAMES" }
  ], { drives: 4 });
  const { rom, symbols } = romFor(), fs = volume(image, "A");
  // The LCD's console is the ROM's; the VDP's is VDP.SVC and the GLCD's
  // GLCD.SVC, loaded at startup.
  if (opts.matrix && opts.tms) fs.write("VDP.SVC", VDP_SVC);
  if (opts.matrix && opts.tms) fs.write("STARTUP.CMD", Buffer.from("VDP.SVC\r\n"));
  else if (opts.matrix && opts.glcd) fs.write("GLCD.SVC", GLCD_SVC);
  if (opts.matrix && opts.glcd && !opts.tms) fs.write("STARTUP.CMD", Buffer.from("GLCD.SVC\r\n"));
  fs.write("HOLD.COM", Uint8Array.of(24, 254));
  const m = new Machine({ rom, symbols, sdImage: image, ram96: true, glcd: false, ...opts, clock: TEST_CLOCK });
  m.runUntil(() => m.ready(), 8e8, "bare prompt");
  if (opts.matrix) {
    m.type("HOLD");
    m.enqueueInput("\r", "matrix");
    m.runUntil(() => {
      m.pumpInput();
      return m.pc === 256;
    }, 8e8, "real transient entry");
    assert.ok(m.pending.length === 0 || m.pending[0].up, "matrix Return released");
    m.pending = [];
  } else {
    m.type("HOLD\r");
    m.runUntil(() => m.pc === 256, 8e8, "real transient entry");
  }
  assert.equal(m.read(m.sym("HKDEP")), 0, "prompt input returned before transient entry");
  const base = findVolume(parseContainer(image), "GAMES").start + 16;
  const failed = /* @__PURE__ */ new Set(), commits = [], attempts = [], stack = { deepest: 0, callerDeepest: 0 }, stats = { workerEntries: 0, maxDepth: 0, nmiRequests: 0, nmiEntries: 0 };
  const commit = m.sd.commitWrite.bind(m.sd);
  m.sd.commitWrite = () => {
    const block = m.sd.writeState.start / 512;
    const success = !failed.has(block);
    commits.push({ block, success });
    if (success) return commit();
    m.sd.writeState = null;
    m.sd.pendingResponse = [13, 255];
    m.sd.delayBytes = 1;
  };
  let irqLow = m.sym("HKSTKT");
  if (opts.nmi) {
    m.write(102, 237);
    m.write(103, 69);
  }
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === 102) stats.nmiEntries++;
    if (m.pc === m.sym("HKWORK")) {
      assert.equal(m.read(m.sym("HKBUSY")), 0, "worker never recursively enters");
      stats.workerEntries++;
    }
    if (m.classicBankIn) stats.maxDepth = Math.max(stats.maxDepth, m.read(m.sym("HKDEP")));
    if (m.pc === m.sym("SDWRITE")) attempts.push(lba(m));
    const sp = m.cpu.cpu.sp & 65535;
    if (sp >= 24320 && sp <= 24576) stack.callerDeepest = Math.max(stack.callerDeepest, 24576 - sp);
    if (sp >= m.sym("HKSTKB") && sp <= m.sym("HKSTKT")) stack.deepest = Math.max(stack.deepest, m.sym("HKSTKT") - sp);
    const result = step();
    const after = m.cpu.cpu.sp & 65535;
    if (opts.nmi && m.classicBankIn && m.pc !== 102 && m.pc !== 103 && after >= m.sym("HKSTKB") && after < irqLow) {
      irqLow = after;
      m.tec1g.applyKey(0);
      stats.nmiRequests++;
    }
    return result;
  };
  m.write(m.sym("HKGRD"), 211);
  m.write(m.sym("HKGRD") + 1, 108);
  const call = (address, regs = {}) => {
    const c = m.cpu.cpu;
    [205, address & 255, address >> 8, 24, 254].forEach((b, i) => m.write(12288 + i, b));
    Object.assign(c, { pc: 12288, sp: 24576 }, regs);
    const start = m.cycles;
    m.runUntil(() => {
      m.pumpInput();
      return m.pc === 12291;
    }, 4e8, "probe return");
    assert.equal(c.sp & 65535, 24576, "balanced caller stack");
    assert.equal(m.read(m.sym("HKGRD")), 211);
    assert.equal(m.read(m.sym("HKGRD") + 1), 108);
    assert.deepEqual(m.violations, []);
    return { cycles: m.cycles - start, a: c.a, flags: { ...c.flags } };
  };
  const queue = () => Array.from({ length: m.read(m.sym("HKCNT")) }, (_, i) => m.read(m.sym("HKQ") + i));
  const seed = (line, block, value) => {
    assert.ok(!queue().includes(line), "clean slot for a new block");
    const e = m.expand[1];
    e.fill(value, line * 512, (line + 1) * 512);
    for (let i = 0; i < 4; i++) e[m.sym("CTAB") - 32768 + line * 4 + i] = Math.floor(block / 256 ** i) & 255;
    call(m.sym("CDSET"), { a: line, d: 97, e: 114 });
    assert.deepEqual([m.cpu.cpu.d, m.cpu.cpu.e], [97, 114]);
  };
  const api = (fn = 25) => call(5, { c: fn });
  const bytes = (block) => image.slice(block * 512, (block + 1) * 512);
  return { m, image, base, failed, commits, attempts, stack, stats, call, queue, seed, api, bytes };
}
test("RIG4/5 refused metadata remains unpublished and is reported as an error", () => {
  const r = fixture();
  r.seed(5, r.base, 77);
  r.seed(17, r.base + 1, 66);
  const before = Uint8Array.from(r.bytes(r.base + 1));
  r.failed.add(r.base + 1);
  const mark = r.m.output.length;
  r.call(r.m.sym("CDI"));
  const result = r.call(r.m.sym("CWB3"), { c: 17 });
  r.call(r.m.sym("CEI"));
  assert.equal(result.flags.Z, 0);
  assert.deepEqual(r.attempts, [r.base, r.base + 1]);
  assert.equal(r.queue().length, 0);
  assert.ok(r.bytes(r.base).every((b) => b === 77));
  assert.deepEqual(r.bytes(r.base + 1), before);
  assert.equal(r.m.read(r.m.sym("HKERR")), 1);
  assert.equal(r.api(12).a, 34);
  assert.match(r.m.text(mark), /Write error/);
  assert.doesNotMatch(r.m.text(mark), /Cache clear/);
  assert.deepEqual(r.bytes(r.base + 1), before);
  assert.equal(r.attempts.length, 2);
});
for (const [name, opts, mode] of [["LCD", { matrix: true, nmi: true }, 3], ["GLCD", { matrix: true, glcd: true, nmi: true }, 3], ["VDP", { matrix: true, tms: true, nmi: true }, 1]]) {
  test("RIG4/5 " + (name + " notice with synthetic RETN NMI and hook allowance"), () => {
    const r = fixture(opts);
    assert.equal(r.m.read(r.m.sym("CONMOD")), mode);
    r.seed(0, r.base, 73);
    r.failed.add(r.base);
    const mark = r.m.output.length;
    assert.equal(r.api(12).a, 34);
    assert.match(r.m.text(mark), /Write pending/);
    r.failed.clear();
    assert.equal(r.api(12).a, 34);
    assert.match(r.m.text(mark), /Cache clear/);
    assert.ok(r.stats.nmiEntries > 0);
    assert.ok((r.stack.deepest + 12) * 4 <= 56 * 3, `sampled NMI depth ${r.stack.deepest} plus existing BIOS-hook allowance`);
  });
}
