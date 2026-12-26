// .MN3 programs: raw MON-3 code for 4000h, which the ROM loads itself and
// starts under the resident MON3.SVC. Emulator evidence.

import assert from "node:assert/strict";
import { test } from "node:test";
import { ROOT, volume } from "./lib/fixtures.mjs";
import { bytesAt, card, machine, word } from "./lib/mon3.mjs";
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

const says = (word) => Buffer.from(`ECHO ${word}\r\n\x1a`);
/** A COM program that writes MARK to 7000h. */

test("an MN3 file that is found but can't run ends the search before CMD", () => {
  const m = boot({
    "PROBE.MN3": guest, "PROBE.CMD": says("SCRIPT RAN"),
    "EMPTY.MN3": Buffer.alloc(0), "EMPTY.CMD": says("SCRIPT RAN"),
    "HUGE.MN3": Buffer.alloc(34_000), "HUGE.CMD": says("SCRIPT RAN"),
  });
  const all = (command) => (m.write(0x7000, 0), m.command(command) + m.command("ECHO END"));
  const ends = (command, said) => {
    const out = all(command);
    assert.match(out, said, command);
    assert.doesNotMatch(out, /\nSCRIPT RAN/, command);
    assert.equal(m.read(0x7000), 0, `${command}: no guest ran`);
  };
  ends("PROBE", /MON3\?\r\n/);
  m.command("MON3.SVC");
  runs(m, "PROBE");
  ends("EMPTY", /EMPTY\?\r\n/);
  ends("HUGE", /HUGE\?\r\n/);
  assert.deepEqual(m.violations, []);
});

test("an MN3 file runs from a script and before &, and a refusal skips what follows &", () => {
  const m = boot({ "GO.CMD": Buffer.from("B:PROBE.MN3\r\nECHO NEXT LINE\r\n\x1a"), "GOBARE.CMD": Buffer.from("B:PROBE\r\nECHO NEXT LINE\r\n\x1a") }, { "PROBE.MN3": guest });
  // A program's piece ends at a prompt, so read on past the pieces after it.
  const all = (command) => m.command(command) + m.command("ECHO END");
  assert.match(all("B:PROBE.MN3 & ECHO AFTER"), /MON3\?\r\n(?![^]*\nAFTER)/, "no service");
  m.command("MON3.SVC");
  for (const [command, said] of [["B:PROBE.MN3 & ECHO AFTER", /\nAFTER\r\n/], ["GO", /\nNEXT LINE\r\n/],
    ["B:PROBE & ECHO AFTER", /\nAFTER\r\n/], ["GOBARE", /\nNEXT LINE\r\n/]]) {
    m.write(0x7000, 0);
    assert.match(all(command), said);
    assert.equal(m.read(0x7000), 0x4d, `${command}: the program ran`);
  }
  assert.match(all("NONE.MN3 & ECHO AFTER"), /NONE\.MN3\?\r\n(?![^]*\nAFTER)/, "no file");
  assert.deepEqual(m.violations, []);
});

