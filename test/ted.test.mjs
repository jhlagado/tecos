// TED, the editor of the other study's tools, on Tecos: it edits, saves and
// reopens a file at every console's size, opens at a line, and runs the round
// of F9, ^T D and F5 with TAS, under the shell, A:SHELL.COM. Emulator
// evidence. TED.COM, its symbol file and TAS.COM are pinned inputs
// (test/inputs.json). CURSOR, LENGTH and TEXCAP are TED's own words, read by
// label from the symbol file of the same TED build, since its workspace moves
// with each build.

import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { test } from "node:test";
import assert from "node:assert/strict";
import { ROOT, TEST_CLOCK, boot, fnPress, romFor, standardCard, startupFile, volume, withDisplay } from "./lib/fixtures.mjs";
import { displayFiles } from "../tools/lib/starter.mjs";
import { createContainer, parseContainer } from "../tools/lib/container.mjs";
import { address, check, pinned, together } from "./lib/inputs.mjs";
import { reloads, transient, withTransient } from "./lib/transient.mjs";
import { Machine } from "./lib/machine.mjs";
import { cacheState } from "./lib/cache-pending.mjs";
import { publicContext } from "./lib/public-caller.mjs";

const SYM = pinned("TED ted.sym");
const TED = together(pinned("TED.COM"), SYM);
const TAS = pinned("TAS.COM");
const CURSOR = address(SYM, "CURSOR"); // the cursor's offset in the text
const LENGTH = address(SYM, "LENGTH"); // the document's length
const TEXCAP = address(SYM, "TEXCAP"); // the room for edits in RAM
const NOTES = "hello\nsecond line\n";
const EDITED = "hello\nYsecond line\n";
// Line 2 fails: 256 doesn't fit A. A ';' typed at the error's column makes it a comment.
const BAD = ' ORG 100H\n LD A,256\n LD DE,MSG\n LD C,9\n CALL 5\n RET\nMSG: DB "HI",13,10,"$"\n';
const FIXED = BAD.replace(" LD A,256", " ;LD A,256");
const LIMIT = 100_000_000; // each step's cycles: a stall fails in seconds, naming the step

const tedBytes = () => new Uint8Array(readFileSync(TED.path));
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const text = (image, drive, name) => Buffer.from(volume(image, drive).read(name, { text: true })).toString();

/** Keys for M, each when it waits for one, then until it waits with nothing queued and DONE holds. */
function keys(m, s, what, done = () => true) {
  m.enqueueInput(s, m.videoConsole() ? "matrix" : "serial");
  try {
    m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, what);
  } catch (e) {
    const screen = m.videoConsole() ? m.screen().filter((l) => l.trim()).join("\n") : m.text(0).slice(-600);
    throw new Error(`${what}: no within ${LIMIT} cycles, ${m.pending?.length ?? 0} keys unread, pc ${m.pc.toString(16)}\n${screen}`);
  }
}

/** Function key F<D> as the console sends it: Fn with the digit on the matrix, the xterm sequence on serial; then as keys. */
function fkey(m, d, what, done = () => true) {
  if (!m.videoConsole()) return keys(m, d === 9 ? "\x1b[20~" : d === 5 ? "\x1b[15~" : "\x1bOR", what, done);
  fnPress(m, d);
  keys(m, "", what, done);
}

function editOnTecOs({ tms, cols = 80 }) {
  check(TED);
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", tedBytes());
  a.write("NOTES.TXT", Buffer.from(NOTES), { text: true });
  // Without the VDP, the GLCD: GLCD.SVC's console since KD-488.
  const display = tms ? undefined : "glcd";
  let m = boot(image, { tms, width: cols, matrix: true, display });
  const screen = () => (tms ? m.screen() : m.glcdScreen());
  m.typeMatrix("ted notes.txt\r");
  m.runUntilChecked(() => m.waitingForInput() && screen()[0] === "hello", 400_000_000, "the editor's first screen");
  const rows = tms ? 24 : 8;
  assert.equal(screen().length, rows);
  assert.deepEqual([m.read(m.sym("VWID")), m.read(m.sym("VHGT"))], tms ? [cols, 24] : [21, 8], "the console's geometry");
  assert.match(screen()[rows - 1], /NOTES/, "status row on the last line");
  m.typeMatrix("\x04Y"); // down arrow, then Y
  m.typeMatrix("\x13"); // ^S save
  m.runUntilChecked(() => m.waitingForInput() && text(image, "A", "NOTES.TXT") === EDITED, 400_000_000, "the saved file on the card");
  m.typeMatrix("\x11"); // ^Q quit
  m.runUntilChecked(() => m.waitingForInput() && screen().some((l) => /^A(:\S*)?>/.test(l)), 400_000_000, "the prompt");
  assert.deepEqual(m.violations, []);

  // Power cycle and open it again.
  m = boot(image, { tms, width: cols, matrix: true, display, ramFill: 0x76 });
  m.typeMatrix("ted notes.txt\r");
  m.runUntilChecked(() => m.waitingForInput() && screen()[1] === "Ysecond line", 400_000_000, "the saved text");
  m.typeMatrix("\x11");
  m.runUntilChecked(() => m.waitingForInput() && screen().some((l) => /^A(:\S*)?>/.test(l)), 400_000_000, "the prompt");
}

