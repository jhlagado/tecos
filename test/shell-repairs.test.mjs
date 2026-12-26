// The shell repairs: a history recall kept to the caller's buffer, three
// prompt loads in a row with no line leaving the shell, and the prompt on the
// top row after CLS. Emulator evidence.

import assert from "node:assert/strict";
import { test } from "node:test";
import { GLCD_SVC, VDP_SVC } from "./lib/fixtures.mjs";
import { at, owners, shellCard, shellMachine } from "./lib/shell.mjs";

const TOP = /A:SYSTEM>$/;
const stpos = (m) => m.read(m.sym("STPOS"));
/** The prompt loads counted since the last submitted line, STPOS bits 2 and 3. */

/** A card that starts SHELL.COM. */
const card = (files = {}, startup = ["SHELL.COM"]) => shellCard(files, { startup });

/** Type LINE, which ends in CLS, and run to the prompt that follows the clear. The text since. */
function cleared(m, line) {
  m.mark = m.output.length;
  m.type(`${line}\r`);
  m.runUntil(() => m.ready() && TOP.test(m.text(m.mark)), 900_000_000, `the prompt after ${line}`);
  return m.text(m.mark);
}

/** Ctrl+C alone on the empty line at M's prompt, then the next prompt. The text since. */

test("after CLS the prompt is on the top row of the serial, VDP, GLCD and LCD consoles, and the next command still gets its new row", () => {
  // Serial: nothing between the clear and the prompt.
  const s = shellMachine(card());
  at(s, "ECHO one");
  assert.match(cleared(s, "CLS"), /\x1b\[H\x1b\[2JA:SYSTEM>$/, "serial: the prompt follows the clear");
  assert.equal(stpos(s) & 0x10, 0, "the mark is cleared at the prompt");
  assert.match(at(s, "ECHO two"), /^ECHO two\r\r\ntwo\r\nA:SYSTEM>$/, "serial: the next prompt on its own row");
  assert.deepEqual(s.violations, []);
  // The VDP and the GLCD by their drivers, the LCD by the ROM.
  for (const [display, files, startup, opts, screen] of [
    ["vdp", { "VDP.SVC": VDP_SVC }, ["VDP.SVC"], { matrix: true, tms: true, glcd: false }, (m) => m.screen()],
    ["glcd", { "GLCD.SVC": GLCD_SVC }, ["GLCD.SVC"], { matrix: true, glcd: true }, (m) => m.glcdScreen()],
    ["lcd", {}, [], { matrix: true, glcd: true }, (m) => m.lcdScreen()],
  ]) {
    const m = shellMachine(card(files, ["SHELL.COM", ...startup]), { ...opts, noWait: true });
    const run = (line) => {
      m.typeMatrix(`${line}\r`);
      m.runUntil(() => m.ready() && !m.read(m.sym("SOPEN")), 900_000_000, `${display}: ${line}`);
      return screen(m).filter((r) => r.trim());
    };
    m.runUntil(() => m.ready() && !m.read(m.sym("SOPEN")) && m.consoleDisplay() === display && owners(m).length === startup.length, 900_000_000, `the ${display} console`);
    run("ECHO one");
    assert.deepEqual(run("CLS"), ["A:SYSTEM>"], `${display}: the prompt alone`);
    assert.equal(screen(m)[0], "A:SYSTEM>", `${display}: on the top row`);
    assert.deepEqual(run("ECHO two"), ["A:SYSTEM>ECHO two", "two", "A:SYSTEM>"], `${display}: the next command's rows`);
    assert.equal(screen(m)[0], "A:SYSTEM>ECHO two", `${display}: from the top row`);
    assert.deepEqual(m.violations, []);
  }
});
