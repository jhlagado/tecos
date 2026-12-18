// The shell repairs: a history recall kept to the caller's buffer, three
// prompt loads in a row with no line leaving the shell, an explicit
// A:SHELL.COM utility under a resident shell, and the prompt on the top row
// after CLS. Emulator evidence.

import assert from "node:assert/strict";
import { test } from "node:test";
import { transientShell } from "../tools/transient.mjs";
import { GLCD_SVC, VDP_SVC, program } from "./lib/fixtures.mjs";
import { lineBuffer, lineCount, lineText, waitLine } from "./lib/line.mjs";
import { at, code, owners, shellCard, shellMachine, word } from "./lib/shell.mjs";

const shell = await transientShell();
const PROMPT = /\r\n\d*[A-P](:\S*)?>$/;
const TOP = /A:SYSTEM>$/;
const said = (text) => (text.match(/\nSAY\r/g) ?? []).length;
const stpos = (m) => m.read(m.sym("STPOS"));
const selected = (m) => stpos(m) & 1;
/** The prompt loads counted since the last submitted line, STPOS bits 2 and 3. */
const loads = (m) => (stpos(m) >> 2) & 3;

/** A card that starts SHELL.COM, with no SHELL.SVC on it. */
const card = (files = {}, startup = ["SHELL.COM"]) => shellCard({ "SHELL.COM": shell, ...files }, { startup, shell: null });

/** Type LINE, which ends in CLS, and run to the prompt that follows the clear. The text since. */
function cleared(m, line) {
  m.mark = m.output.length;
  m.type(`${line}\r`);
  m.runUntil(() => m.ready() && TOP.test(m.text(m.mark)), 900_000_000, `the prompt after ${line}`);
  return m.text(m.mark);
}

/** Ctrl+C alone on the empty line at M's prompt, then the next prompt. The text since. */
function ctrlC(m) {
  m.mark = m.output.length;
  m.type("\x03");
  m.runUntil(() => m.ready() && PROMPT.test(m.text(m.mark)), 400_000_000, "the prompt after Ctrl+C");
  return m.text(m.mark);
}

test("a recall of a 93-character line into a 20-character buffer is cut to fit and writes nothing past it", async () => {
  const short = (await program("shortsh")).bytes;
  const m = shellMachine(card({ "SHELL.COM": short }, []));
  const re = /\r\nshort>$/;
  // The newest kept line fills the history. Its second piece selects the shell.
  const long = `ECHO ${"x".repeat(75)} !A:SHELL.COM`;
  assert.equal(long.length, 93);
  at(m, long, { re });
  waitLine(m, 20, 100_000_000, "the shell's line of 20 characters");
  const buf = lineBuffer(m);
  // Past the 20 characters: the byte for a full line's zero, then a guard.
  const past = buf + 2 + 20;
  for (let i = 1; i <= 96; i += 1) m.write(past + i, 0xa5);
  const before = Array.from({ length: 97 }, (_, i) => m.read(past + i));
  m.type("\x1b[A");
  m.runUntil(() => m.waitingForInput(), 100_000_000, "the recall echoed");
  assert.equal(lineCount(m), 20, "the count is the buffer's maximum");
  assert.equal(lineText(m), long.slice(0, 20), "the kept line's first 20 characters");
  assert.deepEqual(Array.from({ length: 97 }, (_, i) => m.read(past + i)), before, "nothing written past the buffer");
  const out = at(m, "", { re });
  assert.match(out, /\r\nx{15}\r\n/, "the line returned has 20 characters");
  assert.equal(code(m), 0);
  assert.deepEqual(m.violations, []);
});

