// The ROM's console on the 20 x 4 character LCD (KD-488): with the matrix
// keyboard it is the console from cold boot, with no file; GLCD.SVC and
// VDP.SVC take the console from it, the first that STARTUP.CMD names on a
// board with both, and CON LCD, removal and warm boot give it back. INFO's B
// names the display that is the console (ABI 6.6). TN_LSAV lends the panel to
// a debugger, and TBUG runs unchanged on it. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { Machine } from "./lib/machine.mjs";
import { TEST_CLOCK, romFor, standardCard, volume } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";


/** A card with the shell, both display services, INFO.COM, LSAV.COM and FILES, and STARTUP.CMD's LINES after the shell's. */

/** IMAGE booted to its first prompt on a board with OPTS. */
function board(image, opts = { matrix: true }) {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, ...opts });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 300_000_000 });
  m.runUntil(() => m.ready(), 300_000_000, "the first input request");
  return m;
}

/** INFO.COM's B, L and H. */

const text = (lines) => Buffer.from(lines.map((l) => `${l}\r\n`).join("") + "\x1a", "latin1");

/** Run until M waits at a pause or a prompt after output from AT. */
function settle(m, at, what) {
  m.runUntil(() => m.ready() || m.paging(at), 300_000_000, what);
}

/** The pages a listing shows on the LCD from typing CMD: each page's four rows and the cursor while it waits, the key a space each time. */
function pages(m, cmd) {
  const at = m.output.length;
  m.type(`${cmd}\r`);
  const out = [];
  for (;;) {
    settle(m, at, `${cmd}'s next page`);
    if (m.ready()) return { pages: out, end: m.lcdScreen(), text: m.text(at) };
    out.push({ rows: m.lcdScreen(), cursor: m.lcdCursor() });
    m.type(" ");
  }
}

test("a long line wraps at 20 columns; TYPE and the shell's DIR page all four rows, the pause the blinking block on the last cell, not [more]", () => {
  const long = "abcdefghijklmnopqrstuvwxyz0123";
  const files = { "LONG.TXT": text([long]), "LINES.TXT": text(Array.from({ length: 9 }, (_, i) => `line ${i + 1}`)) };
  for (let i = 0; i < 8; i += 1) files[`F${i}.DAT`] = new Uint8Array(128);
  const image = withTransient(standardCard());
  for (const [name, bytes] of Object.entries(files)) volume(image, "A").write(name, bytes);
  const m = board(image);
  m.command("TYPE LONG.TXT");
  assert.deepEqual(m.lcdScreen(), ["XT", "abcdefghijklmnopqrst", "uvwxyz0123", "A:SYSTEM>"], "the command's line and the file's each on two rows");

  const at = m.output.length;
  m.type("TYPE LINES.TXT\r");
  settle(m, at, "TYPE's first pause");
  assert.ok(!m.ready(), "TYPE waits");
  assert.deepEqual(m.lcdScreen(), ["line 1", "line 2", "line 3", "line 4"], "four lines, the command's row scrolled away");
  assert.deepEqual(m.lcdCursor(), { mode: "blink", row: 3, col: 19 }, "the blinking block on the bottom-right cell");
  assert.doesNotMatch(m.text(at), /\[more\]/, "no [more] on the LCD");
  m.type(" ");
  m.runUntil(() => m.lcdCursor().mode !== "blink", 200_000_000, "the key taken");
  assert.equal(m.lcdCursor().mode, "off", "the block off after the key");
  assert.equal(m.read(m.sym("VCURV")), 0, "the terminal's cursor state clear for output");
  settle(m, at, "TYPE's second pause");
  assert.deepEqual(m.lcdScreen(), ["line 5", "line 6", "line 7", "line 8"], "the next four");
  assert.equal(m.lcdCursor().mode, "blink");
  m.type(" ");
  m.runUntil(() => m.ready(), 200_000_000, "the prompt");
  assert.deepEqual(m.lcdScreen(), ["line 7", "line 8", "line 9", "A:SYSTEM>"]);
  assert.equal(m.lcdCursor().mode, "underline", "the prompt's own cursor, the underline");
  assert.match(m.text(at), /line 4\r\nline 5/, "nothing between the pages but the line's end");

  const dir = pages(m, "DIR");
  assert.equal(dir.pages.length, 3, "a blank row, twelve files and the summary's rows, four rows a page");
  for (const p of dir.pages) assert.deepEqual(p.cursor, { mode: "blink", row: 3, col: 19 });
  assert.deepEqual(dir.pages.map((p) => p.rows.map((r) => r.slice(0, 11).trim())), [
    ["", "SHELL.COM", "STARTUP.CMD", "LONG.TXT"],
    ["LINES.TXT", "F0.DAT", "F1.DAT", "F2.DAT"],
    ["F3.DAT", "F4.DAT", "F5.DAT", "F6.DAT"],
  ], "the first page the shell's blank row and three files, then four files a page");
  assert.match(dir.pages[1].rows[3], /^F2\.DAT {11}128$/, "a full 20-column row");
  assert.doesNotMatch(dir.text, /\[more\]/);
  assert.equal(dir.end[3], "A:SYSTEM>");
  assert.equal(m.lcdCursor().mode, "underline");

  const stop = m.output.length;
  m.type("TYPE LINES.TXT\r");
  settle(m, stop, "TYPE's pause");
  m.type("\x1b");
  m.runUntil(() => m.ready(), 200_000_000, "the prompt after Esc");
  assert.deepEqual(m.lcdScreen(), ["line 2", "line 3", "line 4", "A:SYSTEM>"], "Esc stops the listing, as at [more]");
  assert.equal(m.lcdCursor().mode, "underline", "and the block is off");
  assert.equal(m.output.slice(stop).filter((b) => b === 0x1b).length, 0, "Esc not echoed");
});

/** tools/capture.mjs on an LCD board with the starter card, its LCD after LINES. */

