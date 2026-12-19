// TED and BAZC on the starter card's files: TED opens TIMES.BAS and
// F9 builds it with BAZC and comes back clean, F5 runs TIMES.BAS under BAZ,
// the interpreter, and comes back after a key, and a line with
// a syntax error brings TED back on that line from BAZC's TED.ERR, with the
// last TIMES.COM kept byte for byte; a project on B: builds with A:'s BAZC,
// which finds BAZC.RTL on the drive it was loaded from. Emulator evidence. TED.COM,
// BAZC.COM and BAZC.RTL are pinned inputs (test/inputs.json), the starter
// card's bytes (test/starter.test.mjs), with BAZ.COM for F5 and TED's symbol
// file for its cursor. The first test runs under the resident SHELL.SVC and
// the transient A:SHELL.COM.

import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { test } from "node:test";
import assert from "node:assert/strict";
import { ROOT, boot, fnPress, standardCard, volume, withShell } from "./lib/fixtures.mjs";
import { address, check, pinned, together } from "./lib/inputs.mjs";
import { reloads, transient, withTransient } from "./lib/transient.mjs";

const SYM = pinned("TED ted.sym");
const TED = together(pinned("TED.COM"), SYM);
const BAZC = pinned("BAZC.COM");
const RTL = pinned("BAZC.RTL");
const BAZ = pinned("BAZ.COM");
const SKIP = TED.skip || BAZC.skip || RTL.skip || BAZ.skip;
const SOURCE = readFileSync(resolve(ROOT, "programs/TIMES.BAS"), "utf8");
const CURSOR = address(SYM, "CURSOR"); // the cursor's offset in TED's text, from its symbol file (test/ted.test.mjs)
const LIMIT = 100_000_000; // each step's cycles: a stall fails in seconds, naming the step
const BAD = "95 PRINT (";
// TED's text holds CR LF: line 10 starts after nine lines and their ends.
const LINE10 = SOURCE.split("\n").slice(0, 9).reduce((n, l) => n + l.length + 2, 0);

// BAZC's progress spinner, a mark and a backspace each time, straight after
// its command line, taken out so that its message reads as the screen shows it.
const unspun = (t) => t.replace(/(BAZC [^\r]*\r\n)(?:[|\/\\-]\x08)+/g, "$1");
const sha = (image, drive, name) => createHash("sha256").update(volume(image, drive).read(name)).digest("hex");
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const bytes = (input) => new Uint8Array(readFileSync(input.path));
const names = (image, drive) => volume(image, drive).list().map((f) => f.name);
const text = (image, drive, name) => Buffer.from(volume(image, drive).read(name, { text: true })).toString();

/** Keys for M, each when it waits for one, then until it waits with nothing queued and DONE holds. */
function keys(m, s, what, done) {
  m.enqueueInput(s, "matrix");
  try {
    m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, what);
  } catch (e) {
    throw new Error(`${what}: not within ${LIMIT} cycles, pc ${m.pc.toString(16)}\n${m.screen().filter((l) => l.trim()).join("\n")}`);
  }
}

/** Function key F<D> as the console sends it: Fn with the digit on the matrix, the xterm sequence on serial; then as keys. */
function fkey(m, d, what, done = () => true) {
  fnPress(m, d);
  keys(m, "", what, done);
}

/** A card with the starter's TED, BAZC and BAZC.RTL on A:, and TIMES.BAS on DRIVE; SHELL.SVC, or with TRANS A:SHELL.COM, holds the prompt, so TED's chained lines come back to it. */
function card(drive, trans = false) {
  check(TED);
  check(BAZC);
  check(RTL);
  check(BAZ);
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", bytes(TED));
  a.write("BAZC.COM", bytes(BAZC));
  a.write("BAZC.RTL", bytes(RTL));
  a.write("BAZ.COM", bytes(BAZ));
  volume(image, drive).write("TIMES.BAS", Buffer.from(SOURCE), { text: true });
  return (trans ? withTransient : withShell)(image);
}