test("a shell that warm boots with a line drop at every prompt reaches SHELL.COM? and the recovery prompt at the fourth load", () => {
  const m = shellMachine(card());
  assert.deepEqual([selected(m), loads(m)], [1, 1], "the first prompt load");
  // Ctrl+C on an empty line drops the line and warm boots: a prompt load each time.
  assert.doesNotMatch(ctrlC(m), /SHELL\.COM\?/);
  assert.deepEqual([selected(m), loads(m)], [1, 2]);
  assert.doesNotMatch(ctrlC(m), /SHELL\.COM\?/);
  assert.deepEqual([selected(m), loads(m)], [1, 3]);
  // A submitted line between loads clears the count.
  assert.equal(said(at(m, "SAY")), 1);
  assert.deepEqual([selected(m), loads(m)], [1, 1], "one load since the line");
  ctrlC(m);
  ctrlC(m);
  assert.deepEqual([selected(m), loads(m)], [1, 3]);
  // Three utility loads in one line are not counted.
  assert.match(cleared(m, "CLS!DIR /W HELLO.TXT!CLS"), /\nHELLO\.TXT\r/);
  assert.deepEqual([selected(m), loads(m)], [1, 1], "the prompt load alone");
  ctrlC(m);
  ctrlC(m);
  assert.deepEqual([selected(m), loads(m)], [1, 3]);
  // The fourth prompt load in a row is refused.
  const out = ctrlC(m);
  assert.match(out, /\r\nSHELL\.COM\?\r\n\r\nA:SYSTEM>$/, "the refusal and the recovery prompt");
  assert.equal(code(m), 0xff00);
  assert.equal(stpos(m), 0x80, "the selection and the count cleared");
  assert.equal(m.lineBuf, m.sym("CMDBUF"), "the ROM's own prompt");
  assert.equal(said(at(m, "SAY!SAY")), 2, "the recovery prompt takes commands");
  // A new selection starts from no loads.
  at(m, "A:SHELL.COM");
  assert.deepEqual([selected(m), loads(m)], [1, 1]);
  ctrlC(m);
  ctrlC(m);
  assert.deepEqual([selected(m), loads(m)], [1, 3], "two more prompt loads keep the shell");
  assert.equal(said(at(m, "SAY!SAY")), 2);
  assert.deepEqual(m.violations, []);
});

test("A:SHELL.COM DIR /W and A:SHELL.COM CLS run under a resident SHELL.SVC, which keeps its prompt and its state", () => {
  const m = shellMachine(shellCard({ "SHELL.COM": shell }));
  const state = () => ({ owners: owners(m), stpos: stpos(m), hook: word(m, m.sym("SHOWN")), entry: word(m, 6) });
  const before = state();
  assert.deepEqual(before.owners.map((o) => o.name), ["SHELL"]);
  assert.equal(before.stpos, 0x80);
  for (const name of ["A:SHELL.COM", "SHELL", "SHELL."]) {
    const wide = at(m, `${name} DIR /W HELLO.TXT`);
    assert.match(wide, /\nHELLO\.TXT\r/, name);
    assert.doesNotMatch(wide, /SHELL\.COM\?/, name);
    assert.equal(code(m), 0, name);
    assert.deepEqual(state(), before, name);
  }
  assert.match(cleared(m, "A:SHELL.COM CLS"), /\x1b\[H\x1b\[2J/);
  assert.equal(code(m), 0);
  assert.deepEqual(state(), before, "after CLS");
  // The resident shell still reads the prompt's lines and runs its own commands.
  assert.match(at(m, "TYPE HELLO.TXT"), /hello\r\nthere/);
  assert.equal(said(at(m, "SAY!SAY")), 2);
  // With no tail the resident shell keeps the prompt.
  at(m, "A:SHELL.COM");
  assert.deepEqual(state(), before, "no tail: nothing selected");
  at(m, "UNLOAD");
  assert.deepEqual(owners(m), []);
  assert.equal(word(m, m.sym("SHOWN")), 0, "the hook released");
  assert.equal(said(at(m, "SAY!SAY")), 2, "the ROM's prompt");
  assert.deepEqual(m.violations, []);
});

test("after CLS the prompt is on the top row of the serial, VDP and GLCD consoles, and the next command still gets its new row", () => {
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