for (const cols of [80, 40, 32]) {
  test(`TED edits, saves and reopens a file on Tecos with the VDP (${cols} x 24)`, { skip: TED.skip, timeout: 900_000 }, () => {
    editOnTecOs({ tms: true, cols });
  });
}

test("TED does the same on the GLCD (21 x 8)", { skip: TED.skip, timeout: 900_000 }, () => {
  editOnTecOs({ tms: false });
});

test("the line argument: TED NOTES.TXT 2 opens at line 2", { skip: TED.skip, timeout: 900_000 }, () => {
  check(TED);
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", tedBytes());
  a.write("NOTES.TXT", Buffer.from(NOTES), { text: true });
  const m = boot(image, { tms: true, matrix: true });
  keys(m, "ted notes.txt 2\r", "TED at line 2", () => m.screen()[0] === "hello" && /L2 C1/.test(m.screen()[23]));
  keys(m, "Y\x13", "the save", () => text(image, "A", "NOTES.TXT") === EDITED);
  keys(m, "\x11", "the prompt", () => m.screen().some((l) => /^A(:\S*)?>/.test(l)));
});

test("a text file padded with 00h to its record's end, with no ^Z, opens in TED with no error", { skip: TED.skip, timeout: 900_000 }, () => {
  check(TED);
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", tedBytes());
  // As an older copy onto the card made it: CR LF lines, then 00h to 128 bytes.
  const body = Buffer.from(NOTES.replace(/\n/g, "\r\n"), "latin1");
  a.write("NOTES.TXT", Buffer.concat([body, Buffer.alloc(128 - body.length)]));
  const m = boot(image, { tms: true, matrix: true });
  keys(m, "ted notes.txt\r", "TED", () => m.screen()[0] === "hello" && /NOTES/.test(m.screen()[23]));
  assert.deepEqual(m.screen().slice(0, 3).map((l) => l.trimEnd()), ["hello", "second line", ""], "the text, and nothing after it");
  assert.doesNotMatch(m.screen().join("\n"), /error/i);
  keys(m, "\x11", "the prompt", () => m.screen().some((l) => /^A(:\S*)?>/.test(l)));
  assert.deepEqual(m.violations, []);
});

test("a byte TED refuses stops it with EDIT error 03 and the byte's line and column", { skip: TED.skip, timeout: 900_000 }, () => {
  check(TED);
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", tedBytes());
  // 01h, a control TED refuses, at line 3, column 5.
  a.write("BAD.TXT", Buffer.from("one\ntwo\nthre\x01e\n", "latin1"), { text: true });
  const m = boot(image, { tms: true, matrix: true });
  const mark = m.output.length;
  keys(m, "ted bad.txt\r", "the refusal", () => m.ready() && /A(:\S*)?>$/.test(m.text(mark)));
  assert.match(m.text(mark), /EDIT error 03 L3 C5/);
  assert.deepEqual(m.violations, []);
});

/**
 * The round on DRIVE: F9 fails and opens at the error; the fix, F9 again, F5 runs
 * the program, and a key brings TED back at the same place. TED and TAS are on
 * DRIVE: the CCP looks for a command on the current drive only. With TRANS,
 * the prompt is A:SHELL.COM, absent during TED's chains.
 */
