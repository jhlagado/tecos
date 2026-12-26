// Command-line history at the prompt, the ROM's: HistBuf in its workspace,
// newest first, each line with its zero, recalled by Up and Down in the
// ROM's line editor (BDOS 10), kept under the shell as at the bare prompt.
// Emulator evidence, on the serial console.

import { test } from "node:test";
import assert from "node:assert/strict";
import { boot, standardCard } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";
import { lineText } from "./lib/line.mjs";

const UP = "\x1b[A";

/** The line in function 10's buffer, once the editor waits for a key. */
function held(m) {
  const a = m.sym("CINLP");
  const b = m.sym("CINWE");
  m.runUntil(() => m.pc >= a && m.pc < b, 50_000_000, "the line editor's next key");
  return lineText(m);
}

/** HistBuf's size, and the longest line it keeps. */

/** The kept lines from the newest back, read from HistBuf to its two zeros. */

function session(lines_) {
  const m = boot(withTransient(standardCard()), { ram96: true });
  for (const l of lines_) m.command(l);
  return m;
}

test("SH11 the ring is kept by warm boot and emptied by cold boot", () => {
  const m = session(["dir", "type nested.txt", "exit"]);
  m.mark = m.output.length;
  m.type(UP + UP);
  assert.equal(held(m), "type nested.txt");
  m.type("\x08".repeat(15) + "\x03");
  m.expect(/\r\nA(:\S*)?>$/);
  m.type(UP);
  assert.equal(held(m), "exit", "kept across ^C");
  m.reset();
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 80_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "the shell's prompt");
  m.type(UP);
  assert.equal(held(m), "", "cold boot empties it: the shell is installed afresh");
});
