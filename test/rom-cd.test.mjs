// Bare-ROM directory selection and recovery, using real command input and
// card state rather than the text of the typed command as the oracle.
import { test } from "node:test";
import assert from "node:assert/strict";
import { createContainer } from "../tools/lib/container.mjs";
import { boot, romFor, SHELL_SVC, startupFile, volume } from "./lib/fixtures.mjs";
import { at, code, pageOf, word } from "./lib/shell.mjs";

const card = () => createContainer([
  { geometry: "G1M", label: "SYSTEM", mount: "A" },
  { geometry: "G8M", label: "WORK", mount: "B" },
  { geometry: "G1M", label: "PROJECTS", mount: "C" },
  { geometry: "G1M", label: "GAMES" },
  { geometry: "G1M", label: "SPARE" },
], { drives: 4 });
const selections = (m) => Array.from({ length: 4 }, (_, i) => m.read(m.sym("DRVIDX") + i));
function command(m, line, body, result = 0) {
  const text = at(m, line);
  const output = text.slice(text.indexOf("\r") + 1);
  assert.match(output, body, `output after the echo of ${line}`);
  assert.equal(code(m), result, `${line}: return code`);
  assert.deepEqual(m.violations, []);
  return output;
}

test("RIG3 bare CD lists and queries the selected directories", () => {
  const m = boot(card());
  command(m, "CD ?", /SYSTEM +A:\r\nWORK +B:\r\nPROJECTS +C:\r\nGAMES *\r\nSPARE/);
  command(m, "CD", /\r\nA:SYSTEM\r\nA:SYSTEM>$/);
  command(m, "CD C:", /\r\nC:PROJECTS\r\nA:SYSTEM>$/);
  command(m, "CD D:", /\r\nD:\r\nA:SYSTEM>$/);
  assert.deepEqual(selections(m), [1, 2, 3, 0]);
});

test("RIG3 bare CD changes the presented directory while retaining the drive", () => {
  const m = boot(card());
  command(m, "B:", /B:WORK>$/);
  command(m, "cd games", /^\r\nB:GAMES>$/);
  assert.deepEqual(selections(m), [1, 4, 3, 0]);
  command(m, "CD D:SPARE", /\r\nD:SPARE\r\nB:GAMES>$/);
  assert.deepEqual(selections(m), [1, 4, 3, 5]);
  assert.equal(m.read(4), 1);
});

test("RIG3 bare CD of its existing selection does not reset the disk", () => {
  const m = boot(card()), original = m.step.bind(m);
  let resets = 0;
  m.step = () => {
    if (m.pc === m.sym("BENTRY") && m.cpu.cpu.c === 37) resets += 1;
    return original();
  };
  command(m, "CD SYSTEM", /^\r\nA:SYSTEM>$/);
  assert.equal(resets, 0);
  command(m, "CD D:GAMES", /\r\nD:GAMES\r\n/);
  assert.equal(resets, 1);
  command(m, "CD D:GAMES", /\r\nD:GAMES\r\n/);
  assert.equal(resets, 1);
});

for (const [line, body] of [
  ["CD NOPE", /NOPE\?/],
  ["CD ABCDEFGHIJKL", /CD\?/],
  ["CD E:GAMES", /CD\?/],
  ["CD GAMES X", /CD\?/],
  ["CD ? X", /CD\?/],
  ["CD D:WORK", /WORK is on B:/],
]) test(`RIG3 bare ${line} refuses without changing selections`, () => {
  const m = boot(card());
  command(m, line, body, 0xff00);
  assert.deepEqual(selections(m), [1, 2, 3, 0]);
  assert.equal(m.read(4), 0);
});

test("RIG3 bare CD respects an old card's smaller drive slot", () => {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G1M", label: "PROJECTS", mount: "C" },
    { geometry: "G8M", label: "WORK" },
  ]);
  const m = boot(image), before = selections(m);
  command(m, "CD C:WORK", /\r\nCD FAILED\r\n/, 0xff00);
  assert.deepEqual(selections(m), before);
  command(m, "CD C:", /\r\nC:PROJECTS\r\n/);
});

test("RIG3 bare CD retains its selection when a data-prerequisite flush fails", () => {
  const image = card(), a = volume(image, "A");
  const main = romFor().symbols.get("MAINLOOP");
  a.write("WR.COM", Uint8Array.from([
    0x11, 0x5c, 0x00, 0x0e, 22, 0xcd, 0x05, 0x00, 0x06, 32,
    0xc5, 0x11, 0x5c, 0x00, 0x0e, 21, 0xcd, 0x05, 0x00, 0xc1, 0x10, 0xf4,
    0xc3, main & 0xff, main >> 8,
  ]));
  // Boot after installing WR so the guest's directory cache sees the file.
  const guest = boot(image), sd = guest.sd, commit = sd.commitWrite.bind(sd);
  let refuse = false;
  sd.commitWrite = () => {
    if (!refuse) return commit();
    sd.writeState = null;
    sd.pendingResponse = [0x0d, 0xff];
    sd.delayBytes = 1;
  };
  guest.mark = guest.output.length;
  guest.type("WR W.DAT\r");
  guest.runUntil(() => guest.pc === main, 400_000_000, "WR's direct return before input");
  refuse = true;
  guest.runUntil(() => guest.ready() && /\r\nA:\S*>$/.test(guest.text(guest.mark)), 400_000_000, "input with failed pending writes");
  const before = selections(guest);
  command(guest, "CD D:SPARE", /\r\nCD FAILED\r\n/, 0xff00);
  assert.deepEqual(selections(guest), before);
  refuse = false;
  command(guest, "CD D:SPARE", /\r\nD:SPARE\r\n/);
  assert.equal(selections(guest)[3], 5);
});

test("RIG3 reset recovery restores SYSTEM and loads SHELL", () => {
  const image = card(), a = volume(image, "A");
  a.write("SHELL.SVC", SHELL_SVC);
  a.write("STARTUP.CMD", startupFile("SHELL.SVC"));
  const m = boot(image);
  assert.ok(pageOf(m));
  command(m, "CD A:GAMES", /A:GAMES>$/);
  const mark = m.output.length;
  m.reset();
  m.runUntil(() => m.ready() && /\r\nA:\S*>$/.test(m.text(mark)), 900_000_000, "bare CCP after reset");
  assert.equal(pageOf(m), 0);
  assert.equal(selections(m)[0], 4);
  command(m, "CD ?", /SYSTEM/);
  command(m, "CD A:SYSTEM", /^\r\nA:SYSTEM>$/);
  assert.equal(m.read(4) >> 4, 0);
  assert.equal(selections(m)[0], 1);
  const bare = word(m, 6);
  command(m, "SHELL.SVC", /A:SYSTEM>$/);
  assert.ok(pageOf(m));
  assert.equal(((bare & 0xff00) - word(m, 6)) >> 8, 5, "the shell's five pages");
  // The shell's five pages below the bare entry's page from ABI 6.7, its
  // stack in the TPA and scripts in the ROM (eight before: 44,288).
  // The bare entry: B635h since ABI 6.6,
  // the ROM's LCD console's 119 fewer bytes of state and CCP stack than the
  // GLCD's taking it above B600h again (B5BEh and 44,032 at ABI 6.5, the ROM's
  // GLCD console's 114 more bytes of state taking it below B600h; B630h and
  // 44,288 before; nine pages at ABI 5.6; eleven: 43,520).
  assert.equal(word(m, 6) - 256, 45056);
  const powered = boot(image);
  assert.equal(selections(powered)[0], 1, "power cycle uses the card defaults");
  assert.ok(pageOf(powered));
});
