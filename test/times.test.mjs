// TIMES.BAS, the starter's first BASIC program: print, input, a for loop
// and a little arithmetic, in the dialect BASEC compiles: numbered lines in
// ascending order, spaced out within 80 columns, with keywords in capitals
// and names in lower case. BASEC builds it on Tecos and TIMES runs on the
// VDP at 40 columns, turns away a number outside 1 to 12 and returns
// to the prompt. With VDP.SVC loaded and a JP held in RST 1, BASEC takes
// RST 1 while it compiles and gives the held JP back before it exits, TIMES runs, and the
// VDP is still the console. A failed compile's return code stops a chained
// line, and a compile onto a read-only drive fails through BASEC's own exit.
// Emulator evidence. BASEC.COM and BASEC.RTL are pinned inputs (test/inputs.json).

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, boot, standardCard, volume } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";
import { createContainer } from "../tools/lib/container.mjs";
import { TIMES_COM, check, pinned } from "./lib/inputs.mjs";

const BASEC = pinned("BASEC.COM");
const RTL = pinned("BASEC.RTL");
const SOURCE = readFileSync(resolve(ROOT, "programs/TIMES.BAS"), "utf8");
const LIMIT = 400_000_000;
// A number prints with a space each side, as in Microsoft BASIC, and TAB(4)
// and TAB(9) line up the X and the = whatever the numbers' widths.
const TABLE = Array.from({ length: 12 }, (_, i) => `${` ${i + 1} `.padEnd(4)}X 7 `.padEnd(9) + `= ${(i + 1) * 7} `);
const RUN = [
  "HELLO FROM BASIC ON Tecos.",
  "WHAT IS YOUR NAME? TEC",
  "HI, TEC.",
  "PICK A NUMBER, 1 TO 12? 13",
  "PLEASE PICK 1 TO 12.",
  "PICK A NUMBER, 1 TO 12? 7",
  "THE 7 TIMES TABLE:",
  ...TABLE,
  "THEY ADD UP TO 546 ",
  "THAT IS 45.5 ON AVERAGE.",
  "GOODBYE, TEC!",
];

/** A card with BASEC, its library and TIMES.BAS on A:, or on IMAGE's A:. */
function card(image = standardCard()) {
  check(BASEC);
  check(RTL);
  const a = volume(image, "A");
  a.write("BASEC.COM", new Uint8Array(readFileSync(BASEC.path)));
  a.write("BASEC.RTL", new Uint8Array(readFileSync(RTL.path)));
  a.write("TIMES.BAS", Buffer.from(SOURCE), { text: true });
  return image;
}

/** The BDOS 108 return code (test/chain.test.mjs). */
const code = (m) => m.read(m.sym("PRGCODE")) | (m.read(m.sym("PRGCODE") + 1) << 8);

/**
 * Plant a distinct JP in each of RST 1 to 6 at the prompt, RST 1's to
 * TEC_SVC: programs' slots and the debugger's (Origo KD-434), so the next
 * warm boot's sweep clears them (test/svc.test.mjs). Once a program has
 * changed RST 1, all eight bytes of each of the six as each sweep then finds
 * them are logged in SEEN. Returns RST 1's three bytes; PLANTED is all six.
 */
const SLOTS6 = [0x08, 0x10, 0x18, 0x20, 0x28, 0x30];
const six = (m) => SLOTS6.map((s) => Array.from({ length: 8 }, (_, i) => m.read(s + i)));
// SHELL.COM hands each line to the ROM by BDOS 47, whose warm boot sweeps
// RST 1 to 6, so the JPs go in as the next program starts at 0100h, after
// that sweep. HELD is what RST 1 holds once they are in.
function holdRst1(m, seen = [], planted = []) {
  const abicall = m.sym("TEC_SVC");
  const held = [0xc3, abicall & 0xff, abicall >> 8];
  const sweep = m.sym("PZSWP"), prev = m.mvWatch;
  const rst1 = () => [0, 1, 2].map((i) => m.read(0x08 + i));
  let swept = false, changed = false;
  m.mvWatch = (pc) => {
    if (!planted.length) {
      if (pc === sweep) swept = true;
      else if (swept && pc === 0x100) {
        SLOTS6.forEach((s, k) => {
          const to = k === 0 ? abicall : abicall + 0x10 * k;
          [0xc3, to & 0xff, to >> 8].forEach((b, i) => m.write(s + i, b));
        });
        planted.push(...six(m));
      }
    } else {
      changed ||= rst1().some((v, i) => v !== held[i]);
      if (pc === sweep && changed) seen.push(six(m));
    }
    prev?.(pc);
  };
  return held;
}

