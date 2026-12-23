// .MN3 programs: raw MON-3 code for 4000h, which the ROM loads itself and
// starts under the resident MON3.SVC. Emulator evidence.

import assert from "node:assert/strict";
import { resolve } from "node:path";
import { test } from "node:test";
import { ROOT, volume } from "./lib/fixtures.mjs";
import { bytesAt, card, lcdRows, machine, word } from "./lib/mon3.mjs";
import { assembleProgram } from "../tools/lib/assemble.mjs";
import { mon3Service } from "../tools/lib/mon3.mjs";

const mon3 = await mon3Service(ROOT);
const guest = Buffer.from([
  0x3a, 0x04, 0x00,       // LD A,(0004h), the current drive
  0x32, 0x03, 0x70,       // LD (7003h),A
  0x0e, 0x00,             // LD C,0 (MON-3 software ID)
  0xd7,                   // RST 10h
  0x7e,                   // LD A,(HL)
  0x32, 0x00, 0x70,       // LD (7000h),A
  0xed, 0x73, 0x01, 0x70, // LD (7001h),SP
  0xc9,                   // RET through Tecos warm boot
]);
const IDLE = [0, 0, 0, 0, 0, 0, 0, 0xc9];

/** A machine with FILES on A: and ONB on B:. */
function boot(files = {}, onB = {}, options) {
  const image = card({ "MON3.SVC": mon3, ...files });
  for (const [name, bytes] of Object.entries(onB)) volume(image, "B").write(name, bytes);
  return machine(image, options);
}

/** Run COMMAND and hold that the guest ran, by MON-3's ID and its stack. */
function runs(m, command) {
  m.write(0x7000, 0);
  const out = m.command(command);
  assert.doesNotMatch(out, /\?\r\n/, command);
  assert.equal(m.read(0x7000), 0x4d, `${command}: the guest called MON-3`);
  assert.equal(word(m, 0x7001), 0x087e, "MON-3's stack with the warm-boot return");
  assert.deepEqual(bytesAt(m, 0x10, 8), IDLE, "warm boot takes RST 10h away");
}

/** Run COMMAND and hold that it is refused with SAID and nothing ran. */
function refused(m, command, said) {
  m.write(0x7000, 0);
  assert.match(m.command(command), said, command);
  assert.equal(m.read(0x7000), 0, `${command}: no guest ran`);
}

test("an MN3 file runs from A:, B: by name and B: as the current drive", () => {
  const m = boot({ "HERE.MN3": guest }, { "PROBE.MN3": guest });
  const before = word(m, 6);
  m.command("MON3.SVC");
  const installed = word(m, 6);
  assert.ok(installed < before);
  runs(m, "HERE.MN3");
  runs(m, "B:PROBE.MN3");
  assert.equal(m.read(0x7003) & 15, 0, "the current drive is still A:");
  runs(m, "b:probe.mn3");
  m.command("B:");
  runs(m, "PROBE.MN3");
  assert.equal(m.read(0x7003) & 15, 1, "the current drive is B:");
  runs(m, "HERE.MN3"); // absent from B:, so A:, as a COM file is found
  assert.equal(word(m, 6), installed, "MON3 stays for the next program");
  assert.deepEqual(m.violations, []);
});

test("the whole image loads at 4000h and the command's tail reaches the program", () => {
  const image = Buffer.alloc(5000, 0x5a);
  guest.copy(image);
  const m = boot({ "BIG.MN3": image });
  m.command("MON3.SVC");
  runs(m, "BIG.MN3 one two");
  assert.deepEqual(Buffer.from(bytesAt(m, 0x4000, image.length)), image);
  assert.equal(Buffer.from(bytesAt(m, 0x81, 8)).toString("latin1").toUpperCase(), " ONE TWO");
});

test("without MON3.SVC an MN3 file is refused and MON3 is named", () => {
  const m = boot({ "PROBE.MN3": guest });
  refused(m, "PROBE.MN3", /MON3\?/);
  m.command("MON3.SVC");
  runs(m, "PROBE.MN3");
});

test("absent, empty and oversized files are refused, and a bare name finds no MN3", () => {
  const m = boot({ "PROBE.MN3": guest, "EMPTY.MN3": Buffer.alloc(0), "HUGE.MN3": Buffer.alloc(34_000) });
  m.command("MON3.SVC");
  runs(m, "PROBE.MN3"); // leaves a good program at 4000h
  refused(m, "NONE.MN3", /NONE\.MN3\?/);
  refused(m, "EMPTY.MN3", /EMPTY\.MN3\?/);
  const resident = bytesAt(m, word(m, 6) & 0xff00, 256);
  refused(m, "HUGE.MN3", /HUGE\.MN3\?/);
  assert.deepEqual(bytesAt(m, word(m, 6) & 0xff00, 256), resident, "the resident services are untouched");
  refused(m, "PROBE", /PROBE\?/);
  assert.deepEqual(m.violations, []);
});

test("an MN3 file runs from a script and before &, and a refusal skips what follows &", () => {
  const m = boot({ "GO.CMD": Buffer.from("B:PROBE.MN3\r\nECHO NEXT LINE\r\n\x1a") }, { "PROBE.MN3": guest });
  // A program's piece ends at a prompt, so read on past the pieces after it.
  const all = (command) => m.command(command) + m.command("ECHO END");
  assert.match(all("B:PROBE.MN3 & ECHO AFTER"), /MON3\?\r\n(?![^]*\nAFTER)/, "no service");
  m.command("MON3.SVC");
  for (const [command, said] of [["B:PROBE.MN3 & ECHO AFTER", /\nAFTER\r\n/], ["GO", /\nNEXT LINE\r\n/]]) {
    m.write(0x7000, 0);
    assert.match(all(command), said);
    assert.equal(m.read(0x7000), 0x4d, `${command}: the program ran`);
  }
  assert.match(all("NONE.MN3 & ECHO AFTER"), /NONE\.MN3\?\r\n(?![^]*\nAFTER)/, "no file");
  assert.deepEqual(m.violations, []);
});

test("a program is refused while another handler holds RST 10h, which is left alone", () => {
  const m = boot({ "PROBE.MN3": guest });
  m.command("MON3.SVC");
  const held = [0xc3, 0x34, 0x12, 0, 0, 0, 0, 0xc9];
  held.forEach((b, i) => m.write(0x10 + i, b));
  refused(m, "PROBE.MN3", /MON3\?/);
  assert.deepEqual(bytesAt(m, 0x10, 8), held);
});

test("Snake9 starts from its MN3 file and Escape at the title returns to Tecos", async () => {
  const snake = await assembleProgram(resolve(ROOT, "programs/SNAKE9.ASM"), { base: 0x4000 });
  const m = boot({}, { "SNAKE9.MN3": snake.bytes }, { matrix: true });
  m.command("MON3.SVC");
  const installed = word(m, 6);
  m.type("B:SNAKE9.MN3\r");
  m.runUntil(() => lcdRows(m).join(" ").includes("Tutankhamen's Snake"), 40_000_000, "the Snake9 title");
  const mark = m.output.length;
  m.enqueueInput("\x1b", "matrix");
  m.runUntil(() => (m.pumpInput(), m.ready() && /A(:\S*)?>$/.test(m.text(mark))), 40_000_000, "Tecos prompt after Escape");
  assert.equal(m.read(0x10), 0);
  assert.equal(word(m, 6), installed);
});
