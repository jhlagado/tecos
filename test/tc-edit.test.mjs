import { tecos } from "../tools/platform.mjs";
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
import { createHash } from "node:crypto";
const { volume } = await tecos("test/lib/fixtures.mjs");
import { GUARD, KEY, bytes, edSym, cgram, enter, failReads, inEditor, launch, lowered, measure, press, quit, returned, rows, settle, tcCard, tcMachine, tcSym, textFile, type, visits, waiting } from "./lib/tc.mjs";
const { transient, withTransient } = await tecos("test/lib/transient.mjs");

const blank = " ".repeat(20);
const note = (text) => ` ${text}`.padEnd(20);
const cost = (what, t) => console.log(`TC edit cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: t.sp.toString(16) })}`);
const WSEND = tcSym("WSEND"), TEXT = WSEND;
const ENTRY = tcSym("EDENTRY");

// W6.TXT, the file browse() leaves current, holds seven lines in 77 bytes.
const lines = (i) => Array.from({ length: i + 1 }, (_, k) => `W${i} line ${k}\n`).join("");
const W6 = lines(6).replace(/\n/g, "\r\n");
const SYSTEM = { "ABCDEFGH.ASM": bytes(300), README: bytes(128) };
const WORK = Object.fromEntries(Array.from({ length: 9 }, (_, i) => [`W${i}.TXT`, textFile(lines(i))]));
const EDIT = ["W6 line 0", "W6 line 1", "W6 line 2", "Esc Exit     F1 Help"].map((r) => r.padEnd(20));
const SAVE = "Save changes? Y/N".padEnd(20);
const word16 = (m, name) => m.read(tcSym(name)) | (m.read(tcSym(name) + 1) << 8);

/** The text at TC's text area, LENGTH bytes. */
const textAt = (m, length) => String.fromCharCode(...Array.from({ length }, (_, i) => m.read(TEXT + i)));

/** SYSTEM on A:, WORK on B: with EXTRA files. */
function card({ b = {} } = {}) {
  return tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: SYSTEM },
    { geometry: "G8M", label: "WORK", mount: "B", files: { ...WORK, ...b } },
  ]);
}

/** A digest of both panel records, both tables and both mark maps. */
function panels(m) {
  const h = createHash("sha256");
  const span = (from, to) => h.update(Uint8Array.from({ length: to - from }, (_, i) => m.read(from + i)));
  span(tcSym("PAN0"), tcSym("PAN1") + tcSym("PSIZE"));
  span(tcSym("TAB0"), WSEND);
  return h.digest("hex");
}

/** TC on M with marks and moved cursors in both panels: B: shows W4 to W7, the cursor on W6. */
function browse(m, line) {
  launch(m, line);
  press(m, KEY.SPACE); // the first of A: marked
  press(m, KEY.TAB);
  press(m, KEY.DOWN);
  press(m, KEY.SPACE);
  press(m, KEY.SPACE); // W1 and W2 marked
  press(m, KEY.DOWN, KEY.CTRL); // a page: W7 on the bottom row
  press(m, KEY.UP); // W6
}

/** Function key KEY (KEY.VIEW or KEY.EDIT), run until TC or the editor waits; with its costs. */
const fkey = (m, key) => measure(m, () => press(m, key, undefined, waiting));

/** Visits to what a warm boot, an abort, a re-entry, a rescan or the editor's entry runs. */
const trace = (m) => visits(m, ["WBOOTR", "BDDEF", "CHDROP", 0x100, tcSym("SCAN"), ENTRY]);
const NONE = (entered) => ({ WBOOTR: 0, BDDEF: 0, CHDROP: 0, 256: 0, [tcSym("SCAN")]: 0, [ENTRY]: entered });

