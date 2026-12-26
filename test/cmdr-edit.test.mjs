// Commander's editor entry and direct return. V and E read the
// current file into the text at TC's WsEnd and enter the editor in TC's own
// image, which returns directly: unchanged, cancelled or a save that a
// protected drive refuses. Nothing is written, nothing warm boots or
// rescans, both panels are byte-identical afterwards and Q gives the LCD
// back. A file that cannot be read or does not fit is never entered.
// KE-482: a failed descriptor read at entry refuses before TC takes the LCD.
// Emulator evidence: hardware remains separate. Each test prints its
// measured costs as a "TC edit cost" line. tc-text.test.mjs covers the
// editor itself.

import { test } from "node:test";
import assert from "node:assert/strict";
import { cgram, enter, failReads, returned, rows, tcCard, tcMachine, tcSym, visits } from "./lib/cmdr.mjs";
import { transient, withTransient } from "./lib/transient.mjs";

const WSEND = tcSym("WSEND"), TEXT = WSEND;

/** The text at TC's text area, LENGTH bytes. */

/** SYSTEM on A:, WORK on B: with EXTRA files. */

/** A digest of both panel records, both tables and both mark maps. */

/** TC on M with marks and moved cursors in both panels: B: shows W4 to W7, the cursor on W6. */

/** Function key KEY (KEY.VIEW or KEY.EDIT), run until TC or the editor waits; with its costs. */

/** Visits to what a warm boot, an abort, a re-entry, a rescan or the editor's entry runs. */

// Card reads rejected during E: from the first read, the descriptor of the
// panel's volume cannot be read; from the file's first record, the file's
// cannot. Each way nothing is entered, the panels stay, a disk error resets
// just the drive it came from and a retry once the card is healed enters
// the editor.

// The room below (0006h) is the text's capacity. Memory from TC's image
// end to past the jump at the ceiling is dirty with guards; the guards
// above the ceiling must survive. W0.TXT, eleven bytes, needs twelve.

// KE-482: every card read rejected from TC's first instruction. The
// descriptor of the current drive cannot be read, so TC refuses before it
// takes the LCD, its glyphs or the error mode.

test("a failed descriptor read at entry refuses with no volume and leaves the console working", () => {
  const files = Object.fromEntries(Array.from({ length: 200 }, (_, i) => [`Z${i}.TXT`, new Uint8Array(0)]));
  const image = withTransient(tcCard([{ geometry: "G8M", label: "SYSTEM", mount: "A", files }, { geometry: "G1M", label: "WORK", mount: "B" }]));
  const m = tcMachine(image);
  const guest = cgram(m);
  const e = { sp: 0, back: 0 };
  enter(m);
  // From TC's entry: the shell's own line reaches the ROM through a warm boot.
  const t = visits(m, ["WBOOTR", "BDDEF", "CHDROP", tcSym("CGPUT")]);
  e.sp = m.cpu.cpu.sp;
  e.back = m.read(e.sp) | (m.read(e.sp + 1) << 8);
  const fault = failReads(m, () => true);
  returned(m, e);
  fault.heal();
  t.stop();
  console.log(`TC edit cost KE-482: ${fault.failed} reads rejected`);
  assert.ok(fault.failed > 0, "the descriptor read was rejected");
  assert.deepEqual(t.seen, { WBOOTR: 0, BDDEF: 0, CHDROP: 0, [tcSym("CGPUT")]: 0 }, "no abort, and the glyphs never taken");
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after the refusal");
  assert.match(rows(m).join(""), /CMDR: no volume/);
  assert.deepEqual(cgram(m), guest);
  assert.ok(transient(m));
  const from = m.output.length;
  m.typeMatrix("DIR CMDR.COM\r");
  m.runUntil(() => m.ready(), 400_000_000, "DIR after the refusal");
  assert.ok(m.text(from).includes("CMDR"), "the card read at the next command");
  assert.deepEqual(m.violations, []);
});
