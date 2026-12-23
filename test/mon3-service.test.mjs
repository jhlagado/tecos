import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import { ABI, ROOT } from "./lib/fixtures.mjs";
import { bytesAt, card, line, machine, word } from "./lib/mon3.mjs";
import { mon3Service } from "../tools/lib/mon3.mjs";

const image = await mon3Service(ROOT);
const name = Buffer.from("MON3    ");
const defaultSlot = [0, 0, 0, 0, 0, 0, 0, 0xc9];

function write(m, address, bytes) {
  Array.from(bytes).forEach((byte, index) => m.write(address + index, byte));
}

function call(m, address, input = {}) {
  const cpu = m.cpu.cpu;
  const { sp } = cpu;
  const end = 0x300;
  const stack = 0x380;
  write(m, stack, [end & 255, end >> 8]);
  Object.assign(cpu, { pc: address, sp: stack }, input);
  m.runUntil(() => m.pc === end, 50_000_000, "service routine return");
  assert.equal(cpu.sp, stack + 2);
  cpu.sp = sp;
  return { a: cpu.a, carry: Boolean(cpu.flags.C), hl: (cpu.h << 8) | cpu.l, de: (cpu.d << 8) | cpu.e };
}

function find(m, version = 1) {
  write(m, 0x310, name);
  return call(m, ABI.TEC_SVC ?? ABI.ABICALL, { b: version, c: ABI.TN_FIND, d: 3, e: 16 });
}

function boot(files = {}) {
  return machine(card({ "MON3.SVC": image, ...files }));
}

function install(m) {
  assert.equal(line(m, "MON3.SVC").mon3, false, "install returns to Tecos");
}

function load(m, table, command, ceiling = word(m, 6), { entry = 3, ...input } = {}) {
  write(m, 0x310, Buffer.from(command + "\0"));
  return call(m, table + entry, {
    h: 3, l: 16, d: 0x20, e: 0,
    b: ceiling >> 8, c: ceiling & 255, ...input,
  });
}

// A change to the sources, the ABI file or the packer that alters the shipped
// service must be meant: update the hash with it.
test("MON3.SVC builds to the shipped bytes", () => {
  assert.equal(image.length, 3093);
  assert.equal(createHash("sha256").update(image).digest("hex"), "9368be525c91208cfe20364a4bd4e848082cd61d606ad69c796e951ed65f0058");
});

test("installation publishes the MON3 registry table without taking over low memory", () => {
  const m = boot();
  assert.equal(find(m).carry, true);
  // Return to the actual console input call after an out-of-band lookup.
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.ready(), 50_000_000, "warm-boot prompt");
  // Tecos stages the service file at 0100h before invoking INIT.
  assert.ok(0x100 + Math.ceil(image.length / 128) * 128 <= 0x0e00);
  m.write(0x0e00, 0xa5);
  const before = bytesAt(m, 8, 0x30);
  const ceiling = word(m, 6);
  install(m);
  assert.ok(word(m, 6) < ceiling);
  assert.deepEqual(bytesAt(m, 8, 0x30), before);
  assert.equal(m.read(0x0e00), 0xa5);
  const record = find(m);
  assert.equal(record.carry, false);
  assert.ok(record.hl >= word(m, 6));
  assert.equal(m.read(record.hl), 0xc3);
  assert.equal(m.read(record.hl + 3), 0xc3);
  assert.equal(find(m, 2).hl, record.hl);
  assert.equal(m.read(record.hl + 6), 0xc3);
  assert.equal(find(m, 3).carry, true);
});

