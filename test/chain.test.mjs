// The chained command line under SHELL.COM: a line, typed,
// from STARTUP.CMD or from BDOS function 47, split at ! and at an & after a
// blank, its rest kept by the shell over each program's warm boot; a piece
// after & run only after a command that did not fail; ^C, a BDOS error's exit
// and a reset dropping the rest; and KE-127's fix. Every card boots with the
// shell holding the prompt. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createContainer } from "../tools/lib/container.mjs";
import { Machine } from "./lib/machine.mjs";
import { MARKS, PUT_COM, TEST_CLOCK, boot, marked, program, romFor, standardCard, volume } from "./lib/fixtures.mjs";
import { SHELL_COM, withTransient } from "./lib/transient.mjs";

const SAY = (await program("say")).bytes; // prints SAY
const RC = (await program("rc")).bytes;
const LINE = (await program("line")).bytes;
const CHAIN = (await program("chain")).bytes;
const raw = (text) => Buffer.from(text, "latin1");

/** CHAIN.COM with BYTES at its DMA address, STR. */
export const chainWith = (bytes) => Uint8Array.from([...CHAIN, ...bytes]);
/** CHAIN.COM chaining TEXT, ended by a 0. */
export const chainTo = (text) => chainWith([...raw(text), 0]);

/** The marker files these tests type: few enough that DIR lists A: without a pause. */
const USED = Object.fromEntries([0, 2, 3, 4, 5, 6, 7].map((n) => [n, MARKS[n]]));

/** A card with the test's programs and marker files on A:, FILES, and a STARTUP.CMD of SHELL.COM then STARTUP's lines. */
function card(files = {}, image = standardCard(), startup = []) {
  const a = volume(image, "A");
  for (const [n, b] of Object.entries({ "SAY.COM": SAY, "RC.COM": RC, "LINE.COM": LINE, ...USED, ...files })) a.write(n, b);
  return withTransient(image, ...startup);
}

const code = (m) => m.read(m.sym("PRGCODE")) | (m.read(m.sym("PRGCODE") + 1) << 8);
/** The shell's prompt, reading a typed line: nothing left of a line, a script or startup. */
const idle = (m, from) => m.ready() && /[A-P](:\S*)?>$/.test(m.text(from));

/** Type LINE and run to the prompt that follows its last piece: the text since. */
function run(m, line, max = 600_000_000) {
  const from = m.output.length;
  m.type(`${line}\r`);
  m.runUntil(() => idle(m, from), max, `the prompt after ${JSON.stringify(line)}`);
  return m.text(from);
}

const count = (text, re) => (text.match(re) ?? []).length;

test("SH8 a line of two, three and four pieces runs each in turn, each echoed after its prompt", () => {
  const m = boot(card());
  assert.equal(run(m, "say!say"), "say!say\r\r\nSAY\r\nA:SYSTEM>say\r\nSAY\r\nA:SYSTEM>");
  assert.equal(count(run(m, "SAY!SAY!SAY"), /\nSAY\r/g), 3);
  assert.equal(run(m, "SAY!TYPE 3!TYPE 0!SAY"), "SAY!TYPE 3!TYPE 0!SAY\r\r\nSAY\r\nA:SYSTEM>TYPE 3\r\n#3\r\n\r\nA:SYSTEM>TYPE 0\r\n#0\r\n\r\nA:SYSTEM>SAY\r\nSAY\r\nA:SYSTEM>");
  run(m, "TYPE 3");
  assert.equal(marked(m), 3);
});