/** Keys for M, each when it waits for one, then until it waits with nothing queued and DONE holds. */
function keys(m, s, what, done) {
  m.enqueueInput(s, "matrix");
  m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, what);
}

/**
 * BASEC TIMES, then TIMES answered TEC, 13 and 7: the console's output from
 * the run. DURING runs at each step of the build.
 */
function buildAndRun(m, during = () => {}) {
  let mark = m.output.length;
  m.enqueueInput("basec times\r", "matrix");
  m.runUntilChecked(() => (m.pumpInput(), during(), !m.pending?.length && m.waitingForInput() && /COM written\r\n/.test(m.text(mark)) && m.ready()), LIMIT, "BASEC's build");
  mark = m.output.length;
  keys(m, "times\r", "the first question", () => /WHAT IS YOUR NAME\? $/.test(m.text(mark)));
  keys(m, "TEC\r", "the second question", () => /PICK A NUMBER, 1 TO 12\? $/.test(m.text(mark)));
  keys(m, "13\r", "the question again", () => /PLEASE PICK 1 TO 12\.\r\nPICK A NUMBER, 1 TO 12\? $/.test(m.text(mark)));
  keys(m, "7\r", "the table and the prompt", () => m.ready());
  return m.text(mark);
}

test("TIMES.BAS has ascending line numbers, fits 80 columns, and has its keywords in capitals and its names in lower case", () => {
  const lines = SOURCE.split("\n");
  assert.equal(lines.pop(), "", "ends with a newline");
  const numbers = lines.map((l) => Number(/^(\d+) \S/.exec(l)?.[1]));
  assert.ok(numbers.every((n, i) => n > 0 && (i === 0 || n > numbers[i - 1])), "numbered, ascending");
  assert.ok(lines.every((l) => l.length <= 80), "fits 80 columns");
  assert.ok(!SOURCE.includes("\t"), "spacing is independent of tab stops");
  // Outside strings and REM text, each word is a keyword in capitals or a name in lower case.
  const KEYWORDS = new Set(["REM", "PRINT", "INPUT", "IF", "OR", "THEN", "GOTO", "INT", "FOR", "TO", "NEXT", "TAB", "END"]);
  for (const l of lines) {
    const code = l.replace(/"[^"]*"/g, '""').replace(/\bREM\b.*/, "REM");
    for (const w of code.match(/[A-Za-z][A-Za-z0-9]*\$?/g) ?? []) {
      assert.ok(KEYWORDS.has(w.toUpperCase()) ? w === w.toUpperCase() : w === w.toLowerCase(), `${w} in ${l}`);
    }
  }
  for (const word of ["REM", "PRINT", "INPUT", "FOR", "NEXT"]) assert.match(SOURCE, new RegExp(`^\\d+ ${word} `, "m"), word);
  // REM text is written as sentences: each one starts with a capital, and a
  // REM line that carries on the sentence of the line before it may not.
  lines.forEach((l, i) => {
    if (!/^\d+ REM /.test(l)) return;
    const before = lines[i - 1] ?? "";
    const carries = /^\d+ REM /.test(before) && !/[.:]\s*$/.test(before);
    if (!carries) assert.match(l, /^\d+ REM [A-Z]/, `REM text as a sentence: ${l}`);
  });
});

test("BASEC builds TIMES on Tecos, and TIMES runs at 40 columns and returns to the prompt", { skip: BASEC.skip || RTL.skip, timeout: 900_000 }, () => {
  const image = card();
  const m = boot(image, { tms: true, matrix: true, width: 40 });
  const run = buildAndRun(m);
  assert.ok(run.includes(RUN.join("\r\n") + "\r\n"), run);
  const screen = m.screen().map((l) => l.trimEnd());
  while (!screen.at(-1)) screen.pop();
  assert.deepEqual(screen.slice(-RUN.length - 2, -1), [...RUN.map((l) => l.trimEnd()), ""], "the screen, no line wrapped");
  assert.match(screen.at(-1), /^A:\S*>$/, "then the prompt, with its volume");
  const com = Buffer.from(volume(image, "A").read("TIMES.COM"));
  // BASEC's output for this source: a restyle that changes the program's code
  // changes it.
  assert.equal(createHash("sha256").update(com).digest("hex"), TIMES_COM, "TIMES.COM's bytes");
  assert.deepEqual(m.violations, []);
});

