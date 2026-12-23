import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { test } from "node:test";

if (!process.env.TECOS_SRC) throw new Error("Set TECOS_SRC to the built Tecos checkout");
const { bytesAt, card, lcdRows, line, machine, word } = await import(
  pathToFileURL(resolve(process.env.TECOS_SRC, "test/lib/mon3.mjs"))
);
const mon3 = readFileSync(new URL("../dist/MON3.SVC", import.meta.url));
const runner = readFileSync(new URL("../dist/MRUN.COM", import.meta.url));
const guest = [
  0x0e, 0x00,             // LD C,0 (MON-3 software ID)
  0xd7,                   // RST 10h
  0x7e,                   // LD A,(HL)
  0x32, 0x00, 0x70,       // LD (7000h),A
  0xed, 0x73, 0x01, 0x70, // LD (7001h),SP
  0xc9,                   // RET through Tecos warm boot
];
const hex = (records) => Buffer.from(records.map(([address, data]) => {
  const bytes = [data.length, address >> 8, address & 0xff, 0, ...data];
  const checksum = (-bytes.reduce((sum, b) => sum + b, 0)) & 0xff;
  return ":" + Buffer.from([...bytes, checksum]).toString("hex").toUpperCase();
}).join("\r\n") + "\r\n:00000001FF\r\n\x1a", "latin1");

function boot(files = {}, options) {
  return machine(card({ "MON3.SVC": mon3, "MRUN.COM": runner, ...files }), options);
}

function run(m, command) {
  const result = line(m, command);
  assert.equal(result.mon3, false);
  return result.out;
}

test("MRUN launches BIN at the default or requested address, and HEX at its record address", () => {
  const m = boot({
    "PROBE.BIN": Buffer.from(guest),
    "PROBE.HEX": hex([[0x5400, guest], [0x5600, [0x42]]]),
  });
  const before = word(m, 6);
  run(m, "MON3.SVC");
  const installed = word(m, 6);
  assert.ok(installed < before);
  for (const [command, address] of [
    ["MRUN PROBE.BIN", 0x4000],
    ["MRUN probe.bin 5000", 0x5000],
    ["MRUN PROBE.HEX", 0x5400],
  ]) {
    m.write(0x7000, 0);
    assert.doesNotMatch(run(m, command), /could not|Install MON3/i);
    assert.deepEqual(bytesAt(m, address, guest.length), guest, command);
    assert.equal(m.read(0x7000), 0x4d, "the guest called MON-3");
    assert.equal(word(m, 0x7001), 0x087e, "MON-3 stack with the warm-boot return");
    assert.deepEqual(bytesAt(m, 0x10, 8), [0, 0, 0, 0, 0, 0, 0, 0xc9]);
    assert.equal(word(m, 6), installed, "MON3 remains resident for the next launch");
  }
  assert.equal(m.read(0x5600), 0x42, "HEX also loaded the other sparse record");
});

test("MRUN diagnoses missing service and rejects loads that overlap its code or stack", () => {
  const m = boot({
    "PROBE.BIN": Buffer.from(guest),
    "BAD.HEX": hex([[0x4000, [0xaa]], [0x0100, guest]]),
  });
  assert.match(run(m, "MRUN"), /MRUN name\.BIN/);
  assert.match(run(m, "MRUN PROBE.BIN"), /Install MON3\.SVC/);
  run(m, "MON3.SVC");
  m.write(0x4000, 0x55);
  for (const command of ["MRUN PROBE.BIN 0100", "MRUN PROBE.BIN 0200", "MRUN BAD.HEX"]) {
    assert.match(run(m, command), /MON3 could not load/);
    assert.equal(m.read(0x4000), 0x55, "a rejected file leaves valid-prefix destinations untouched");
    assert.equal(m.read(0x10), 0, "load failure leaves MON-3 inactive");
  }
});

test("MRUN starts Snake9 and Escape from the title returns to Tecos", async () => {
  const tecos = process.env.TECOS_SRC;
  const { assembleProgram } = await import(pathToFileURL(resolve(tecos, "tools/lib/assemble.mjs")));
  const snake = await assembleProgram(resolve(tecos, "programs/SNAKE9.ASM"), { base: 0x4000 });
  const m = boot({ "SNAKE9.BIN": snake.bytes }, { matrix: true });
  run(m, "MON3.SVC");
  const installed = word(m, 6);
  m.type("MRUN SNAKE9.BIN\r");
  m.runUntil(() => lcdRows(m).join(" ").includes("Tutankhamen's Snake"), 40_000_000, "the Snake9 title");
  const mark = m.output.length;
  m.enqueueInput("\x1b", "matrix");
  m.runUntil(() => (m.pumpInput(), m.ready() && /A(:\S*)?>$/.test(m.text(mark))), 40_000_000, "Tecos prompt after Escape");
  assert.equal(m.read(0x10), 0);
  assert.equal(word(m, 6), installed);
});