function round({ drive = "A", tms = true }) {
  check(TED);
  check(TAS);
  const image = standardCard();
  const d = volume(image, drive);
  d.write("TED.COM", tedBytes());
  d.write("TAS.COM", new Uint8Array(readFileSync(TAS.path)));
  d.write("HELLO.ASM", Buffer.from(BAD), { text: true });
  withTransient(image); // TED's chained lines come back to the shell
  const m = boot(image, tms ? { tms: true, matrix: true } : {});
  const loads = reloads(m);
  let mark = m.output.length;
  const since = () => m.text(mark);
  const status = () => (tms ? m.screen()[23] : since().split("\x1b[24;1H").at(-1));
  /** F<D> until DONE; its chain bypasses A:SHELL.COM. */
  const chained = (d, what, done) => {
    const n = loads();
    fkey(m, d, what, done);
    assert.equal(loads(), n, `${what}: no intervening shell load`);
  };
  assert.ok(transient(m), "the prompt's shell");
  if (drive !== "A") keys(m, `${drive}:\r`, "the drive", () => new RegExp(`${drive}(:\\S*)?>$`).test(since()));
  keys(m, "ted hello.asm\r", "TED", () => /TED +HELLO\.ASM/.test(status()));

  mark = m.output.length;
  chained(9, "the failed build's return", () => /TED\r\n/.test(since()) && /operands are not valid/.test(status()));
  assert.equal(word(m, CURSOR), 12, "at line 2, column 2: the error's place");
  assert.equal(volume(image, drive).list().some((f) => f.name === "HELLO.COM"), false, "a failed build leaves no HELLO.COM");

  keys(m, ";", "the fix", () => /L2 C3/.test(status()));
  mark = m.output.length;
  chained(9, "the good build's return", () => /TED\r\n/.test(since()) && /TED\.PRJ: HELLO\.ASM/.test(status()));
  assert.match(since(), /HELLO\.COM written/);
  assert.equal(text(image, drive, "HELLO.ASM"), FIXED, "F9 saves first");
  assert.equal(word(m, CURSOR), 13);

  mark = m.output.length;
  chained(5, "the program and the wait", () => /Press a key/.test(since()));
  assert.match(since(), new RegExp(`${drive}(:\\S*)?>HELLO\\r\\nHI\\r\\n`), "HELLO ran");
  keys(m, " ", "TED again", () => /L2 C3/.test(status()));
  assert.equal(word(m, CURSOR), 13, "the same place as before F5");
  keys(m, "\x11", "the prompt", () => new RegExp(`${drive}(:\\S*)?>$`).test(since()));
  assert.ok(transient(m), "the prompt's shell after the round");
  assert.deepEqual(m.violations, []);
  const names = volume(image, drive).list().map((f) => f.name);
  for (const n of ["HELLO.COM", "HELLO.TBG", "TED.PRJ", "TED.SES"]) assert.ok(names.includes(n), `${n} on ${drive}:`);
}

test("the transient shell stays out of the TED round on B:", { skip: TED.skip || TAS.skip, timeout: 1_800_000 }, () => {
  round({ drive: "B" });
});

test("the round on A: with a serial terminal", { skip: TED.skip || TAS.skip, timeout: 1_800_000 }, () => {
  round({ drive: "A", tms: false });
});

test("the round on A: with the VDP under the transient A:SHELL.COM", { skip: TED.skip || TAS.skip, timeout: 1_800_000 }, () => {
  round({ drive: "A" });
});

// A HELLO.COM from an earlier build that prints X: F5 on a source that fails
// must not run it.
const STALE = Uint8Array.of(0x0e, 2, 0x1e, 0x58, 0xcd, 5, 0, 0xc9);

/**
 * F5 with no F9 first: the build fails, the stale HELLO.COM stays unrun and
 * TED opens at the error; after the fix F5 builds and runs HELLO, and a key
 * reopens the saved file at the same place. TRANS as for round.
 */
function directRun() {
  check(TED);
  check(TAS);
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", tedBytes());
  a.write("TAS.COM", new Uint8Array(readFileSync(TAS.path)));
  a.write("HELLO.ASM", Buffer.from(BAD), { text: true });
  a.write("HELLO.COM", STALE);
  withTransient(image);
  const m = boot(image, { tms: true, matrix: true });
  const loads = reloads(m);
  let mark = m.output.length;
  const since = () => m.text(mark);
  const status = () => m.screen()[23];
  assert.ok(transient(m), "the prompt's shell");
  keys(m, "ted hello.asm\r", "TED", () => /TED +HELLO\.ASM/.test(status()));

  mark = m.output.length;
  let n = loads();
  fkey(m, 5, "the failed build's return", () => /TED\r\n/.test(since()) && /operands are not valid/.test(status()));
  assert.equal(loads(), n, "the failed F5 bypasses A:SHELL.COM");
  assert.doesNotMatch(since(), />HELLO\b|Press a key/, "the stale HELLO.COM does not run");
  assert.equal(word(m, CURSOR), 12, "at line 2, column 2: the error's place");
  assert.deepEqual(volume(image, "A").read("HELLO.COM").subarray(0, STALE.length), STALE, "the failed build leaves HELLO.COM as it was");

  keys(m, ";", "the fix", () => /L2 C3/.test(status()));
  mark = m.output.length;
  n = loads();
  fkey(m, 5, "the program and the wait", () => /Press a key/.test(since()));
  assert.equal(loads(), n, "the good F5 bypasses A:SHELL.COM");
  assert.match(since(), /HELLO\.COM written/, "F5 builds first");
  assert.match(since(), /A(:\S*)?>HELLO\r\nHI\r\n/, "the new HELLO ran");
  assert.equal(text(image, "A", "HELLO.ASM"), FIXED, "F5 saves first");
  keys(m, " ", "TED again", () => /L2 C3/.test(status()) && m.screen()[1].startsWith(" ;LD A,256"));
  assert.equal(word(m, CURSOR), 13, "the same place as before F5");
  keys(m, "\x11", "the prompt", () => /A(:\S*)?>$/.test(since()));
  assert.ok(transient(m), "the prompt's shell at the end");
  assert.deepEqual(m.violations, []);
}

