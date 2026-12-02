// The hardware services through TEC_SVC, called directly at the A> prompt with the
// arguments in the registers and a return address on a stack in the TPA.
// Every write below that stack counts towards the hardware service's stack depth.
// Emulator evidence; the depths go to build/hwsvc-stacks.json.

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdirSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { serializeTec1gUpdateFromRuntimeState } from "@jhlagado/debug80-runtime/platforms/tec1g/update-controller";
import { ABI, ROOT, boot, program, romFor, standardCard } from "./lib/fixtures.mjs";
import { fontGlyphs } from "../tools/lib/font.mjs";
import { bounceTone } from "../tools/lib/bounce-source.mjs";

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

const localIO = await program("localio");
test("BOUNCE embeds the same PlayTone bytes as the native programs", () => {
  const first = localIO.symbols.PLAYTONE - 0x0100;
  const end = localIO.symbols.RTCCLOCK - 0x0100;
  assert.deepEqual(bounceTone, Array.from(localIO.bytes.subarray(first, end)));
});

function linked(m, name, args) {
  put(m, 0x0100, localIO.bytes);
  return svc(m, 255, { ...args, entry: localIO.symbols[name] });
}

test("ROM information, LCD and refusals, plus linked digits and tone", () => {
  const m = boot(standardCard());
  const info = svc(m, HW.INFO);
  ok(info);
  assert.equal(info.b & 0x08, 0, "the clock probe belongs to its caller");
  assert.equal(info.de, m.sym("ROMVER"));
  assert.equal(info.hl, 0, "serial console: no columns or rows");
  const [, ports] = outs(m, () => ok(svc(m, HW.INFO)));
  assert.deepEqual(ports.filter(([p]) => p === 0xfc), [], "INFO touches no clock");
  assert.deepEqual(Object.values(HW), [0, 1, 2, 3, 4, 5, 6, 7, 8], "0 to 8");
  // Every number past the last refuses, and leaves B, DE and HL as they came.
  for (const n of [HW.DIGIT, HW.TONE, HW.JOY, HW.PUTAT, HW.RTC, ...Array.from({ length: 256 - ABI.TN_COUNT }, (_, i) => ABI.TN_COUNT + i)]) {
    const r = svc(m, n, { b: 0x5a, de: 0x1234, hl: 0x5678 });
    fails(r, 1);
    assert.deepEqual([r.b, r.de, r.hl], [0x5a, 0x1234, 0x5678], `hardware service ${n} leaves the registers`);
  }

  put(m, BUF, [1, 2, 3, 4, 5, 6]);
  const [dig, dout] = outs(m, () => linked(m, "DIGSCAN", { hl: BUF }));
  ok(dig);
  const selects = dout.filter(([p]) => p === 0x01).map(([, v]) => v);
  assert.deepEqual(selects, [0x60, 0x40, 0x50, 0x40, 0x48, 0x40, 0x44, 0x40, 0x42, 0x40, 0x41, 0x40], "each digit, then off, serial idle");
  assert.deepEqual(dout.filter(([p]) => p === 0x02).map(([, v]) => v), [1, 2, 3, 4, 5, 6]);

  put(m, BUF, [..."Row two of the LCD.."].map((ch) => ch.charCodeAt(0)));
  ok(svc(m, HW.LCD, { b: 2, hl: BUF }));
  const lcd = serializeTec1gUpdateFromRuntimeState(m.tec1g.state).lcd;
  assert.equal(String.fromCharCode(...lcd.slice(40, 60)), "Row two of the LCD..");
  fails(svc(m, HW.LCD, { b: 4, hl: BUF }), 1);

  const [tone, tout] = outs(m, () => linked(m, "PLAYTONE", { b: 100, de: 20 }));
  ok(tone);
  const levels = tout.filter(([p]) => p === 0x01).map(([, v]) => v);
  assert.equal(levels.length, 21);
  assert.ok(levels.every((v) => (v & 0x40) !== 0), "the serial line stays idle");
  assert.deepEqual(levels.slice(0, 4), [0xc0, 0x40, 0xc0, 0x40], "the speaker bit toggles");
  assert.equal(levels.at(-1), 0x40);
  const at = tout.filter(([p]) => p === 0x01).map(([, , t]) => t);
  const halves = at.slice(1, 20).map((t, i) => t - at[i]);
  assert.deepEqual([...new Set(halves)], [16 * 100 + 51], "a half cycle of B = 100 is 16 x B + 51 T-states");
  ok(linked(m, "PLAYTONE", { b: 10, de: 0 }));
  assert.deepEqual(m.violations, []);
});

