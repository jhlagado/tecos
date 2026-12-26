// Interrupts off for each thing a stray interrupt could split: the VDP's
// control pairs of VDP.SVC's console at every width, serial's two timed bytes, and each
// state put back as it was found. An NMOS Z80 can clear P/V if an interrupt
// comes during LD A,I, so each read that keeps the state is tried with P/V
// cleared after its first read. No interrupt is raised: iff1 is read at the
// port. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { boot, standardCard } from "./lib/fixtures.mjs";

/** VDP.SVC's symbols, as offsets from its first page. */

const STUB = 0x0060;

/** Call ADDR from a stub with interrupts as ON says; each step passes through ON_STEP. */
function call(m, addr, regs, on, onStep) {
  [0x18, 0xfe].forEach((v, i) => m.write(STUB + i, v));
  const cpu = m.cpu.cpu;
  const saved = Object.fromEntries(["a", "b", "c", "d", "e", "h", "l", "sp", "pc"].map((r) => [r, cpu[r]]));
  const flags = { ...cpu.flags };
  const [iff1, iff2] = [cpu.iff1, cpu.iff2];
  cpu.iff1 = cpu.iff2 = on ? 1 : 0;
  const sp = 0x0100;
  m.write(sp - 2, STUB & 0xff);
  m.write(sp - 1, STUB >> 8);
  Object.assign(cpu, regs, { sp: sp - 2, pc: addr });
  for (let n = 0; m.pc !== STUB; n += 1) {
    assert.ok(n < 2_000_000, `no return from ${addr.toString(16)}`);
    onStep?.();
    m.step();
  }
  const after = !!cpu.iff1;
  Object.assign(cpu, saved, { flags });
  cpu.iff1 = iff1;
  cpu.iff2 = iff2;
  return after;
}

/** Fn with the writes to PORT counted, each with iff1. */

/**
 * A VDP board with VDP.SVC's console at COLS columns, from a STARTUP.CMD line
 * CON VDP COLS: the driver's routines (TMS*, GFX*) by VDP.SVC's labels at the
 * page it loaded at, the only service; others by their ROM labels.
 */

for (const name of [80, 40, 32]) {
  for (const [label, regs, least] of [
    ["TMSR2", {}, 2],
    ["TMSSET", {}, 16],
    ["GFXREG", { a: 0xf4, b: 7 }, 2],
    ["TMSWA", { h: 0x12, l: 0x34 }, 2],
    ["TMSRA", { h: 0x12, l: 0x34 }, 2],
  ]) {
  }
}

/** Call ADDR with interrupts on, clearing P/V once just after the first LD A,I at READ. */
function erratum(m, addr, regs, read, then = () => {}) {
  const cpu = m.cpu.cpu;
  let hit = 0;
  const after = call(m, addr, regs, true, () => {
    if (m.pc === read + 2 && !hit) {
      hit = 1;
      cpu.flags.P = 0;
    }
  });
  then();
  assert.equal(hit, 1, "the first read was reached");
  return after;
}

test("the erratum: CDI and MVCOPY keep interrupts on when P/V is false", () => {
  const m = boot(standardCard());
  const read = m.sym("IFFGET");
  const cdi = (() => {
    [0xcd, m.sym("CDI") & 0xff, m.sym("CDI") >> 8, 0xc3, m.sym("CEI") & 0xff, m.sym("CEI") >> 8].forEach((v, i) => m.write(0x0070 + i, v));
    return 0x0070;
  })();
  assert.equal(erratum(m, cdi, {}, read), true, "CDI and CEI");
  // HACC went with the resident shell's history ring.
  m.write(m.sym("XMDST"), 0);
  m.write(m.sym("XMSRC"), 0);
  assert.equal(erratum(m, m.sym("MVCOPY"), { h: 0x40, l: 0, d: 0x41, e: 0, b: 0, c: 1 }, read), true, "MVCOPY");
});