test("F5 on a failing source with a stale HELLO.COM runs nothing, then builds and runs once fixed, under A:SHELL.COM", { skip: TED.skip || TAS.skip, timeout: 1_800_000 }, () => {
  directRun();
});

test("TED B:HELLO.ASM from A: opens B:'s file, and F9 builds it on B: with A:'s TAS", { skip: TED.skip || TAS.skip, timeout: 600_000 }, () => {
  check(TED);
  check(TAS);
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", tedBytes());
  a.write("TAS.COM", new Uint8Array(readFileSync(TAS.path)));
  volume(image, "B").write("HELLO.ASM", Buffer.from(BAD), { text: true });
  const m = boot(withTransient(image), { tms: true, matrix: true });
  const status = () => m.screen()[23];
  keys(m, "ted b:hello.asm\r", "TED on B:'s file", () => /TED .*HELLO\.ASM/.test(status()));
  let mark = m.output.length;
  fkey(m, 9, "the failed build's return", () => /TED\r\n/.test(m.text(mark)) && /operands are not valid/.test(status()));
  assert.equal(word(m, CURSOR), 12, "at the error's line and column");
  keys(m, ";", "the fix", () => /L2 C3/.test(status()));
  mark = m.output.length;
  fkey(m, 9, "the good build's return", () => /TED\r\n/.test(m.text(mark)) && /HELLO\.COM written/.test(m.text(mark)));
  keys(m, "\x11", "the prompt", () => /A(:\S*)?>$/.test(m.text(mark)));
  assert.equal(text(image, "B", "HELLO.ASM"), FIXED, "saved on B:");
  const onB = volume(image, "B").list().map((f) => f.name);
  assert.ok(onB.includes("HELLO.COM"), `HELLO.COM on B:: ${onB.join(" ")}`);
  assert.equal(m.read(4) & 15, 0, "the current drive still A:");
  assert.deepEqual(m.violations, []);
});

// TED keeps its document on the card and only its edits in RAM, so a file
// is not bounded by the TPA: up to 65,535 bytes, its offsets being 16-bit.
// TEXCAP is the room left for the edits.
const bigFile = (bytes) => {
  const line = Buffer.from("x".repeat(62) + "\r\n", "latin1");
  return Buffer.concat(Array.from({ length: bytes / 64 }, () => line));
};

test("TED opens 64,000 bytes, refuses 65,664 and retains edit space under the shell", { skip: TED.skip, timeout: 900_000 }, async () => {
  check(TED);
  const files = await displayFiles(ROOT);
  for (const board of [{ glcd: false }, { tms: true, matrix: true, glcd: true }]) {
    const image = createContainer(
      [
        { geometry: "G1M", label: "SYSTEM", mount: "A" },
        { geometry: "G8M", label: "WORK", mount: "B" },
        { geometry: "G1M", label: "PROJECTS", mount: "C" },
        { geometry: "G1M", label: "GAMES" },
        { geometry: "G1M", label: "SPARE" },
      ],
      { drives: 4 },
    );
    const a = volume(image, "A");
    for (const f of files) a.write(f.name, f.bytes);
    a.write("TED.COM", tedBytes());
    a.write("BIG.TXT", bigFile(64_000));
    a.write("HUGE.TXT", bigFile(65_664));
    const m = boot(image, board);
    assert.ok(transient(m));
    const where = board.tms ? "on a board with both" : "with no display";
    keys(m, "ted big.txt\r", "TED on the 64,000-byte file", () => /TED +BIG\.TXT/.test(m.text(0)));
    assert.equal(word(m, LENGTH), 64_000, `the whole file ${where}`);
    const floor = 23_110;
    assert.ok(word(m, TEXCAP) >= floor, `${word(m, TEXCAP)} bytes for edits ${where}, at least ${floor}`);
    let mark = m.output.length;
    keys(m, "\x11", "the prompt", () => /A(:\S*)?>$/.test(m.text(mark)));
    mark = m.output.length;
    keys(m, "ted huge.txt\r", "TED on the 65,664-byte file", () => /EDIT error 04/.test(m.text(mark)) || m.screen().some((l) => /EDIT error 04/.test(l)));
    assert.deepEqual(m.violations, []);
  }
});