test("E reads the current file into the editor and Escape returns directly to both panels as they were", () => {
  const m = tcMachine(card());
  const guest = Array.from({ length: 64 }, (_, i) => (i * 7 + 3) & 31);
  m.tec1g.state.lcdCtrl.lcdCgram.set(guest);
  browse(m);
  const before = rows(m), digest = panels(m), image = Array.from({ length: tcSym("IMAGEEND") - 0x100 }, (_, i) => m.read(0x100 + i));
  const t = trace(m);
  const open = fkey(m, KEY.EDIT);
  cost("E on W6.TXT to the editor's first key wait", open);
  assert.ok(inEditor(m), "the editor waits for a key");
  assert.deepEqual(rows(m), EDIT);
  assert.equal(word16(m, "LEN"), W6.length, "the text up to its 1Ah");
  assert.equal(word16(m, "TXTCAP"), (m.read(6) | (m.read(7) << 8)) - TEXT, "the capacity to (0006h)");
  assert.equal(open.writes, 0);
  assert.equal(open.bdos[17] ?? 0, 0, "no directory search");
  assert.equal(open.bdos[20], 1, "one sequential read: the file's one record");
  assert.ok(m.tec1g.state.lcdCtrl.lcdCursorOn, "the LCD's cursor on");
  const back = measure(m, () => press(m, KEY.ESC, undefined, waiting));
  cost("Escape, unchanged, to TC's next key wait", back);
  t.stop();
  assert.deepEqual(t.seen, NONE(1), "entered once, returned directly: no warm boot, abort, re-entry or rescan");
  assert.equal(back.writes, 0);
  assert.equal(textAt(m, W6.length), W6, "the text whole again after the cursor's gap");
  assert.ok(!m.tec1g.state.lcdCtrl.lcdCursorOn, "the cursor off again");
  assert.deepEqual(rows(m), [...before.slice(0, 3), note("Unchanged")]);
  assert.equal(panels(m), digest, "both panels byte-identical");
  assert.deepEqual(Array.from({ length: image.length }, (_, i) => m.read(0x100 + i)), image, "TC's image unchanged");
  const low = Math.min(open.sp, back.sp), olow = Math.min(open.edSp, back.edSp);
  assert.ok(low >= tcSym("STKBASE"), `the stack stays in its own bytes: lowest ${low.toString(16)}h`);
  assert.ok(olow >= edSym("STKLO"), `the editor's stack in its own bytes: lowest ${olow.toString(16)}h`);
  console.log(`TC edit cost stack: TC's lowest SP ${low.toString(16)}h, ${tcSym("STKTOP") - low} of ${tcSym("STKTOP") - tcSym("STKBASE")} bytes; the editor's ${olow.toString(16)}h, ${edSym("STACK") - olow} of ${edSym("STACK") - edSym("STKLO")}`);
  const dma = m.sym("CURDMA");
  assert.equal(m.read(dma) | (m.read(dma + 1) << 8), 0x80, "the DMA at 0080h again");
  const step = measure(m, () => press(m, KEY.DOWN));
  assert.deepEqual([step.reads, Object.keys(step.bdos)], [0, ["6"]], "the next key from the cache");
  assert.deepEqual(rows(m), [before[0], before[1], ` ${before[2].slice(1)}`, `>${before[3].slice(1)}`], "the key moved on and repainted the note's row");
  press(m, KEY.TAB);
  assert.deepEqual(rows(m).slice(0, 2).map((r) => r[0]), ["+", ">"], "A:'s mark and cursor kept");
  quit(m);
  assert.deepEqual(cgram(m), guest, "every CGRAM byte back after Q");
  assert.match(rows(m)[3], /^A:SYSTEM> *$/);
  assert.deepEqual(m.violations, []);
});

test("F1 in the editor and viewer opens mode-specific help, preserving the text and selection", () => {
  const m = tcMachine(card());
  browse(m);
  const pressHere = (key, mod) => press(m, key, mod, waiting);
  const lcd = m.tec1g.state.lcdCtrl;
  fkey(m, KEY.EDIT);
  pressHere("X");
  pressHere(KEY.DOWN, KEY.SHIFT);
  const before = rows(m);
  const beforeGlyphs = cgram(m);
  const cursor = [word16(m, "GAP"), word16(m, "TAIL"), word16(m, "SELOFF")];
  assert.match(before[0], /^XW6 line 0.*\*$/);
  const help = measure(m, () => {
    pressHere(KEY.ONE, KEY.FN);
    assert.equal(rows(m)[2], "Esc Exit            ");
    assert.ok(!lcd.lcdCursorOn);
    pressHere(KEY.DOWN);
    assert.equal(rows(m)[0], "Enter Split BS Erase");
    assert.equal(rows(m)[3], "^Y Delete line(s)   ");
    pressHere("Z");
    pressHere(KEY.ONE, KEY.FN);
  });
  assert.deepEqual(rows(m), before);
  assert.deepEqual(cgram(m), beforeGlyphs);
  assert.deepEqual([word16(m, "GAP"), word16(m, "TAIL"), word16(m, "SELOFF")], cursor);
  assert.equal(m.read(edSym("SELON")), 1);
  assert.ok(lcd.lcdCursorOn);
  assert.deepEqual([help.reads, help.writes], [0, 0]);
  assert.ok(help.edSp >= edSym("STKLO"), "help fits the editor stack");
  type(m, "\x13");
  assert.equal(rows(m)[3], "Saved".padEnd(20));
  assert.deepEqual([word16(m, "GAP"), word16(m, "TAIL"), word16(m, "SELOFF")], cursor);
  assert.equal(m.read(edSym("SELON")), 1, "saving keeps the selection");
  pressHere(KEY.ESC);
  pressHere(KEY.ESC); // leave the saved edit

  fkey(m, KEY.VIEW);
  const view = rows(m);
  pressHere(KEY.ONE, KEY.FN);
  assert.deepEqual(rows(m), ["↑↓←→ Move           ", "^↑/^↓ Page          ", "^←/^→ Line or text  ", "Shift+←/→ 20 columns"]);
  pressHere(KEY.DOWN);
  assert.equal(rows(m)[0], "^↑/^↓ Page          ");
  pressHere(KEY.DOWN);
  assert.equal(rows(m)[3], "^C Copy line(s)     ");
  pressHere(KEY.ESC);
  assert.deepEqual(rows(m), view);
  assert.ok(inEditor(m));
  pressHere(KEY.ESC);
  quit(m);
});