test("with VDP.SVC loaded and a JP held in RST 1, BASEC takes RST 1 while it compiles and gives the JP back before it exits, TIMES runs, and the VDP is still the console", { skip: BASEC.skip || RTL.skip, timeout: 900_000 }, () => {
  // No GLCD, so the VDP.SVC line loads it and makes the VDP the console, at 40 columns.
  const m = boot(withTransient(card(), "VDP.SVC"), { tms: true, matrix: true, glcd: false });
  assert.ok(m.videoConsole(), "the VDP is the console");
  const head = m.read(m.sym("SVCHEAD")) << 8; // SERVICES is the shell's: the owner list read here
  assert.equal(String.fromCharCode(...Array.from({ length: 4 }, (_, i) => m.read(head + 17 + i))), "VDP ", "VDP.SVC loaded");
  // Once BASEC has taken RST 1, only BASEC's own restore puts the held JP back,
  // before its exit's warm boot sweeps RST 1 to 6.
  const seen = [], planted = [];
  const held = holdRst1(m, seen, planted);
  const rst1 = () => [0, 1, 2].map((i) => m.read(0x08 + i));
  let taken;
  const run = buildAndRun(m, () => {
    if (!taken && planted.length && rst1().some((b, i) => b !== held[i])) taken = rst1();
  });
  assert.ok(taken, "BASEC took RST 1 while it compiled");
  assert.deepEqual(seen[0], planted, "RST 1 to 6, all eight bytes each, as planted when BASEC's warm boot swept");
  assert.deepEqual(six(m), SLOTS6.map(() => [0, 0, 0, 0, 0, 0, 0, 0xc9]), "RST 1 to 6 swept after BASEC and TIMES");
  assert.ok(run.includes(RUN.join("\r\n") + "\r\n"), run);
  assert.ok(m.videoConsole(), "the VDP is still the console");
  keys(m, "dir times.*\r", "DIR", () => m.ready()); // SHELL.COM's listing
  const g = m.screen();
  assert.ok(g.some((l) => l.includes("TIMES.BAS")) && g.some((l) => l.includes("TIMES.COM")), g.join("\n"));
  assert.equal(g.filter((l) => l.trim()).at(-1), "A:SYSTEM>", "the VDP's prompt");
  assert.deepEqual(m.violations, []);
});

// KD-262 item 3: a failed compile sets the return code FF00h, as TAS does, so
// an & piece after it is skipped under the shell (test/chain.test.mjs).
test("a failed compile's return code stops a chained line: BASEC BAD &TIMES runs no TIMES, and BASEC TIMES &TIMES does", { skip: BASEC.skip || RTL.skip, timeout: 900_000 }, () => {
  const image = withTransient(card());
  volume(image, "A").write("BAD.BAS", Buffer.from("10 PRINT (\n"), { text: true });
  const m = boot(image, { tms: true, matrix: true });
  let mark = m.output.length;
  keys(m, "basec times &times\r", "the good chain", () => /WHAT IS YOUR NAME\? $/.test(m.text(mark)));
  assert.match(m.text(mark), /COM written\r\n[^]*HELLO FROM BASIC ON Tecos\./, "TIMES ran after a good compile");
  keys(m, "TEC\r7\r", "the prompt", () => m.ready());
  mark = m.output.length;
  keys(m, "basec bad &times\r", "the failed chain", () => (m.ready() && /A(:\S*)?>$/.test(m.text(mark))) || /WHAT IS YOUR NAME\? $/.test(m.text(mark)));
  const out = m.text(mark);
  assert.match(out, /\?SYNTAX ERROR IN 10/, "BASEC's error");
  assert.equal(code(m), 0xff00, "the return code");
  assert.doesNotMatch(out, /HELLO FROM BASIC|WHAT IS YOUR NAME/, `no TIMES after the failure:\n${out}`);
  assert.ok(!volume(image, "A").list().some((f) => f.name === "BAD.COM"), "no BAD.COM");
  assert.deepEqual(m.violations, []);
});