test("SH8 a startup line holding ! runs all its pieces before the next startup line", () => {
  const m = boot(card({}, standardCard(), ["SAY!TYPE 2!TYPE 0", "SAY!TYPE 5"]));
  m.runUntil(() => idle(m, 0), 600_000_000, "the prompt");
  assert.match(m.text(0), /A(:\S*)?>SAY\r\nSAY\r\nA(:\S*)?>TYPE 2\r\n#2\r\n\r\nA(:\S*)?>TYPE 0\r\n#0\r\n\r\nA(:\S*)?>SAY\r\nSAY\r\nA(:\S*)?>TYPE 5\r\n#5\r\n\r\nA(:\S*)?>$/);
  assert.equal(marked(m), 5);
});

test("SH8 & runs a piece after a success, and not after a program's FF00h, FFFEh or NAME?", () => {
  // PFFFF.COM: PRGCODE set to FFFFh by hand, which function 108 can't set, since it reads the code.
  const at = romFor().symbols.get("PRGCODE");
  const m = boot(card({ "PFFFF.COM": Uint8Array.from([0x21, 0xff, 0xff, 0x22, at & 0xff, at >> 8, 0xc9]) }));
  assert.equal(count(run(m, "SAY &SAY"), /\nSAY\r/g), 2);
  assert.equal(count(run(m, "RC 0001 &SAY"), /\nSAY\r/g), 1, "1 is no failure");
  assert.equal(count(run(m, "RC FEFF &SAY"), /\nSAY\r/g), 1, "FEFFh is no failure");
  assert.equal(count(run(m, "RC FF00 &SAY"), /\nSAY\r/g), 0);
  assert.equal(count(run(m, "RC FFFE &SAY"), /\nSAY\r/g), 0);
  const missing = run(m, "NOSUCH &SAY");
  assert.match(missing, /NOSUCH\?\r\n\r\nA(:\S*)?>$/, "the skipped piece is not echoed");
  assert.equal(code(m), 0xff00, "a command not found sets FF00h");
  const lead = run(m, "&SAY");
  assert.match(lead, /&SAY\?/, "an & that starts a line is refused: it would test the last line's code");
  assert.equal(count(lead, /\nSAY\r/g), 0);
  assert.equal(count(run(m, "PFFFF &SAY"), /\nSAY\r/g), 1, "FFFFh is no failure");
});

/** The page-zero state, stack and DMA a program starts with, at 0100h. */

test("SH8 a chained command missing, unreadable or too large reaches NAME? and the prompt", () => {
  const huge = new Uint8Array(0xc000).fill(0xc9);
  const m = boot(card({ "CHAIN.COM": chainTo("NOSUCH"), "C2.COM": chainTo("HUGE"), "C3.COM": chainTo("SAY"), "HUGE.COM": huge }));
  assert.match(run(m, "CHAIN"), /A(:\S*)?>NOSUCH\r\nNOSUCH\?\r\n\r\nA(:\S*)?>$/);
  assert.match(run(m, "C2"), /A(:\S*)?>HUGE\r\nHUGE\?\r\n\r\nA(:\S*)?>$/);
  // A read that returns an error: LOADCOM's end with A = 2.
  let armed = false;
  const step = m.step.bind(m);
  m.step = () => {
    if (armed && m.pc === m.sym("LOADEND")) [(m.cpu.cpu.a = 2), (armed = false)];
    return step();
  };
  const from = m.output.length;
  m.type("C3\r");
  m.runUntil(() => m.pc === 0x100, 200_000_000, "C3");
  armed = true;
  m.runUntil(() => idle(m, from), 400_000_000, "the prompt");
  assert.match(m.text(from), /A(:\S*)?>SAY\r\nSAY\?\r\n\r\nA(:\S*)?>$/);
  assert.equal(code(m), 0xff00);
});

test("SH8 ^C at a program's line input drops the rest of the line", () => {
  const m = boot(card());
  const from = m.output.length;
  m.type("LINE!SAY!TYPE 2\r");
  m.runUntil(() => m.waitingForInput() && m.read(m.sym("HFLAG")) === 0 && m.text(from).endsWith("TYPE 2\r\r\n"), 200_000_000, "LINE's input");
  m.type("\x03");
  m.runUntil(() => idle(m, from), 400_000_000, "the prompt");
  assert.match(m.text(from), /TYPE 2\r\r\n\r\nA(:\S*)?>$/, "^C ends the line with no echo");
  assert.equal(count(m.text(from), /\nSAY\r/g), 0);
  assert.equal(marked(m), 0);
});

/** Type LINE, answer the BDOS error it meets with a key, and run to the prompt: the text since. */
function runError(m, line, err) {
  const from = m.output.length;
  m.type(`${line}\r`);
  m.runUntil(() => m.waitingForInput() && err.test(m.text(from)), 200_000_000, `the error in ${JSON.stringify(line)}`);
  m.type("\r");
  m.runUntil(() => idle(m, from), 400_000_000, "the prompt");
  return m.text(from);
}

// ROX.COM: function 28 makes the current drive read-only, then function 22 makes the file in 5Ch.
const ROX = Uint8Array.from([0x0e, 28, 0xcd, 5, 0, 0x11, 0x5c, 0, 0x0e, 22, 0xcd, 5, 0, 0xc9]);

test("SH8 a read-only drive's exit drops the rest of the line", () => {
  const m = boot(card({ "ROX.COM": ROX }));
  const out = runError(m, "ROX NEW.DAT!SAY!TYPE 2", /Bdos Err On A: R\/O/);
  assert.equal(count(out, /\nSAY\r/g), 0);
  assert.equal(marked(m), 0);
  assert.equal(volume(m.sdImage, "A").find("NEW.DAT"), undefined, "nothing made");
});

test("SH8 PUT's NO SPACE sets FF00h by function 108: a full directory and a full disk", () => {
  const full = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G1M", label: "DIRS", mount: "B" },
    { geometry: "G1M", label: "DATA", mount: "C" },
  ]);
  const b = volume(full, "B");
  for (let i = 0; i < 256; i += 1) b.write(`F${i}.DAT`, new Uint8Array(1));
  const c = volume(full, "C");
  c.write("BIG.DAT", new Uint8Array(c.freeBytes()));
  const m = boot(card({ "PUT.COM": PUT_COM }, full));
  for (const drive of ["B", "C"]) {
    const out = run(m, `PUT 1 ${drive}:X.COM &SAY &TYPE 2`);
    assert.match(out, /NO SPACE/, drive);
    assert.equal(count(out, /\nSAY\r/g), 0, drive);
    assert.equal(code(m), 0xff00, drive);
    assert.equal(marked(m), 0, drive);
  }
});

