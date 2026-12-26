// The hardware services through TEC_SVC, called directly at the A> prompt with the
// arguments in the registers and a return address on a stack in the TPA.
// Every write below that stack counts towards the hardware service's stack depth.
// Emulator evidence; the depths go to build/hwsvc-stacks.json.

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdirSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { ABI, ROOT, boot, romFor, standardCard } from "./lib/fixtures.mjs";

const HWSVC = romFor().symbols.get("TEC_SVC");
// The hardware selectors; 1, 4, 5, 7 and 8 are retired (ABI 6.2) and refuse.
const HW = { INFO: ABI.TN_INFO, DIGIT: 1, LCD: ABI.TN_LCD, VIDEO: ABI.TN_VIDEO, TONE: 4, JOY: 5, KEYS: ABI.TN_KEYS, PUTAT: 7, RTC: 8 };
const BACK = 0x0f00; // the sentinel return address
const STACK = 0x1000; // the caller's stack top
const BUF = 0x2000; // argument and result buffers
const depths = {};

/** Call hardware service c with the registers given; returns the registers, the flags,
 *  the T-states it took and the bytes of stack it used. */
function svc(m, c, { a = 0, b = 0, de = 0, hl = 0, entry = HWSVC } = {}, maxCycles = 20_000_000) {
  const cpu = m.cpu.cpu;
  const saved = { pc: cpu.pc, sp: cpu.sp };
  m.write(STACK - 2, BACK & 0xff);
  m.write(STACK - 1, BACK >> 8);
  Object.assign(cpu, { a, b, c, d: de >> 8, e: de & 0xff, h: hl >> 8, l: hl & 0xff, sp: STACK - 2, pc: entry });
  let low = STACK - 2;
  const write = m.cpu.hardware.memWrite;
  m.cpu.hardware.memWrite = (addr, value) => {
    if (addr >= STACK - 0x100 && addr < low) low = addr;
    write(addr, value);
  };
  const start = m.cycles;
  try {
    m.runUntil(() => m.pc === BACK, maxCycles, `hardware service ${c} returning`);
  } finally {
    m.cpu.hardware.memWrite = write;
  }
  const r = {
    a: cpu.a,
    b: cpu.b,
    de: (cpu.d << 8) | cpu.e,
    hl: (cpu.h << 8) | cpu.l,
    z: cpu.flags.Z,
    carry: cpu.flags.C,
    cycles: m.cycles - start,
    stack: STACK - 2 - low,
  };
  assert.equal(cpu.sp, STACK, `hardware service ${c} balances the stack`);
  depths[c] = Math.max(depths[c] ?? 0, r.stack);
  Object.assign(cpu, saved);
  return r;
}

const ok = (r) => {
  assert.equal(r.a, 0, "status 0");
  assert.equal(r.carry, 0, "carry clear");
  assert.equal(r.z, 1, "Z set");
};
const fails = (r, status) => {
  assert.equal(r.a, status, `status ${status}`);
  assert.equal(r.carry, 1, "carry set");
};
const bytes = (m, addr, n) => Array.from({ length: n }, (_, i) => m.read(addr + i));
const put = (m, addr, list) => list.forEach((v, i) => m.write(addr + i, v));