test("TED edit capacity with MON3 under the shell on serial and GLCD", { skip: TED.skip, timeout: 900_000 }, () => {
  check(TED);
  const P = /\r\n\d*[A-P](:\S*)?>$/;
  for (const [board, via] of [[{ glcd: false }, "serial"], [{ matrix: true, glcd: true }, "matrix"]]) {
    const image = new Uint8Array(readFileSync(resolve(ROOT, "dist/starter.img")));
    const floor = 18_502;
    const m = boot(image, board);
    assert.ok(transient(m));
    const type = (line, done, what) => {
      const mark = m.output.length;
      m.enqueueInput(line, via);
      m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done(m.text(mark))), 2_000_000_000, what);
    };
    m.runUntil(() => (m.pumpInput(), m.waitingForInput() && m.ready() && P.test(m.text(0))), 2_000_000_000, "the prompt");
    type("MON3.SVC\r", (t) => P.test(t), "install MON3");
    type("ted x.asm\r", (t) => /TED +X\.ASM/.test(t), "TED");
    assert.ok(word(m, TEXCAP) >= floor, `${word(m, TEXCAP)} bytes on ${via}, at least ${floor}`);
  }
});

test("C:TED from B: edits B:'s file, and F9 runs C:'s TAS and comes back to C:'s TED, item E's load drive", { skip: TED.skip || TAS.skip, timeout: 600_000 }, () => {
  check(TED);
  check(TAS);
  const image = standardCard([{ geometry: "G1M", label: "TOOLS", mount: "C" }]);
  const c = volume(image, "C");
  c.write("TED.COM", tedBytes());
  c.write("TAS.COM", new Uint8Array(readFileSync(TAS.path)));
  volume(image, "B").write("HELLO.ASM", Buffer.from(BAD), { text: true });
  const m = boot(withTransient(image), { tms: true, matrix: true });
  const status = () => m.screen()[23];
  let mark = m.output.length;
  keys(m, "b:\r", "the drive", () => /B(:\S*)?>$/.test(m.text(mark)));
  keys(m, "c:ted hello.asm\r", "C:'s TED on B:'s file", () => /TED .*HELLO\.ASM/.test(status()));
  mark = m.output.length;
  fkey(m, 9, "the failed build's return", () => /TED\r\n/.test(m.text(mark)) && /operands are not valid/.test(status()));
  assert.doesNotMatch(m.text(mark), /TAS\?|TED\?/, "both found on C:");
  assert.equal(word(m, CURSOR), 12, "at the error's line and column");
  keys(m, ";", "the fix", () => /L2 C3/.test(status()));
  mark = m.output.length;
  fkey(m, 9, "the good build's return", () => /TED\r\n/.test(m.text(mark)) && /HELLO\.COM written/.test(m.text(mark)));
  keys(m, "\x11", "the prompt", () => /B(:\S*)?>$/.test(m.text(mark)));
  assert.equal(text(image, "B", "HELLO.ASM"), FIXED, "saved on B:");
  assert.ok(volume(image, "B").list().some((f) => f.name === "HELLO.COM"), "HELLO.COM on B:");
  assert.equal(m.read(4) & 15, 1, "the current drive still B:");
  assert.deepEqual(m.violations, []);
});

// A program that prints its command tail between brackets, so the tail's blanks show.
const ECHO = ` ORG 100H
 LD HL,80H
 LD B,(HL)
 LD E,'['
 CALL PUT
 INC B
 JR NEXT
LOOP: INC HL
 LD E,(HL)
 CALL PUT
NEXT: DJNZ LOOP
 LD E,']'
PUT: PUSH HL
 PUSH BC
 LD C,2
 CALL 5
 POP BC
 POP HL
 RET
`;