test("V views without change; Y tries a save, Escape resumes editing and N discards", () => {
  const m = tcMachine(withTransient(card()));
  assert.ok(transient(m));
  browse(m);
  const before = rows(m), digest = panels(m);
  const t = trace(m);
  const io = measure(m, () => {
    fkey(m, KEY.VIEW);
    assert.deepEqual(rows(m), [...EDIT.slice(0, 3), "Esc Back     F1 Help"]);
    type(m, "X");
    assert.deepEqual(rows(m), [...EDIT.slice(0, 3), "View only".padEnd(20)], "view mode takes no change");
    type(m, "\x13");
    assert.equal(rows(m)[3], "View only".padEnd(20), "nor a save request");
    press(m, KEY.DOWN, undefined, waiting);
    assert.ok(inEditor(m), "an arrow moves the cursor");
    press(m, KEY.ESC, undefined, waiting);
    assert.deepEqual(rows(m), [...before.slice(0, 3), note("Unchanged")]);
    // B: protected as by function 28 at entry: the save is refused before a write.
    m.write(tcSym("INITRO"), 2);
    for (const [keys, want] of [["\x1b", "Unchanged"], ["X\x13 \x1b\x1b\x1bn", "Cancelled"], ["X\x1bn", "Cancelled"]]) {
      fkey(m, KEY.EDIT);
      assert.deepEqual(rows(m), EDIT, "a fresh copy of the text each time");
      let dirty = false;
      for (const k of keys) {
        const asking = rows(m)[3] === SAVE;
        if (k === "\x1b") press(m, KEY.ESC, undefined, waiting);
        else type(m, k);
        const row = rows(m);
        if (k === "X") (dirty = true), assert.equal(row[0], "XW6 line 0".padEnd(20));
        // A save request goes to TC, which refuses it, shows why, and on a key enters again: the text and cursor kept.
        if (k === "\x13") assert.deepEqual(row, ["Read-only  check", "Old   B:W6.TXT", "", ""].map((r) => r.padEnd(20)));
        if (k === " ") assert.deepEqual([row[0], row[3], m.tec1g.state.lcdCtrl.lcdAddr], ["XW6 line 0".padEnd(20), "Not saved: text kept", 0x81]);
        if (k === "\x1b" && dirty && !asking) assert.equal(row[3], SAVE);
        if (k === "\x1b" && asking) assert.deepEqual([row[0], row[3]], ["XW6 line 0".padEnd(20), "W6 line 3".padEnd(20)], "Escape edits on");
      }
      assert.ok(!inEditor(m), `${JSON.stringify(keys)}: returned`);
      assert.deepEqual(rows(m), [...before.slice(0, 3), note(want)], `${JSON.stringify(keys)}: ${want}`);
      assert.equal(panels(m), digest, `${JSON.stringify(keys)}: both panels byte-identical`);
    }
  });
  t.stop();
  cost("five calls", io);
  assert.equal(io.writes, 0, "nothing written");
  assert.deepEqual(t.seen, NONE(5), "entered five times, the refused save once more");
  quit(m);
  assert.ok(transient(m), "back at the transient shell");
  assert.deepEqual(m.violations, []);
});

// Card reads rejected during E: from the first read, the descriptor of the
// panel's volume cannot be read; from the file's first record, the file's
// cannot. Each way nothing is entered, the panels stay, a disk error resets
// just the drive it came from and a retry once the card is healed enters
// the editor.