/** A card with LONG.TXT of 30 lines on A:, and 200 files on B:, for TYPE's and DIR's [more] on serial's 24 rows. */

/** Type LINE, answer its first [more] with KEY, and run to the prompt: the text since. */

/** What X.COM, 128 bytes of RET, finds at 0100h and in the tail when it starts. SHELL.COM's own entries are left out. */
function atEntry(m, tails = []) {
  const got = [];
  const step = m.step.bind(m);
  const shell = () => SHELL_COM.subarray(0, 8).every((v, i) => m.read(0x100 + i) === v);
  m.step = () => {
    if (m.pc === 0x100 && !shell()) {
      got.push({ b100: m.read(0x100), tail: m.read(0x80), last: m.read(0xff) });
      tails.push(Array.from({ length: 127 }, (_, i) => m.read(0x81 + i)));
    }
    return step();
  };
  return got;
}
const X128 = new Uint8Array(128).fill(0xc9);

test("SH8 KE-127: a startup line of 128 characters runs its first 127, and leaves 0100h as loaded", () => {
  const line = `X ${"A".repeat(126)}`;
  assert.equal(line.length, 128);
  // The ROM's own startup line, with no shell.
  const image = card({ "X.COM": X128 });
  volume(image, "A").write("STARTUP.CMD", raw(line));
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK });
  const got = atEntry(m);
  m.runUntil(() => idle(m, 0), 400_000_000, "the prompt");
  assert.deepEqual(got, [{ b100: 0xc9, tail: 126, last: 0 }]);
  assert.match(m.text(0), new RegExp(`A:SYSTEM>X ${"A".repeat(125)}\\r`));
});