// TED.PRJ's ARGS goes on F5's run line. The shell splits a line at an &
// after a blank, so TED stops ARGS there; an & inside a word is text.
for (const [args, tail, what] of [
  ["X &HELLO Z", " X", "stops at the & after a blank: the program runs once with X"],
  ["/M:&HE000 Q&R", " /M:&HE000 Q&R", "keeps an & inside a word"],
]) {
  test(`under the shell, F5 with ARGS ${args} ${what}`, { skip: TED.skip || TAS.skip, timeout: 900_000 }, () => {
    check(TED);
    check(TAS);
    const image = standardCard();
    const a = volume(image, "A");
    a.write("TED.COM", tedBytes());
    a.write("TAS.COM", new Uint8Array(readFileSync(TAS.path)));
    a.write("HELLO.ASM", Buffer.from(ECHO), { text: true });
    a.write("TED.PRJ", Buffer.from(`MAIN   HELLO.ASM\nARGS   ${args}\n`), { text: true });
    const m = boot(withTransient(image), { tms: true, matrix: true });
    const status = () => m.screen()[23];
    keys(m, "ted hello.asm\r", "TED", () => /TED +HELLO\.ASM/.test(status()));
    const mark = m.output.length;
    fkey(m, 5, "the program and the wait", () => /Press a key/.test(m.text(mark)));
    const out = m.text(mark);
    keys(m, " ", "TED again", () => /TED +HELLO\.ASM/.test(status()));
    const shown = tail.replace(/[/.]/g, "\\$&");
    assert.match(out, new RegExp(`A(:\\S*)?>HELLO${shown}\\r\\n\\[${shown}\\]\\r\\n`), "the program's line and its tail");
    assert.equal(out.match(/A(:\S*)?>HELLO/g)?.length, 1, "the program runs once");
    assert.deepEqual(m.violations, []);
  });
}

// TED's cost against the qualified ROM, from the shell's second stage: no
// shell runs, only the editor at its read loop.

const QUALIFIED_POLL = (() => {
  const asset = JSON.parse(readFileSync(new URL("./fixtures/rom-qualified-shell2.json", import.meta.url), "utf8"));
  assert.equal(asset.sourceCommit, "be50c71c85af55f2a8f5132824c41a4ef2cf7fda");
  const rom = Buffer.from(asset.rom, "base64"), entries = Object.entries(asset.symbols).sort(([a], [b]) => a < b ? -1 : a > b ? 1 : 0);
  assert.equal(createHash("sha256").update(rom).digest("hex"), "a65b6e4523b5f7bab612810370ec13d4c0056deeab574acda80ef9a8e5d358d1");
  assert.equal(createHash("sha256").update(JSON.stringify(entries)).digest("hex"), "9d86c0e1825833902eacfeb749612c3d0ef2c9d73f6cc71545f52924a82210e1");
  assert.ok(!Object.hasOwn(asset.symbols, "HKDEP"));
  return Object.freeze({ rom, symbols: new Map(entries) });
})();

// TED's typing, moving and saving before write-behind followed the logged
// drive, in milliseconds at 4 MHz: TED on a 60-line file on A: on the
// VDP at 80 columns, as measured on A: coalescing's ROM. The qualified ROM's
// VDP console is its own, CON PICO 80; this build's is VDP.SVC, CON VDP 80.
const TED_BASE = { type100: 14243.6, down40: 3740.2, save: 855.8 };