test("RST 10h is installed only when activated and cleared by real warm boot", () => {
  const m = boot();
  install(m);
  const { hl: entry } = find(m);
  assert.deepEqual(bytesAt(m, 0x10, 8), defaultSlot);
  m.write(0x801, 0xa5);
  write(m, 0x10, [0xc3, 0, 0x20]);
  assert.deepEqual(call(m, entry).carry, true);
  assert.deepEqual(bytesAt(m, 0x10, 3), [0xc3, 0, 0x20]);
  assert.equal(m.read(0x801), 0xa5);
  write(m, 0x10, defaultSlot);
  write(m, 0x30, [0xc3, 0, 0x35]);
  assert.equal(call(m, entry).carry, false);
  assert.deepEqual(bytesAt(m, 0x30, 3), [0xc3, 0, 0x35]);
  assert.equal(m.read(0x10), 0xc3);
  assert.equal(String.fromCharCode(...bytesAt(m, 0x800, 7)), "MON3.1G");
  write(m, 0x330, [0xd7, 0xc9]); // RST 10h; RET
  const result = call(m, 0x330, { c: 0 }); // software ID
  assert.equal(String.fromCharCode(...bytesAt(m, result.hl, 7)), "MON3.1G");
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.ready(), 50_000_000, "warm-boot prompt");
  assert.deepEqual(bytesAt(m, 0x10, 8), defaultSlot);
  assert.equal(find(m).hl, entry);
  assert.equal(call(m, entry).carry, false);
  assert.equal(m.read(0x10), 0xc3);
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.ready(), 50_000_000, "warm-boot prompt for UNLOAD");
  line(m, "UNLOAD");
  assert.equal(find(m).carry, true);
  assert.deepEqual(bytesAt(m, 0x10, 8), defaultSlot);
});

test("registered loader handles BIN and sparse Intel HEX without activation", () => {
  // Leading line breaks put the first record across a CP/M record boundary.
  const hexFile = "\r\n".repeat(61) + ":024200003E5529\r\n:014300007646\r\n:00000001FF\x1a";
  const m = boot({
    "PROBE.BIN": Buffer.from([0x3e, 0x55, 0x76]),
    "PROBE.HEX": Buffer.from(hexFile, "latin1"),
    "BAD.HEX": Buffer.from(":024400003E5529\r\n:00000001FF\x1a", "latin1"),
  });
  install(m);
  const { hl: table } = find(m);
  const bin = load(m, table, "PROBE.BIN");
  assert.deepEqual(bin, { a: 0, carry: false, hl: 0x4000, de: 0x4080 });
  assert.deepEqual(bytesAt(m, 0x4000, 3), [0x3e, 0x55, 0x76]);
  assert.equal(word(m, m.sym("CURDMA")), 0x2000);
  const moved = load(m, table, "PROBE.BIN 4100");
  assert.deepEqual([moved.carry, moved.hl, moved.de], [false, 0x4100, 0x4180]);
  const hex = load(m, table, "PROBE.HEX");
  assert.deepEqual([hex.carry, hex.hl, hex.de], [false, 0x4200, 0x4301]);
  assert.deepEqual(bytesAt(m, 0x4200, 2), [0x3e, 0x55]);
  assert.equal(m.read(0x4300), 0x76);
  const rebased = load(m, table, "PROBE.HEX 4500");
  assert.deepEqual([rebased.carry, rebased.hl, rebased.de], [false, 0x4500, 0x4601]);
  assert.deepEqual(bytesAt(m, 0x4500, 2), [0x3e, 0x55]);
  assert.equal(m.read(0x4600), 0x76);
  assert.deepEqual(bytesAt(m, 0x10, 8), defaultSlot);
  for (const [name, ceiling] of [
    ["BAD.HEX", 0x5000],
    ["PRO?E.BIN", 0x5000],
    ["*.BIN", 0x5000],
    [".BIN", 0x5000],
    ["Q:PROBE.BIN", 0x5000],
    ["PROBE.BIN=4000", 0x5000],
    ["PROBE.BIN 0800", 0x5000],
    ["PROBE.BIN 4400", 0x4401],
    ["PROBE.BIN F000", 0xffff],
  ]) {
    m.write(0x4400, 0xa5);
    assert.equal(load(m, table, name, ceiling).carry, true, name);
    assert.equal(m.read(0x4400), 0xa5);
    assert.equal(word(m, m.sym("CURDMA")), 0x2000);
  }
});

test("the loader's third entry refuses an image below the caller's floor before writing any of it", () => {
  const m = boot({
    "PROBE.BIN": Buffer.from([0x3e, 0x55, 0x76]),
    "MIXED.HEX": Buffer.from(":014400005566\r\n:014200005568\r\n:00000001FF\x1a", "latin1"),
  });
  install(m);
  const { hl: table } = find(m);
  for (const [name, floor, carry] of [
    ["PROBE.BIN 4400", 0x4400, false],
    ["PROBE.BIN 4400", 0x4401, true],
    ["MIXED.HEX", 0x4200, false],
    ["MIXED.HEX", 0x4300, true], // its second record is below the floor
  ]) {
    m.write(0x4400, 0xa5);
    assert.equal(load(m, table, name, 0x5000, { entry: 6, iy: floor }).carry, carry, `${name} from ${floor.toString(16)}h`);
    assert.equal(m.read(0x4400) === 0xa5, carry, "a refused image writes nothing");
  }
});

