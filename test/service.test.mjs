import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { test } from "node:test";

if (!process.env.TECOS_SRC) throw new Error("Set TECOS_SRC to the built Tecos checkout");
const { ABI } = await import(pathToFileURL(resolve(process.env.TECOS_SRC, "test/lib/fixtures.mjs")));
const { bytesAt, card, line, machine, word } = await import(
  pathToFileURL(resolve(process.env.TECOS_SRC, "test/lib/mon3.mjs"))
);
const image = readFileSync(new URL("../dist/MON3.SVC", import.meta.url));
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
  return call(m, ABI.TEC_SVC ?? ABI.ABICALL, { b: version, c: ABI.TNFIND, d: 3, e: 16 });
}

function boot(files = {}) {
  return machine(card({ "MON3.SVC": image, ...files }));
}

function install(m) {
  assert.equal(line(m, "MON3.SVC").mon3, false, "install returns to Tecos");
}

function load(m, table, command, ceiling = word(m, 6)) {
  write(m, 0x310, Buffer.from(command + "\0"));
  return call(m, table + 3, {
    h: 3, l: 16, d: 0x20, e: 0,
    b: ceiling >> 8, c: ceiling & 255,
  });
}

test("installation publishes MON3 v1 without taking over low memory", () => {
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
  assert.equal(find(m, 2).carry, true);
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