/** Same editor, card and keys on each ROM; measure only at the editor's read loop. */
function tedCost(selected) {
  check(TED);
  const image = standardCard(), lines = Array.from({ length: 60 }, (_, i) => `line ${i} of the file, some text to show`);
  const initialText = lines.join("\n") + "\n", editedText = "x".repeat(100) + initialText;
  const initialBytes = Buffer.from(initialText.replace(/\n/g, "\r\n")), editedBytes = Buffer.from(editedText.replace(/\n/g, "\r\n"));
  const editor = new Uint8Array(readFileSync(TED.path)), a = volume(image, "A");
  a.write("TED.COM", editor); a.write("NOTES.TXT", Buffer.from(initialText), { text: true });
  if (selected === QUALIFIED_POLL) a.write("STARTUP.CMD", startupFile("CON PICO 80"));
  else withDisplay(image, { tms: true, width: 80, matrix: true });
  const originalFiles = new Map(volume(image, "A").list().filter(f => f.name !== "NOTES.TXT").map(f => [f.name, volume(image, "A").read(f.name)]));
  const m = new Machine({ ...selected, sdImage: image, tms: true, matrix: true, clock: TEST_CLOCK });
  m.bootText = m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 80_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  assert.equal(createHash("sha256").update(Uint8Array.from({ length: 0x4000 }, (_, i) => m.read(0xc000 + i))).digest("hex"), createHash("sha256").update(selected.rom).digest("hex"));
  // TED's read loop, REABYTLO, its cursor and its length move with each build,
  // so they come from its symbol file. The input request returns 8 bytes into
  // the read loop, after its call to TED's BDOS wrapper at 010Bh, which the
  // two byte checks below hold; the wrapper's own return is 112h.
  const readLoop = address(SYM, "REABYTLO"), inputReturn = readLoop + 8, wrapperReturn = 0x112, cursor = address(SYM, "CURSOR"), length = address(SYM, "LENGTH");
  assert.deepEqual(editor.slice(0xb, 0x17), Uint8Array.from([0xdd, 0xe5, 0xfd, 0xe5, 0xcd, 5, 0, 0xfd, 0xe1, 0xdd, 0xe1, 0xc9]));
  assert.deepEqual(editor.slice(readLoop - 0x100, readLoop - 0x100 + 12), Uint8Array.from([0x11, 0xff, 0, 0x0e, 6, 0xcd, 0x0b, 1, 0xb7, 0x28, 0xf5, 0xc9]));
  const owner = () => {
    if (!m.classicBankIn || !m.waitingForInput() || m.read(m.sym("ERRMODE")) !== 0) return false;
    if (m.symbols.has("HKDEP") && (m.read(m.sym("HKDEP")) !== 1 || m.read(m.sym("HKBUSY")) !== 0)) return false;
    const saved = word(m, m.sym("OLDSP")); return word(m, saved) === wrapperReturn && word(m, saved + 6) === inputReturn;
  };
  const sd = m.sd, commit = sd.commitWrite.bind(sd), step = m.step.bind(m), committed = Uint8Array.from(image), writes = [], keysSeen = [];
  const descriptor = parseContainer(image).volumes.find(v => v.drive === "A"); assert.ok(descriptor);
  let phase = "load", entered = 0;
  sd.commitWrite = () => {
    assert.ok(phase === "load" || phase === "save", "typing and navigation do not write the card");
    const { start, buffer } = sd.writeState, block = start / 512, payload = Uint8Array.from(buffer);
    assert.ok(block >= descriptor.start && block < descriptor.start + descriptor.length);
    commit(); assert.equal(sd.pendingResponse[0], 0x05); committed.set(payload, start); assert.deepEqual(image, committed);
    writes.push({ phase, block, payloadBase64: Buffer.from(payload).toString("base64") });
  };
  m.step = () => {
    if (m.pc === 0x100) { publicContext(m); assert.equal(++entered, 1); assert.deepEqual(Uint8Array.from({ length: editor.length }, (_, i) => m.read(0x100 + i)), editor); }
    return step();
  };
  const key = (s, what) => {
    assert.ok(owner()); assert.deepEqual(m.pending ?? [], []); const start = m.cycles;
    m.enqueueInput(s, "matrix"); m.runUntil(() => (m.pumpInput(), !m.pending?.length && owner()), 2_000_000_000, what);
    const cycles = m.cycles - start;
    keysSeen.push({ key: s.charCodeAt(0), cycles, pc: m.pc, savedSP: word(m, m.sym("OLDSP")), callerReturn: word(m, word(m, m.sym("OLDSP")) + 6), cursor: word(m, cursor), length: word(m, length), status: m.screen()[23] });
    assert.deepEqual(image, committed); assert.deepEqual(m.violations, []); return cycles;
  };
  try {
    m.typeMatrix("ted notes.txt\r");
    m.runUntilChecked(() => owner() && m.screen()[0].startsWith("line 0"), 800_000_000, "the actual editor read-loop input");
    assert.equal(entered, 1); assert.deepEqual([m.read(m.sym("VWID")), m.read(m.sym("VHGT"))], [80, 24]);
    assert.equal(word(m, cursor), 0); assert.equal(word(m, length), initialBytes.length);
    assert.equal(Buffer.from(volume(image, "A").read("NOTES.TXT", { text: true })).toString(), initialText);
    const loadedCard = Uint8Array.from(image); let type100 = 0, down40 = 0; phase = "type";
    for (let i = 0; i < 100; i++) { type100 += key("x", "an inserted character at the editor read loop"); assert.equal(word(m, cursor), i + 1); assert.equal(word(m, length), initialBytes.length + i + 1); }
    assert.deepEqual(image, loadedCard); phase = "down";
    for (let i = 0; i < 40; i++) down40 += key("\x04", "down at the editor read loop");
    const lineStart = 100 + lines.slice(0, 40).reduce((sum, line) => sum + line.length + 2, 0);
    assert.ok(word(m, cursor) >= lineStart && word(m, cursor) <= lineStart + lines[40].length); assert.equal(word(m, length), editedBytes.length);
    assert.match(m.screen()[23], /L41 C/); assert.deepEqual(image, loadedCard);
    phase = "save"; const save = key("\x13", "save completed at the editor read loop");
    const fs = volume(image, "A"), saved = fs.read("NOTES.TXT");
    assert.equal(Buffer.from(fs.read("NOTES.TXT", { text: true })).toString(), editedText);
    assert.deepEqual(saved.slice(0, editedBytes.length), new Uint8Array(editedBytes)); assert.ok(saved.slice(editedBytes.length).length > 0); assert.ok(saved.slice(editedBytes.length).every(byte => byte === 0x1a));
    for (const [name, bytes] of originalFiles) assert.deepEqual(fs.read(name), bytes);
    assert.ok(!fs.list().some(file => /\.(\$\$\$|BAK)$/.test(file.name))); assert.deepEqual(fs.verify(), []);
    assert.equal(word(m, length), editedBytes.length); assert.ok(owner()); assert.deepEqual(image, committed);
    const bank = m.expand ? m.expand[1] : m.banks[0]; assert.ok(Array.from(bank.slice(m.sym("CDIRTY") - 0x8000, m.sym("CDIRTY") - 0x8000 + m.sym("NLINES"))).every(byte => byte === 0));
    if (m.symbols.has("HKDEP")) assert.deepEqual(cacheState(m).queue, []);
    assert.deepEqual(m.violations, []); const ms = { type100: type100 / 4000, down40: down40 / 4000, save: save / 4000 };
    console.log(JSON.stringify({ scope: "paired known-content TED editor cost", qualified: selected === QUALIFIED_POLL, actualROM_SHA256: createHash("sha256").update(selected.rom).digest("hex"), editorSHA256: createHash("sha256").update(editor).digest("hex"), inputText: initialText, expectedText: editedText, keys: keysSeen, writes, finalFiles: fs.list().map(file => ({ name: file.name, records: file.records, sha256: createHash("sha256").update(fs.read(file.name)).digest("hex") })), finalCardSHA256: createHash("sha256").update(image).digest("hex"), ms }));
    return ms;
  } finally { sd.commitWrite = commit; m.step = step; }
}