// BASEC sets CP/M 3's error mode FEh (BDOS function 45), so a disk error
// returns to it and it leaves through its own exit.
test("a compile onto a read-only drive fails with return code FF00h, gives back RST 1's held JP before it exits and ends at A>", { skip: BASEC.skip || RTL.skip, timeout: 900_000 }, () => {
  const image = card(createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
    { geometry: "G1M", label: "ARCHIVE", mount: "C", readOnly: true },
  ]));
  const c = volume(image, "C");
  c.write("TIMES.BAS", Buffer.from(SOURCE), { text: true });
  const m = boot(withTransient(image), { tms: true, matrix: true });
  const seen = [], planted = [];
  const held = holdRst1(m, seen, planted);
  const rst1 = () => [0, 1, 2].map((i) => m.read(0x08 + i));
  let taken = false;
  const mark = m.output.length;
  m.enqueueInput("basec c:times &type c:times.bas\r", "matrix");
  m.runUntilChecked(() => {
    m.pumpInput();
    taken ||= planted.length > 0 && rst1().some((b, i) => b !== held[i]);
    return !m.pending?.length && m.waitingForInput() && m.ready() && /A(:\S*)?>$/.test(m.text(mark));
  }, LIMIT, "the failed compile and the prompt");
  const out = m.text(mark);
  assert.match(out, /Bdos Err On C: R\/O/, "the BDOS's message, which returns");
  assert.match(out, /File I\/O failed\r\n\r\nA(:\S*)?>$/, `BASEC's failure, then the & piece skipped:\n${out}`);
  assert.doesNotMatch(out, /10 REM/, "TYPE didn't run");
  assert.ok(taken, "BASEC took RST 1 while it compiled");
  assert.deepEqual(seen[0], planted, "RST 1 to 6 as planted when BASEC's warm boot swept");
  assert.deepEqual(rst1(), [0, 0, 0], "RST 1 swept after the failure");
  assert.equal(code(m), 0xff00, "the return code, which the skipped piece leaves");
  // A guard only: the emulated read-only volume keeps C: as it was whatever BASEC does.
  assert.deepEqual(volume(image, "C").list().map((f) => f.name), ["TIMES.BAS"], "C: unchanged");
  assert.equal(m.read(4) & 15, 0, "A: still current");
  assert.deepEqual(m.violations, []);
});

// A program that claims the VDP through CALL and then stops on an
// error: BASEC's runtime gives the display back before it prints, so the
// message shows on the console.
test("a program that claims the display and then fails shows its error on the console", { skip: BASEC.skip || RTL.skip, timeout: 900_000 }, () => {
  const image = card();
  const program = [
    "10 REM Claim the display, then fail",
    "20 DEF CALL vi = ROM 3",
    "30 CALL vi, b = 1",
    "40 PRINT 1 / 0",
    "",
  ].join("\n");
  volume(image, "A").write("CLAIM.BAS", Buffer.from(program), { text: true });
  const m = boot(image, { tms: true, matrix: true, width: 40 });
  let mark = m.output.length;
  keys(m, "basec claim\r", "BASEC's build", () => m.ready() && /A(:\S*)?>$/.test(m.text(mark)));
  assert.match(m.text(mark), /COM written\r\n/);
  mark = m.output.length;
  keys(m, "claim\r", "the failed run", () => m.ready() && /A(:\S*)?>$/.test(m.text(mark)));
  assert.match(m.text(mark), /\?DIVISION BY ZERO ERROR IN 40/, "the error, printed");
  assert.ok(m.videoConsole(), "the VDP is the console again");
  assert.ok(m.screen().some((l) => /^\?DIVISION BY ZERO ERROR IN 40/.test(l)), `on the screen:\n${m.screen().join("\n")}`);
  assert.deepEqual(m.violations, []);
});

// BASEC renames the old TIMES.COM to BZnnnnnn.$$B while the new one goes in. A
// backup of that name left by an interrupted build must not stop the next.
test("a leftover BZ000000.$$B doesn't stop BASEC TIMES replacing TIMES.COM", { skip: BASEC.skip || RTL.skip, timeout: 900_000 }, () => {
  const image = card();
  const a = volume(image, "A");
  const stale = new Uint8Array(128).fill(0xc9);
  const leftover = new Uint8Array(128).fill(0x55);
  a.write("TIMES.COM", stale);
  a.write("BZ000000.$$B", leftover);
  const m = boot(image, { tms: true, matrix: true, width: 40 });
  const mark = m.output.length;
  keys(m, "basec times\r", "BASEC's build", () => m.ready() && /A(:\S*)?>$/.test(m.text(mark)));
  assert.match(m.text(mark), /COM written\r\n/);
  assert.equal(code(m), 0, "no failure");
  const after = volume(image, "A");
  assert.equal(createHash("sha256").update(Buffer.from(after.read("TIMES.COM"))).digest("hex"), TIMES_COM, "the new TIMES.COM");
  assert.deepEqual(Array.from(after.read("BZ000000.$$B").subarray(0, 128)), Array.from(leftover), "the leftover, as it was");
  assert.deepEqual(after.list().map((f) => f.name).filter((n) => /\$\$/.test(n)), ["BZ000000.$$B"], "no other temporary file");
  assert.deepEqual(m.violations, []);
});
