// The ROM's two card payload loops, SDRBLK and SDWBLK (KG-CL1): the SPI
// waveform at port FDh, the registers they keep, no stack use while EXPAND 1
// is mapped, the bytes in both banks and the cost. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { randomBytes } from "node:crypto";
import { Machine } from "./lib/machine.mjs";
import { TEST_CLOCK, romFor, standardCard } from "./lib/fixtures.mjs";

const MOSI = 1, CLK = 2, CS = 4, LATEXP = 4;
const LBA = 0x1f00; // a block inside the standard card's volumes
const LOW = 0x2000; // a buffer below the banks
const HIGH = 0x9000; // one in EXPAND 1's cache lines

function booted() {
  const m = new Machine({ ...romFor(), sdImage: standardCard(), clock: TEST_CLOCK });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first prompt");
  return m;
}

/**
 * Call SDREAD or SDWRITE on LBA at HL in bank XB, holding every port access
 * and the stack in the payload loop LOOP to the gate. The loop's cost a byte.
 */
function transfer(m, routine, loop, hl, xb) {
  const cpu = m.cpu.cpu;
  const latch = m.read(m.sym("LATCHV"));
  [0, 1, 2, 3].forEach((i) => m.write(m.sym("SDLBA") + i, (LBA >>> (8 * i)) & 0xff));
  m.write(m.sym("SDXB"), xb);
  const saved = { pc: cpu.pc, sp: cpu.sp, iff1: cpu.iff1, iff2: cpu.iff2 };
  m.write(0x0ffe, 0x00);
  m.write(0x0fff, 0x0f);
  const keeps = { ix: 0x1234, iy: 0x5678, i: 0x3b, b_prime: 0x11, c_prime: 0x22, d_prime: 0x33, e_prime: 0x44, h_prime: 0x55, l_prime: 0x66, a_prime: 0x77 };
  Object.assign(cpu, { sp: 0x0ffe, pc: m.sym(routine), h: hl >> 8, l: hl & 0xff, iff1: 0, iff2: 0, ...keeps });

  const hw = m.cpu.hardware;
  const { ioRead, ioWrite } = hw;
  let inside = null; // { sp, start, mapped }
  let bus = 0, rises = 0, samples = 0, cost;
  hw.ioWrite = (port, value) => {
    if (inside) {
      if ((port & 0xff) === 0xff) {
        inside.latch = value;
        inside.mapped = value !== latch ? cpu.sp : null;
      }
      if ((port & 0xff) === 0xfd) {
        assert.equal(value & CS, 0, "CS stays low");
        if (bus & CLK) assert.ok(!(value & CLK), "the clock falls before anything else");
        if (value & CLK) {
          rises += 1;
          assert.equal(value & MOSI, bus & MOSI, "MOSI was set with the clock low and holds at the rising edge");
        }
      }
    }
    if ((port & 0xff) === 0xfd) bus = value;
    return ioWrite(port, value);
  };
  hw.ioRead = (port) => {
    if (inside && (port & 0xff) === 0xfd) {
      samples += 1;
      assert.ok(bus & CLK, "MISO is sampled with the clock high");
    }
    return ioRead(port);
  };
  try {
    const at = m.sym(loop);
    for (let n = 0; m.pc !== 0x0f00; n += 1) {
      assert.ok(n < 200_000, "the transfer ends");
      if (m.pc === at) {
        inside = { latch: null, sp: cpu.sp, start: m.cycles, hl: (cpu.h << 8) | cpu.l };
      } else if (inside && cpu.sp === inside.sp + 2) {
        cost = (m.cycles - inside.start) / 512;
        assert.equal(((cpu.h << 8) | cpu.l) - inside.hl, 512, "HL advances 512");
        assert.equal(bus & (CLK | CS), 0, "the clock and CS are low at return");
        assert.equal(inside.latch, latch, "the latch is LATCHV again");
        inside = null;
      }
      m.step();
      if (inside?.mapped) assert.equal(cpu.sp, inside.mapped, "no stack use in the mapped loop");
    }
  } finally {
    Object.assign(hw, { ioRead, ioWrite });
  }
  for (const [r, v] of Object.entries(keeps)) assert.equal(cpu[r], v, `${r} is kept`);
  assert.equal(cpu.sp, 0x1000);
  assert.equal(cpu.a, 0, "no error");
  assert.equal(rises, 4096, "4,096 rising clocks");
  if (loop === "SDRBLK") assert.equal(samples, 4096, "one sample a clock");
  m.write(m.sym("SDXB"), 0);
  Object.assign(cpu, saved);
  return cost;
}

const bank = (m, xb, at) => (xb ? { buf: m.banks[0], at: at - 0x8000 } : { buf: m.cpu.hardware.memory, at });

for (const [xb, at, where] of [[0, LOW, "the program's view"], [LATEXP, HIGH, "an EXPAND 1 cache line"]]) {
  test(`a block written from and read into ${where} matches, and the loops keep the gate`, () => {
    const m = booted();
    const data = randomBytes(512);
    const { buf, at: o } = bank(m, xb, at);
    buf.set(data, o);
    const write = transfer(m, "SDWRITE", "SDWBLK", at, xb);
    assert.deepEqual(Buffer.from(m.sdImage ? m.sdImage.subarray(LBA * 512, LBA * 512 + 512) : m.sd.image.subarray(LBA * 512, LBA * 512 + 512)), data, "the card holds the bytes");
    buf.fill(0, o, o + 512);
    const read = transfer(m, "SDREAD", "SDRBLK", at, xb);
    assert.deepEqual(Buffer.from(buf.subarray(o, o + 512)), data, "the bytes come back");
    assert.ok(write <= 365, `${write} T a byte to write`);
    assert.ok(read <= 400, `${read} T a byte to read`);
  });
}

/** Change the first FROM after LABEL in the machine's ROM to TO. */
function patch(m, label, from, to) {
  const mem = m.cpu.hardware.memory;
  const at = Buffer.from(mem).indexOf(Buffer.from(from), m.sym(label));
  assert.ok(at > 0 && at < m.sym(label) + 160, "the bytes to change");
  mem.set(to, at);
}

test("mutant: a push in the mapped read loop is caught", () => {
  const m = booted();
  patch(m, "SDRB2", [0xdd, 0x2d], [0xe5, 0xe1]); // dec ixl to push hl, pop hl
  assert.throws(() => transfer(m, "SDREAD", "SDRBLK", HIGH, LATEXP), /no stack use in the mapped loop/);
});

test("mutant: MOSI changing as the clock rises is caught", () => {
  const m = booted();
  m.cpu.hardware.memory[LOW] = 0x55;
  patch(m, "SDWBLK", [0x11, 0x02, 0x02], [0x11, 0x03, 0x02]); // e = 3: MOSI rises with the clock
  assert.throws(() => transfer(m, "SDWRITE", "SDWBLK", LOW, 0), /MOSI was set with the clock low/);
});
