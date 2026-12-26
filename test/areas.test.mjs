// The command processor works in user area 0 only. USER is no built-in, the
// prompt carries no user number, and every return to the prompt is in area 0,
// so a program that changes the area and exits cannot leave the prompt in
// one. BDOS function 32 and the user byte of a directory entry are as they
// were: inside a program the areas are still kept apart. A file a program
// leaves in another area is out of the prompt's reach. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { AREA_COM, boot, standardCard, volume } from "./lib/fixtures.mjs";
import { SHELL_COM, withTransient } from "./lib/transient.mjs";

const SAY3 = Uint8Array.from([0x1e, 0x33, 0x0e, 0x02, 0xcd, 0x05, 0x00, 0xc9]); // prints 3
const HELLO = Buffer.from("hello\r\n\x1a", "latin1");
const code = (m) => m.read(m.sym("PRGCODE")) | (m.read(m.sym("PRGCODE") + 1) << 8);
const names = (m, user) => volume(m.sdImage, "A").list({ user }).map((f) => f.name).sort();

/** A card with AREA.COM and HELLO.TXT in area 0 of A:, and ONLY3.COM in area 3; with SHELL, SHELL.COM started by STARTUP.CMD too. */
function card({ shell = false } = {}) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("AREA.COM", AREA_COM);
  a.write("HELLO.TXT", HELLO);
  a.write("ONLY3.COM", SAY3, { user: 3 });
  return shell ? withTransient(image) : image;
}

test("USER is no built-in: USER 3 gets the answer any unknown command gets, at the ROM's prompt and at the shell's", () => {
  for (const shell of [false, true]) {
    const m = boot(card({ shell }));
    const where = shell ? "the shell" : "the ROM";
    assert.equal(m.command("USER 3"), m.command("NOSUCH 3").replaceAll("NOSUCH", "USER"), where);
    assert.match(m.command("USER 3"), /^USER 3\r\r\nUSER\?\r\n/, where);
    assert.equal(code(m), 0xff00, "a failed command");
    assert.equal(m.read(4), 0, "drive A:, user nibble zero");
    assert.deepEqual(m.violations, []);
  }
});

test("a program that sets area 3 and exits leaves the prompt in area 0, with no number", () => {
  for (const shell of [false, true]) {
    // DIR is a shell's: at the bare prompt A:SHELL.COM runs it.
    const image = card({ shell });
    if (!shell) volume(image, "A").write("SHELL.COM", SHELL_COM);
    const m = boot(image);
    const where = shell ? "the shell" : "the ROM";
    assert.match(m.command("AREA 3"), /\r\nA:SYSTEM>$/, `${where}: no number before the prompt, the same with the shell and without`);
    assert.equal(m.read(4), 0, "0004h: drive A:, user nibble zero");
    assert.match(m.command("AREA"), /\r\nAREA 0\r\n/, `${where}: function 32's query returns 0`);
    assert.match(m.command(`${shell ? "" : "A:SHELL.COM "}DIR HELLO.TXT`), /\r\nHELLO\.TXT +\d/, `${where}: the next command runs in area 0`);
    assert.match(m.command("ONLY3"), /\r\nONLY3\?\r\n/, `${where}: and not in area 3`);
    assert.deepEqual(m.violations, []);
  }
});

test("inside a program function 32 sets and returns the area, and a file made in area 3 is found there and not in area 0", () => {
  {
    const m = boot(card());
    assert.match(m.command("AREA 3 APART.DAT"), /\r\nKEPT APART\r\n/);
    assert.deepEqual(names(m, 3), ["APART.DAT", "ONLY3.COM"], "the card has it in area 3");
    assert.deepEqual(names(m, 0), ["AREA.COM", "HELLO.TXT"], "and not in area 0");
    assert.deepEqual(m.violations, []);
  }
  assert.match(boot(card()).command("AREA 0 SAME.DAT"), /\r\nMIXED\r\n/, "the program's own check fails when the two areas are one");
});

test("a file a program leaves in area 3 is not listed, typed, erased or run from the prompt", () => {
  // The ROM has no DIR of its own: at the bare prompt A:SHELL.COM runs one.
  const image = card();
  volume(image, "A").write("SHELL.COM", SHELL_COM);
  const bare = boot(image);
  bare.command("AREA 3 LEFT.DAT");
  assert.match(bare.command("A:SHELL.COM DIR LEFT.DAT"), /\r\n0 files, /, "DIR LEFT.DAT from the bare prompt");
  assert.doesNotMatch(bare.command("A:SHELL.COM DIR /W"), /LEFT/, "and DIR /W lists area 0");
  // TYPE and ERA are the shell's.
  const m = boot(card({ shell: true }));
  m.command("AREA 3 LEFT.DAT");
  assert.doesNotMatch(m.command("DIR"), /LEFT/, "DIR lists area 0");
  assert.match(m.command("DIR LEFT.DAT"), /\r\n0 files, /, "DIR LEFT.DAT");
  for (const line of ["TYPE LEFT.DAT", "ERA LEFT.DAT"]) assert.match(m.command(line), /\r\nNO FILE\r\n/, line);
  assert.match(m.command("ONLY3"), /\r\nONLY3\?\r\n/, "a program in area 3 is not found");
  assert.deepEqual(names(m, 3), ["LEFT.DAT", "ONLY3.COM"], "both are still on the card, in area 3");
  assert.deepEqual(m.violations, []);
});