test("hardware services: matrix keys", () => {
  const m = boot(standardCard(), { matrix: true });
  m.tec1g.applyMatrixKey(2, 5, true);
  m.tec1g.applyMatrixKey(6, 0, true);
  ok(svc(m, HW.KEYS, { hl: BUF }));
  assert.deepEqual(bytes(m, BUF, 8), [0, 0, 0x20, 0, 0, 0, 0x01, 0]);
  m.tec1g.applyMatrixKey(2, 5, false);
  m.tec1g.applyMatrixKey(6, 0, false);
  svc(m, HW.KEYS, { hl: BUF });
  assert.deepEqual(bytes(m, BUF, 8), [0, 0, 0, 0, 0, 0, 0, 0]);
  assert.deepEqual(m.violations, []);
});

test("hardware services: the video claim and INFO's claim bit", () => {
  const m = boot(standardCard(), { tms: true, matrix: true });
  assert.equal(svc(m, HW.INFO).b & 0x10, 0, "not claimed");
  ok(svc(m, HW.VIDEO, { b: 1 }));
  assert.equal(svc(m, HW.INFO).b & 0x10, 0x10, "claimed");
  ok(svc(m, HW.VIDEO, { b: 0 }));
  assert.equal(svc(m, HW.INFO).b & 0x10, 0, "released");
  assert.deepEqual([...m.tec1g.state.display.tms9918.stateSnapshot().registers.slice(0, 2)], [0x04, 0xd0], "text mode again");
  assert.deepEqual(m.violations, []);
});

test("linked DS1302 clock access", () => {
  const m = boot(standardCard());
  ok(linked(m, "RTCCLOCK", { b: 0, hl: BUF }));
  // The test clock starts at 12:00:00 on Thursday 1 January 2026 and runs
  // with the emulated cycles, so the boot has used a second or two of it.
  const got = bytes(m, BUF, 7);
  assert.ok(got[0] <= 0x05, `seconds ${got[0].toString(16)}`);
  assert.deepEqual(got.slice(1), [0x00, 0x12, 0x01, 0x01, 0x04, 0x26], "minutes, hours, date, month, weekday, year");
  put(m, BUF, [0x30, 0x59, 0x12, 0x25, 0x12, 0x04, 0x26]);
  ok(linked(m, "RTCCLOCK", { b: 1, hl: BUF }));
  ok(linked(m, "RTCCLOCK", { b: 0, hl: BUF + 0x10 }));
  const set = bytes(m, BUF + 0x10, 7);
  assert.deepEqual(set.slice(1), [0x59, 0x12, 0x25, 0x12, 0x04, 0x26]);
  assert.ok(set[0] >= 0x30 && set[0] <= 0x31, "seconds as set");
  assert.equal(m.rtc.registers[7] & 0x80, 0x80, "the write protect on again after the set (KE-194)");
  // The host stalls for 1.2 s between the set and the next read, and the
  // machine runs no cycles: the clock reads what it read before.
  Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 1200);
  ok(linked(m, "RTCCLOCK", { b: 0, hl: BUF + 0x20 }));
  assert.deepEqual(bytes(m, BUF + 0x20, 7), set, "no host time counted after a stall");
  // A second of emulated cycles moves it on by one.
  const end = m.cycles + 4_000_000;
  m.runUntil(() => m.cycles >= end, 5_000_000, "a second of cycles");
  ok(linked(m, "RTCCLOCK", { b: 0, hl: BUF + 0x30 }));
  const later = bytes(m, BUF + 0x30, 7);
  assert.equal(later[0], set[0] + 1, "a second later");
  assert.deepEqual(m.violations, []);
});