test("TED's typing, movement and save cost against the qualified ROM", { skip: TED.skip, timeout: 900_000 }, (t) => {
  const qualified = tedCost(QUALIFIED_POLL), current = tedCost(romFor());
  t.diagnostic(JSON.stringify({ qualified, current }));
  // TED 1d09f4f (ABI 6, 64 KB documents, its workspace after its screens) on
  // the qualified ABI 5 ROM, which has no RAM service entry: 19,056.69375,
  // 4658.2025 and 847.07625. The typing check stays against TED dbcffc1's
  // 15,062.795 there, so the slower old-ROM figure loosens nothing.
  assert.deepEqual(qualified, { type100: 19_056.69375, down40: 4658.2025, save: 847.07625 }); // TED 6d316cb: 19,889.88325, 4813.0355 and 848.71575; TED 716ce03: 19,889.103, 4880.988 and 848.708; before TED 716ce03: 15,062.795, 3874.30625 and 849.0035; TED dbcffc1 on the qualified ROM (9cbb955: 14,740.1025, 3844.23675 and 850.48475); TED 9cbb955 on the qualified ROM, its document on the card and its rows moved by ESC [ L and M (444cf3e: 14,672.73225, 3820.24775 and 849.96825; 28d9cc7: 14,308.53575, 3777.948 and 858.9065); its routine heads in RST 1 to RST 5 (70ff3df: 14,246.481, 3742.94325 and 858.75025; dc0cd0f: 14,245.581, 3742.44325 and 858.707; d97a5b2: save 858.5635; e5b72f4 and cf5460c: down40 3742.13325)
  assert.ok(current.type100 / 15_062.795 - 1 <= 0.05, `typing: ${current.type100} ms against TED dbcffc1 on the qualified ROM, 15,062.795`);
  assert.ok(current.down40 <= 4148.962, `movement: ${current.down40} ms`); // VDP.SVC drawing the VDP console in place of the ROM (KD-485): 1.03 ms more over 40 downs, the qualified ROM's figure the same; 4147.932 before; TED dbcffc1, 30 ms more over 40 downs (0.7%) on both ROMs; 4117.9025 before; the keys' tails in one scanned table, 0.47 ms more over 40 keys (47 T-states a key) as the ROM's later code moves; 4117.4325 before; TED 9cbb955, 69 ms slower over 40 arrows (1.7%) than 28d9cc7, as on the qualified ROM (444cf3e: 4093.4435); the ROM's Fn and Shift arrow tests add about 0.4 ms; 4048.42225 before; 4013.4175 before TED 28d9cc7, 35 ms slower over 40 arrows (0.9%), its RST calls; 4012.9175 before TED 70ff3df, 0.5 ms slower on both ROMs; 4012.4675 before TED d97a5b2 (0.31 ms on the qualified ROM) and the Fn tail pointer (0.14 ms over 40 arrows)
  assert.ok(current.save <= 1686.94425, `save: ${current.save} ms`); // VDP.SVC on A: (KD-485), which moves NOTES.TXT and adds a directory entry: 3.65 ms more; the qualified ROM's save, with VDP.SVC put on its card too, rose 12.7 ms; 1683.291 before; 1683.13475 before TED 28d9cc7, 0.16 ms slower; 1683.0915 before TED 70ff3df, 0.043 ms slower on both ROMs; 1682.95425 before TED dc0cd0f, 0.14 ms slower on both ROMs
});