test("TN_LCMD records the modes the panel cannot report, and TN_LSAV saves and restores the LCD (ABI 6.3)", () => {
  const m = boot(standardCard());
  const lcd = m.tec1g.state.lcdCtrl;
  const command = b => ok(svc(m, ABI.TN_LCMD, { b }));
  const record = () => [m.read(m.sym("LCDEN")), m.read(m.sym("LCDCT")), m.read(m.sym("LCDSH"))];
  assert.deepEqual(record(), [0x06, 0x0c, 0], "cold boot's commands are recorded");
  command(0xc0);
  for (const c of [0x50, 0x51, 0x52]) ok(svc(m, ABI.TN_LBYTE, { b: c }));
  for (const b of [0x0f, 0x04, 0x1c, 0x1c, 0x18]) command(b);
  command(0x85);
  assert.deepEqual(record(), [0x04, 0x0f, 1], "decrement, cursor blinking, one place right");
  const text = Array.from(lcd.lcd);
  const saved = svc(m, ABI.TN_LSAV, { b: 0, hl: BUF });
  ok(saved);
  assert.equal(saved.hl, BUF + 81);
  assert.deepEqual(Array.from({ length: 80 }, (_, i) => m.read(BUF + i)), text, "the four rows");
  assert.equal(m.read(BUF + 80), 0x05, "the address");
  assert.ok(lcd.lcdEntryIncrement && lcd.lcdDisplayOn && !lcd.lcdCursorOn && !lcd.lcdCursorBlink);
  assert.equal(lcd.lcdDisplayShift, 0, "unshifted for the debugger");
  assert.deepEqual(record(), [0x04, 0x0f, 1], "the record keeps the program's modes");
  put(m, BUF + 200, Array.from("DEBUGGER SCREEN TEXT", (c) => c.charCodeAt(0)));
  ok(svc(m, ABI.TN_LCD, { b: 1, hl: BUF + 200 }));
  const back = svc(m, ABI.TN_LSAV, { b: 1, hl: BUF });
  ok(back);
  assert.deepEqual(Array.from(lcd.lcd), text, "the program's text again");
  assert.ok(!lcd.lcdEntryIncrement && lcd.lcdDisplayOn && lcd.lcdCursorOn && lcd.lcdCursorBlink);
  assert.equal(lcd.lcdDisplayShift, 1, "its shift replayed");
  assert.equal(lcd.lcdAddr & 0x7f, 0x05, "and its address");
  fails(svc(m, ABI.TN_LSAV, { b: 2, hl: BUF }), ABI.TN_EBAD);
});

test("character LCD commands, streams and busy timeouts use the TEC service vector", () => {
  const m = boot(standardCard());
  const lcd = m.tec1g.state.lcdCtrl;
  const command = b => svc(m, ABI.TN_LCMD, { b });
  ok(command(0x0f));
  assert.ok(lcd.lcdDisplayOn && lcd.lcdCursorOn && lcd.lcdCursorBlink);
  ok(command(0xc0));
  ok(svc(m, ABI.TN_LBYTE, { b: 0x41 }));
  put(m, BUF, [0x42, 0x43, 0, 0x58]);
  const text = svc(m, ABI.TN_LSTR, { hl: BUF });
  ok(text);
  assert.equal(text.hl, BUF + 2);
  assert.equal(String.fromCharCode(...lcd.lcd.slice(20, 23)), "ABC");
  for (const value of [0, 0x20, 0x38, 0x3f]) {
    const [result, writes] = outs(m, () => command(value));
    fails(result, ABI.TN_EBAD);
    assert.deepEqual(writes.filter(([port]) => port === 0x04), []);
  }
  ok(svc(m, ABI.TN_LWAIT));
  const read = m.cpu.hardware.ioRead;
  m.cpu.hardware.ioRead = port => (port & 0xff) === 0x04 ? 0x80 : read(port);
  try {
    for (const [service, args] of [
      [ABI.TN_LWAIT, {}], [ABI.TN_LCMD, { b: 0x0c }],
      [ABI.TN_LBYTE, { b: 0x58 }], [ABI.TN_LSTR, { hl: BUF }],
    ]) {
      const [result, writes] = outs(m, () => svc(m, service, args));
      fails(result, ABI.TN_EBAD);
      assert.deepEqual(writes.filter(([port]) => port === 0x04 || port === 0x84), []);
      if (service === ABI.TN_LSTR) assert.equal(result.hl, BUF);
    }
  } finally {
    m.cpu.hardware.ioRead = read;
  }
});