function session(m) {
  install(m);
  assert.equal(call(m, find(m).hl).carry, false);
  write(m, 0x360, [0x37, 0xd7, 0xc9]); // SCF; RST 10h; RET
  return (c, input = {}) => call(m, 0x360, { c, a: 0xa5, b: 0x55, d: 0x12, e: 0x34, h: 3, l: 16, ...input });
}

test("MON3's LCD calls preserve their results and use the ROM's public entry when available", () => {
  const m = boot();
  const rst10 = session(m);
  const romLCD = Boolean(ABI.TN_LSTR);
  const calls = [];
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === ABI.TEC_SVC) calls.push(m.cpu.cpu.c);
    return step();
  };
  write(m, 0x310, [0x42, 0x43, 0, 0x58]);
  const preserved = { a: 0xa5, carry: true, de: 0x1234, hl: 0x310 };
  assert.deepEqual(rst10(12), preserved); // wait
  assert.deepEqual(rst10(15, { b: 0xc0 }), preserved); // row 1
  assert.equal(m.cpu.cpu.b, 0xc0);
  assert.equal(m.cpu.cpu.c, 15);
  assert.deepEqual(rst10(14, { a: 0x41 }), { ...preserved, a: 0x41 });
  assert.deepEqual(rst10(13), { ...preserved, a: 0, carry: false, hl: 0x313 });
  assert.equal(String.fromCharCode(...m.tec1g.state.lcdCtrl.lcd.slice(20, 23)), "ABC");
  assert.deepEqual(calls, romLCD ? [ABI.TN_LWAIT, ABI.TN_LCMD, ABI.TN_LBYTE, ABI.TN_LSTR] : []);
  if (!romLCD) return;

  const vector = ABI.TEC_SVC + 1;
  const destination = bytesAt(m, vector, 2);
  // Suppress writes through one selector, forwarding everything else.
  write(m, 0x500, [0x79, 0xfe, ABI.TN_LBYTE, 0xc2, ...destination, 0xaf, 0xc9]);
  write(m, vector, [0x00, 0x05]);
  assert.deepEqual(rst10(15, { b: 0xc0 }), preserved);
  assert.deepEqual(rst10(14, { a: 0x5a }), { ...preserved, a: 0x5a });
  assert.equal(m.tec1g.state.lcdCtrl.lcd[20], 0x41, "the installed hook intercepts the LCD write");
  write(m, vector, destination);

  const previous = calls.length;
  assert.deepEqual(rst10(15, { b: 0x38 }), preserved);
  assert.deepEqual(calls.slice(previous), [ABI.TN_LWAIT], "legacy function-set command delegates its busy wait");

  const read = m.cpu.hardware.ioRead;
  m.cpu.hardware.ioRead = port => (port & 0xff) === 0x04 ? 0x80 : read(port);
  try {
    assert.deepEqual(rst10(12), preserved, "legacy wait ABI preserves AF even on a bounded timeout");
    assert.deepEqual(rst10(13), { ...preserved, a: 1, carry: true }, "string timeout points at the first unsent byte");
  } finally {
    m.cpu.hardware.ioRead = read;
  }
});

test("MON3's joystick call samples the joystick port directly and returns it in A", () => {
  const m = boot();
  const rst10 = session(m);
  const read = m.cpu.hardware.ioRead;
  m.cpu.hardware.ioRead = port => port === 0xf7fe ? 0xfa : read(port);
  try {
    assert.deepEqual(rst10(19), { a: 5, carry: false, de: 0x1234, hl: 0x310 });
    assert.equal(m.cpu.cpu.b, 0x55);
    assert.equal(m.cpu.cpu.c, 19);
    assert.equal(Boolean(m.cpu.cpu.flags.Z), false);
  } finally {
    m.cpu.hardware.ioRead = read;
  }
});
