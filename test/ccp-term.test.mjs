// The CCP's terminal primitives at the bare prompt, with no shell selected:
// the volume in the prompt, the pager for TYPE and DIR, and the history for
// ^W, ^N, Up and Down. CLS and DIR are SHELL.COM's, which A:SHELL.COM runs
// once from the bare prompt.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { boot, romFor, standardCard } from "./lib/fixtures.mjs";
import { lineText } from "./lib/line.mjs";

const PROMPT = /\r\n[A-P]:\S*>$/;

/** The line BDOS 10 holds at the bare prompt, read from its buffer. */
function held(m) {
  const first = m.sym(m.videoConsole() ? "CINMX" : "CINLP"), last = m.sym(m.videoConsole() ? "CINME" : "CINWE");
  m.runUntil(() => m.pc >= first && m.pc < last, 50_000_000, "line input, the recall echoed");
  return lineText(m);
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

test("TN_PAGE and TN_PRMPT keep their ABI 5.6 selectors", () => {
  const { rom, symbols } = romFor();
  assert.equal(rom[symbols.get("ABIMIN") - 0xc000], 12, "ABI 6.12");
  assert.deepEqual([symbols.get("TN_PAGE"), symbols.get("TN_PRMPT")], [19, 20]);
});