test("a volume or driver hook refusal is TN_EBAD with carry, and nothing changes", () => {
  const m = boot(standardCard(), { tms: true, matrix: true });
  const drives = () => Array.from({ length: 4 }, (_, d) => m.read(m.sym("DRVIDX") + d));
  const before = drives();
  fails(svc(m, ABI.TN_DESC, { de: 40, hl: BUF }), ABI.TN_EBAD); // an index past the table
  fails(svc(m, ABI.TN_UNMNT, { b: 0 }), ABI.TN_EBAD); // A: is never left empty
  fails(svc(m, ABI.TN_MOUNT, { b: 1, de: 0 }), ABI.TN_EBAD); // SYSTEM is on A: already
  assert.deepEqual(drives(), before);
  fails(svc(m, ABI.TN_DRVR, { b: 1, hl: 0x3000 }), ABI.TN_EBAD); // CRT:'s table is the ROM's (KS39)
  assert.deepEqual(m.violations, []);
});

test("VIDEO, RTC and the driver hook refuse any other B with TN_EBAD, and nothing changes (A1)", () => {
  const m = boot(standardCard(), { tms: true, matrix: true });
  const vectors = () => Array.from({ length: 8 }, (_, i) => m.read(m.sym("PIVEC") - 2 + i));
  const claim = () => m.read(m.sym("VCLAIM"));
  const before = [vectors(), claim()];
  for (const b of [2, 3, 0x80, 0xff]) {
    fails(svc(m, ABI.TN_VIDEO, { b }), ABI.TN_EBAD);
    const [, ports] = outs(m, () => fails(linked(m, "RTCCLOCK", { b, hl: BUF }), ABI.TN_EBAD));
    assert.deepEqual(ports.filter(([p]) => p === 0xfc), [], `RTC with B = ${b} touches no clock`);
  }
  for (const b of [0, 2, 4, 5, 0xff]) fails(svc(m, ABI.TN_DRVR, { b, hl: 0x3000 }), ABI.TN_EBAD);
  fails(svc(m, ABI.TN_DRVR, { b: 2, hl: 0 }), ABI.TN_EBAD);
  assert.deepEqual([vectors(), claim()], before, "no word beside PIVEC written, no claim taken");
  assert.deepEqual(m.violations, []);
});

// The font at ABI 5.2 (Origo KD-436). TN_GLYPH, 17, gives a glyph's eight rows
// from the ROM's packed font; TN_FONT, 15, which gave the table at 5.1, is refused.
test("TN_GLYPH gives every code's eight rows: the font's, complemented for 80h to FFh, a space below 20h", () => {
  const m = boot(standardCard());
  const font = fontGlyphs(ROOT);
  for (let b = 0; b < 256; b += 1) {
    m.write(BUF - 1, 0xa5);
    m.write(BUF + 8, 0x5a);
    const r = svc(m, ABI.TN_GLYPH, { b, de: 0x1234, hl: BUF });
    ok(r);
    assert.equal(r.hl, BUF + 8, `code ${b}: HL advanced 8`);
    assert.equal(r.de, 0x1234, `code ${b}: DE kept`);
    const plain = b & 0x7f;
    const want = font[plain < 0x20 ? 0 : plain - 0x20].map((v) => (b & 0x80 ? v ^ 0xff : v));
    assert.deepEqual(Array.from({ length: 8 }, (_, i) => m.read(BUF + i)), want, `code ${b}: its rows`);
    assert.deepEqual([m.read(BUF - 1), m.read(BUF + 8)], [0xa5, 0x5a], `code ${b}: nothing written either side`);
  }
  assert.ok(depths[ABI.TN_GLYPH] <= 4, `TN_GLYPH used ${depths[ABI.TN_GLYPH]} bytes of stack, its bound 4`);
  assert.deepEqual(m.violations, []);
});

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