for (const trans of [false, true]) test(`TED on TIMES.BAS: F9 builds with BAZC and comes back clean, F5 runs TIMES.BAS under BAZ, and a syntax error brings TED back on its line, under ${trans ? "the transient A:SHELL.COM" : "SHELL.SVC"}`, { skip: SKIP, timeout: 1_800_000 }, () => {
  const image = card("A", trans);
  const m = boot(image, { tms: true, matrix: true });
  const loads = reloads(m);
  let mark = m.output.length;
  const since = () => unspun(m.text(mark));
  const status = () => m.screen()[23];
  /** F<D> until DONE; under the transient, its chain bypasses A:SHELL.COM. */
  const chained = (d, what, done) => {
    const n = loads();
    fkey(m, d, what, done);
    if (trans) assert.equal(loads(), n, `${what}: no intervening shell load`);
  };
  assert.equal(transient(m), trans, "the prompt's shell");
  keys(m, "ted times.bas\r", "TED", () => /TED +TIMES\.BAS/.test(status()));

  mark = m.output.length;
  chained(9, "the good build's return", () => /TED\r\n/.test(since()) && /TED\.PRJ: TIMES\.BAS/.test(status()));
  assert.match(m.text(mark), /A(:\S*)?>A:BAZC TIMES\.BAS\r\n(?:[|\/\\-]\x08)+COM written\r\n/, "BAZC's marks, each covered by the next and the last by its message");
  assert.match(since(), /A(:\S*)?>A:BAZC TIMES\.BAS\r\nCOM written\r\n/, "A:'s BAZC, the drive TED was loaded from");
  assert.ok(names(image, "A").includes("TIMES.COM"), "TIMES.COM on A:");
  assert.ok(!names(image, "A").includes("TED.ERR"), "no TED.ERR");
  assert.equal(word(m, CURSOR), 0, "back at the start");


  mark = m.output.length;
  fkey(m, 5, "TIMES's first question", () => /WHAT IS YOUR NAME\? $/.test(since()));
  const n = loads();
  keys(m, "TEC\r7\r", "the table and the wait", () => /Press a key/.test(since()));
  if (trans) assert.equal(loads(), n, "BAZ's end bypasses A:SHELL.COM");
  assert.match(since(), /A(:\S*)?>A:BAZ TIMES\.BAS\r\nHELLO FROM BASIC ON Tecos\.\r\n[^]* 12 X 7  = 84 \r\n[^]*GOODBYE, TEC!\r\n[^]*A(:\S*)?>A:TED\r\n/, "F5 ran TIMES.BAS under A:'s BAZ, then TED");
  assert.doesNotMatch(since(), /BAZC TIMES/, "F5 interprets the source: no build")
  keys(m, " ", "TED again", () => /L1 C1/.test(status()));
  assert.equal(word(m, CURSOR), 0, "the same place as before F5");
  const good = sha(image, "A", "TIMES.COM");
  const before = names(image, "A");

  // Line 10 becomes "95 PRINT (": in order, but its expression is unfinished.
  keys(m, "\x04".repeat(9), "line 10", () => /L10 C1/.test(status()));
  keys(m, `${BAD}\r`, "the bad line", () => /L11 C1/.test(status()));
  mark = m.output.length;
  chained(9, "the failed build's return", () => /TED\r\n/.test(since()) && /\?SYNTAX ERROR IN 95/.test(status()));
  // The console names BASIC line 95; TED's place, the file's line 10, comes
  // from BAZC's TED.ERR record, TIMES.BAS:10:1:, which TED takes.
  assert.match(since(), /A(:\S*)?>A:BAZC TIMES\.BAS\r\n\?SYNTAX ERROR IN 95\r\n/, "BAZC's message");
  assert.equal(word(m, CURSOR), LINE10, "at the error's line");
  assert.equal(text(image, "A", "TIMES.BAS").split("\n")[9], BAD, "F9 saved first");
  assert.equal(sha(image, "A", "TIMES.COM"), good, "the failed compile leaves the last TIMES.COM as it was");
  assert.deepEqual(names(image, "A"), before, "no temporary file left, and no TED.ERR once TED has it");
  keys(m, "\x11", "the prompt", () => /A(:\S*)?>$/.test(since()));
  assert.equal(transient(m), trans, "the prompt's shell at the end");
  assert.deepEqual(m.violations, []);
});

test("a project on B: builds with A:'s BAZC, which finds BAZC.RTL on its load drive", { skip: SKIP, timeout: 900_000 }, () => {
  const image = card("B");
  const m = boot(image, { tms: true, matrix: true });
  let mark = m.output.length;
  const since = () => unspun(m.text(mark));
  const status = () => m.screen()[23];
  keys(m, "b:\r", "B:", () => /B(:\S*)?>$/.test(since()));
  keys(m, "ted times.bas\r", "A:'s TED on B:'s file", () => /TED +TIMES\.BAS/.test(status()));
  mark = m.output.length;
  fkey(m, 9, "the build's return", () => /TED\r\n/.test(since()) && /TED\.PRJ: TIMES\.BAS/.test(status()));
  assert.match(since(), /A:BAZC TIMES\.BAS\r\nCOM written\r\n/, "A:'s BAZC");
  keys(m, "\x11", "the prompt", () => /B(:\S*)?>$/.test(since()));
  const onB = names(image, "B");
  assert.ok(onB.includes("TIMES.COM"), `TIMES.COM on B:: ${onB.join(" ")}`);
  assert.ok(!onB.includes("BAZC.RTL") && !onB.includes("TED.ERR"), onB.join(" "));
  assert.ok(!names(image, "A").includes("TIMES.COM"), "nothing written on A:");
  keys(m, "times\r", "TIMES on B:", () => /WHAT IS YOUR NAME\? $/.test(since()));
  assert.deepEqual(m.violations, []);
});
