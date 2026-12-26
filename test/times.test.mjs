// TIMES.BAS, the starter's first BASIC program: print, input, a for loop
// and a little arithmetic, in the dialect BASEC compiles: numbered lines in
// ascending order, spaced out within 80 columns, with keywords in capitals
// and names in lower case. BASEC builds it on Tecos and TIMES runs on the
// VDP at 40 columns, turns away a number outside 1 to 12 and returns
// to the prompt. With VDP.SVC loaded and a JP held in RST 1, BASEC takes
// RST 1 while it compiles and gives the held JP back before it exits, TIMES runs, and the
// VDP is still the console. A failed compile's return code stops a chained
// line, and a compile onto a read-only drive fails through BASEC's own exit.
// Emulator evidence. BASEC.COM and BASEC.RTL come from apps/basec/dist.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT } from "./lib/fixtures.mjs";

const SOURCE = readFileSync(resolve(ROOT, "programs/TIMES.BAS"), "utf8");

/** A card with BASEC, its library and TIMES.BAS on A:, or on IMAGE's A:. */

/** The BDOS 108 return code (test/chain.test.mjs). */
const code = (m) => m.read(m.sym("PRGCODE")) | (m.read(m.sym("PRGCODE") + 1) << 8);

/**
 * Plant a distinct JP in each of RST 1 to 6 at the prompt, RST 1's to
 * TEC_SVC: programs' slots and the debugger's (Origo KD-434), so the next
 * warm boot's sweep clears them (test/svc.test.mjs). Once a program has
 * changed RST 1, all eight bytes of each of the six as each sweep then finds
 * them are logged in SEEN. Returns RST 1's three bytes; PLANTED is all six.
 */

/** Keys for M, each when it waits for one, then until it waits with nothing queued and DONE holds. */

/**
 * BASEC TIMES, then TIMES answered TEC, 13 and 7: the console's output from
 * the run. DURING runs at each step of the build.
 */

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