for (const [what, from, want, resets] of [
  ["from E's first read", null, "Changed", 0],
  ["from the file's first record read", 1, "Read error", 1],
]) {
  test(`card reads rejected ${what}: ${want}, the panels kept, then a retry enters`, () => {
    const m = tcMachine(withTransient(card()));
    browse(m);
    const before = rows(m), digest = panels(m);
    const t = trace(m);
    const bdos = m.read(6) | (m.read(7) << 8);
    let armed = from === null, n = 0;
    const step = m.step.bind(m);
    m.step = () => {
      if (m.pc === bdos && m.cpu.cpu.c === 20 && ++n === from) armed = true;
      return step();
    };
    const fault = failReads(m, () => armed);
    const f = fkey(m, KEY.EDIT);
    fault.heal();
    m.step = step;
    cost(`E with card reads rejected ${what}`, f);
    assert.ok(fault.failed > 0, "the card rejected a read");
    assert.deepEqual(rows(m), [...before.slice(0, 3), note(want)]);
    assert.equal(f.bdos[37] ?? 0, resets, "TC's drive reset after a returned disk error");
    assert.equal(f.writes, 0);
    assert.equal(panels(m), digest);
    const again = fkey(m, KEY.EDIT);
    cost(`E after the fault ${what}, healed`, again);
    assert.ok(inEditor(m));
    press(m, KEY.ESC, undefined, waiting);
    t.stop();
    assert.deepEqual(t.seen, NONE(1));
    assert.deepEqual(rows(m), [...before.slice(0, 3), note("Unchanged")]);
    assert.equal(panels(m), digest);
    quit(m);
    assert.ok(transient(m));
    assert.deepEqual(m.violations, []);
  });
}

test("an empty or failed panel has no current file: E does nothing", () => {
  const m = tcMachine(tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: SYSTEM }, { geometry: "G1M", label: "EMPTY", mount: "B" }]));
  launch(m);
  press(m, KEY.TAB);
  const t = trace(m);
  const f = fkey(m, KEY.EDIT);
  t.stop();
  assert.deepEqual(t.seen, NONE(0));
  assert.deepEqual(Object.keys(f.bdos), ["6"], "no BDOS call but the console's");
  assert.deepEqual(rows(m), [" No files" + " ".repeat(11), blank, blank, blank]);
  quit(m);
});

// The room below (0006h) is the text's capacity. Memory from TC's image
// end to past the jump at the ceiling is dirty with guards; the guards
// above the ceiling must survive. W0.TXT, eleven bytes, needs twelve.

for (const [what, short, want] of [
  ["holds 256 bytes", 0, "Unchanged"],
  ["is too small for the file", 256 - 8, "No room"],
]) {
  test(`with (0006h) where the text's room ${what}`, () => {
    const m = tcMachine(card());
    const ceiling = TEXT + 256 - short;
    const e = lowered(m, ceiling);
    settle(m);
    press(m, KEY.TAB);
    const digest = panels(m);
    const t = trace(m);
    const f = fkey(m, KEY.EDIT);
    if (want === "Unchanged") {
      assert.equal(word16(m, "TXTCAP"), 256, "capacity 256 to the ceiling");
      // W0.TXT, the first file on B:, has one 11-byte line.
      const n = 256 - lines(0).length - 1, left = (n - 12) & ~7, line = "X".repeat(n) + "W0 line 0";
      type(m, "X".repeat(n));
      assert.deepEqual(rows(m), [line.slice(left, left + 20), blank, blank, blank], "the text fills the capacity");
      type(m, "Y");
      assert.deepEqual(rows(m), [line.slice(left, left + 20), blank, blank, "Text full".padEnd(20)], "and no further");
      press(m, KEY.ESC, undefined, waiting);
      type(m, "n");
    }
    t.stop();
    cost(`E when the room ${what}`, f);
    assert.deepEqual(t.seen, NONE(short ? 0 : 1));
    assert.equal(rows(m)[3], note(short ? "No room" : "Cancelled"));
    assert.equal(panels(m), digest);
    const after = e.snap(), from = ceiling - 0x100;
    assert.deepEqual(after.slice(from), e.before.slice(from), "the jump at the ceiling and the guards past it intact");
    if (short) assert.ok(after.slice(WSEND - 0x100, from).every((b) => b === GUARD), "nothing loaded");
    quit(m);
    e.via.stop();
    assert.deepEqual(m.violations, []);
  });
}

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
