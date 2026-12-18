// The CCP's terminal primitives at the bare prompt, with no shell selected:
// the volume in the prompt, the pager for TYPE and DIR, and the history for
// ^W, ^N, Up and Down. SHELL.SVC uses the same ones (shell.test.mjs). CLS and
// DIR are SHELL.COM's, which A:SHELL.COM runs once from the bare prompt.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { PUT_COM, boot, romFor, standardCard, volume, withShell } from "./lib/fixtures.mjs";
import { lineText } from "./lib/line.mjs";
import { SHELL_COM } from "./lib/transient.mjs";

const LONG = Buffer.from(Array.from({ length: 40 }, (_, i) => `line ${i}\r\n`).join("") + "\x1a", "latin1");
const PROMPT = /\r\n[A-P]:\S*>$/;

/** The line BDOS 10 holds at the bare prompt, read from its buffer. */
function held(m) {
  const first = m.sym(m.videoConsole() ? "CINMX" : "CINLP"), last = m.sym(m.videoConsole() ? "CINME" : "CINWE");
  m.runUntil(() => m.pc >= first && m.pc < last, 50_000_000, "line input, the recall echoed");
  return lineText(m);
}

test("the bare prompt shows the drive and its volume, as the shell's does", () => {
  const m = boot(standardCard());
  m.runUntil(() => m.ready(), 200_000_000, "the prompt");
  assert.match(m.text(0), /\r\nA:SYSTEM>$/, "A:SYSTEM>, not A>");
  assert.match(m.command("B:"), /\r\nB:\S*>$/, "B: with its volume");
  assert.deepEqual(m.violations, []);
});

test("CLS is the shell's: the bare prompt refuses it, and A:SHELL.COM CLS clears the screen before the next prompt", () => {
  const image = standardCard();
  volume(image, "A").write("SHELL.COM", SHELL_COM);
  const m = boot(image, { matrix: true, tms: true, width: 40 });
  m.runUntil(() => m.ready(), 200_000_000, "the prompt");
  assert.match(m.command("CLS"), /\r\nCLS\?\r\n/, "the ROM has no CLS");
  m.command("ECHO one");
  assert.ok(m.screen().filter((r) => r.trim()).length > 3, "rows to clear");
  m.mark = m.output.length;
  m.type("A:SHELL.COM CLS\r");
  const out = m.expect(/A:SYSTEM>$/);
  assert.match(out, /\x1b\[H\x1b\[2JA:SYSTEM>$/, "ESC [H ESC [2J, then the prompt with no new row");
  m.runUntil(() => m.ready(), 200_000_000, "the prompt");
  assert.deepEqual(m.screen().filter((r) => r.trim()), ["A:SYSTEM>"], "the screen holds the prompt alone");
  assert.deepEqual(m.violations, []);
});

// TYPE and DIR are the shell's, and each pages through TN_PAGE: TYPE from
// SHELL.SVC's prompt, DIR /W as A:SHELL.COM runs it from the bare prompt. On
// a screen a page is all its rows, the pause its bottom-right cell inverted.
for (const [name, setup, run, shell] of [
  ["the shell's TYPE", (a) => a.write("L.TXT", LONG), "TYPE L.TXT", true],
  ["DIR at the bare prompt", (a) => { a.write("SHELL.COM", SHELL_COM); for (let i = 0; i < 150; i += 1) a.write(`F${String(i).padStart(3, "0")}.DAT`, new Uint8Array(0)); }, "A:SHELL.COM DIR /W", false],
]) {
  test(`${name} pauses at a full 24-row screen; a key goes on, and Q stops`, () => {
    const image = standardCard();
    setup(volume(image, "A"));
    const m = boot(shell ? withShell(image) : image, { matrix: true, tms: true, width: 40 });
    m.runUntil(() => m.ready(), 200_000_000, "the prompt");
    const at = m.output.length;
    m.type(`${run}\r`);
    m.runUntil(() => m.ready() || m.paging(at), 900_000_000, "the first pause");
    assert.ok(!m.ready(), "a pause");
    const rows = m.screen();
    assert.ok(!rows.some((r) => r.includes(run) || r === "[more]"), "every row the listing's: the command's row scrolled away, none taken for [more]");
    m.type(" ");
    m.runUntil(() => m.ready() || m.paging(at), 900_000_000, "the next pause or the prompt");
    if (!m.ready()) {
      m.type("Q");
      m.expect(PROMPT, { maxCycles: 900_000_000 });
    }
    assert.equal(m.read(m.sym("PRGCODE")) | (m.read(m.sym("PRGCODE") + 1) << 8), 0, "Q is an answer, not a failure");
    assert.deepEqual(m.violations, []);
  });
}

test("the bare prompt's history: Up recalls the lines typed, Down comes back, and a repeat is kept again", () => {
  const m = boot(standardCard());
  m.runUntil(() => m.ready(), 200_000_000, "the prompt");
  m.command("FIRST");
  m.command("SECOND");
  m.command("SECOND");
  m.type("\x1b[A");
  assert.equal(held(m), "SECOND", "Up: the newest");
  m.type("\x1b[A");
  assert.equal(held(m), "SECOND", "Up again: the repeat");
  m.type("\x1b[A");
  assert.equal(held(m), "FIRST", "and the one before");
  m.type("\x1b[A");
  assert.equal(held(m), "FIRST", "no older line: unchanged");
  m.type("\x1b[B");
  assert.equal(held(m), "SECOND", "Down: the newer one");
  m.type("\x17\x0e");
  assert.equal(held(m), "SECOND", "^W and ^N are ignored");
  m.type("\r");
  m.expect(PROMPT);
  assert.deepEqual(m.violations, []);
});

test("the history keeps the newest lines whole in its 95 bytes", () => {
  const m = boot(standardCard());
  m.runUntil(() => m.ready(), 200_000_000, "the prompt");
  const lines = Array.from({ length: 12 }, (_, i) => `LINE${String(i).padStart(2, "0")}X`);
  for (const l of lines) m.command(l);
  const seen = [];
  for (let i = 0; i < 12; i += 1) {
    m.type("\x1b[A");
    const h = held(m);
    if (seen.at(-1) === h) break;
    seen.push(h);
  }
  assert.equal(seen.length, 11, "11 of 12 seven-character lines, each with its zero, in 95 bytes");
  assert.deepEqual(seen, lines.slice().reverse().slice(0, 11), "the newest, in order, each whole");
  assert.deepEqual(m.violations, []);
});

test("TN_PAGE and TN_PRMPT keep their ABI 5.6 selectors", () => {
  const { rom, symbols } = romFor();
  assert.equal(rom[symbols.get("ABIMIN") - 0xc000], 9, "ABI 6.9");
  assert.deepEqual([symbols.get("TN_PAGE"), symbols.get("TN_PRMPT")], [19, 20]);
});