test("a RAM service hook can handle one selector and tail-chain the rest", () => {
  const m = boot(standardCard());
  const dispatch = bytes(m, HWSVC + 1, 2);
  const hook = 0x2200;
  // CP/M's return address is already on the stack. Catch INFO only.
  put(m, hook, [0x79, 0xb7, 0xc2, ...dispatch, 0x3e, 0xa5, 0xc9]);
  put(m, HWSVC + 1, [hook & 0xff, hook >> 8]);
  const intercepted = svc(m, HW.INFO);
  assert.equal(intercepted.a, 0xa5);
  assert.equal(intercepted.stack, 0);
  const forwarded = svc(m, ABI.TN_ASCII, { de: 0x24 });
  assert.equal(forwarded.a, 0x61);
  assert.equal(forwarded.carry, 0);
  fails(svc(m, HW.INFO, { entry: 0xc008 }), ABI.TN_EBAD);
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.ready(), 80_000_000, "the warm boot prompt");
  assert.deepEqual(bytes(m, HWSVC, 3), [0xc3, ...dispatch]);
  ok(svc(m, HW.INFO));
});

/** Port writes during fn(), as [port, value]. */
function outs(m, fn) {
  const seen = [];
  const io = m.cpu.hardware.ioWrite;
  m.cpu.hardware.ioWrite = (port, value) => {
    seen.push([port & 0xff, value & 0xff, m.cycles]);
    io(port, value);
  };
  try {
    return [fn(), seen];
  } finally {
    m.cpu.hardware.ioWrite = io;
  }
}

test("TN_ASCII translates printable matrix keys without consuming console input", () => {
  assert.equal(ABI.TN_ASCII, 21);
  const m = boot(standardCard());
  const latch = m.sym("LATCHV");
  const consoleState = ["KBLAST", "RXCHAR", "RXFULL"].map((name) => m.sym(name));
  m.write(consoleState[1], 0x51);
  m.write(consoleState[2], 0xff);
  const pending = consoleState.map((addr) => m.read(addr));
  const initialLatch = m.read(latch);
  const plain = " ,-./0123456789:;<=>";
  const shifted = '<_>?)!@#$%^&*( : +';
  const expected = (key, shift, caps) => {
    if (key === 13) return " ";
    if (key === 14) return shift ? '"' : "'";
    if (key >= 15 && key <= 32) return shift ? shifted[key - 15] : plain[key - 14];
    if (key >= 36 && key <= 61) return String.fromCharCode(key + (shift || caps ? 29 : 61));
    if (key === 63) return shift ? "|" : "\\";
    return null;
  };
  const [, ports] = outs(m, () => {
    for (const caps of [0, 1]) {
      const latchValue = (initialLatch & 0x7f) | (caps << 7);
      m.write(latch, latchValue);
      for (const shift of [0, 1, 2]) {
        for (let key = 0; key < 256; key += 1) {
          const r = svc(m, ABI.TN_ASCII, { de: (shift << 8) | key });
          const char = shift === 2 ? null : expected(key, shift, caps);
          assert.deepEqual([r.a, r.carry], char === null ? [ABI.TN_EBAD, 1] : [char.charCodeAt(0), 0],
            `matrix key ${key}, shift ${shift}, caps ${caps}`);
          assert.deepEqual(consoleState.map((addr) => m.read(addr)), pending);
          assert.equal(m.read(latch), latchValue);
        }
      }
    }
  });
  assert.deepEqual(ports, []);
  assert.ok(depths[ABI.TN_ASCII] <= 2);
});

test("hardware services: stack depths", () => {
  mkdirSync(resolve(ROOT, "build"), { recursive: true });
  writeFileSync(resolve(ROOT, "build/hwsvc-stacks.json"), JSON.stringify(depths, null, 2) + "\n");
  console.log(JSON.stringify(depths));
  // The hardware services, 0 to 7 and the clock; the others' figures are abi.inc's, which KS36a's model checks.
  for (const [c, d] of Object.entries(depths).filter(([c]) => Number(c) <= HW.RTC)) assert.ok(d <= 16, `hardware service ${c} used ${d} bytes of stack`);
});