test("TN_FONT, 15, is refused from ABI 5.2: TN_EBAD with carry, HL and DE as passed, nothing written", () => {
  const m = boot(standardCard());
  const tpa = Array.from({ length: 0x0f00 - 0x0100 }, (_, i) => m.read(0x0100 + i));
  const r = svc(m, ABI.TN_FONT, { de: 0x5678, hl: 0x1234 });
  assert.equal(r.a, ABI.TN_EBAD, "TN_EBAD");
  assert.equal(r.carry, 1, "carry set");
  assert.equal(r.hl, 0x1234, "HL unchanged");
  assert.equal(r.de, 0x5678, "DE unchanged");
  assert.deepEqual(Array.from({ length: 0x0f00 - 0x0100 }, (_, i) => m.read(0x0100 + i)), tpa, "0100h-0EFFh unchanged");
  assert.equal(m.read(0xc007), 4, "ABI minor 4");
});

test("hardware services: stack depths", () => {
  mkdirSync(resolve(ROOT, "build"), { recursive: true });
  writeFileSync(resolve(ROOT, "build/hwsvc-stacks.json"), JSON.stringify(depths, null, 2) + "\n");
  console.log(JSON.stringify(depths));
  // The hardware services, 0 to 7 and the clock; the others' figures are abi.inc's, which KS36a's model checks.
  for (const [c, d] of Object.entries(depths).filter(([c]) => Number(c) <= HW.RTC)) assert.ok(d <= 16, `hardware service ${c} used ${d} bytes of stack`);
});

test("every service keeps IY, and all but MOUNT, UNMOUNT and DESCRIBE keep IX and the alternates too (A4)", () => {
  const image = standardCard([{ geometry: "G1M", label: "THIRD", mount: "-" }]);
  const m = boot(image, { tms: true, matrix: true });
  put(m, BUF + 0x40, [..."PICO    "].map((ch) => ch.charCodeAt(0)));
  const alt = ["a_prime", "b_prime", "c_prime", "d_prime", "e_prime", "h_prime", "l_prime"];
  const set = () => {
    const cpu = m.cpu.cpu;
    Object.assign(cpu, { ix: 0x1357, iy: 0x2468 });
    alt.forEach((r, i) => (cpu[r] = 0x31 + i));
    return () => ({ ix: cpu.ix, iy: cpu.iy, alt: alt.map((r) => cpu[r]) });
  };
  const kept = { ix: 0x1357, iy: 0x2468, alt: alt.map((_, i) => 0x31 + i) };
  const calls = [
    ["TN_INFO", {}], ["TN_LCD", { b: 3, hl: BUF }], ["TN_VIDEO", { b: 1 }], ["TN_VIDEO", { b: 0 }],
    ["TN_KEYS", { hl: BUF }],
    ["TN_DESC", { de: 2, hl: BUF }], ["TN_UNMNT", { b: 1 }], ["TN_MOUNT", { b: 1, de: 1 }],
    ["TN_DRVR", { b: 1, hl: 0x3000 }], ["TN_FIND", { b: 1, de: BUF + 0x40 }], ["TN_LIST", { b: 0 }],
  ];
  for (const [name, regs] of calls) {
    const read = set();
    svc(m, ABI[name], regs);
    const after = read();
    assert.equal(after.iy, kept.iy, `${name} keeps IY`);
    if (["TN_MOUNT", "TN_UNMNT", "TN_DESC"].includes(name)) continue; // abi.inc lets these change IX and the alternates
    assert.deepEqual(after, kept, `${name} keeps IX, IY and the alternates`);
  }
  assert.deepEqual(m.violations, []);
});
