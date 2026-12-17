// KG-TC2: Tec Commander's editor loader and direct return. TC.COM loads
// TCEDIT.OVL, built by TAS at TC's WsEnd, from the drive and user it came
// from, checks its records, header, identity, origin and checksum and the
// room below (0006h) before entry, reads the current file and enters the
// editor, which returns directly: unchanged, cancelled, a save that a
// protected drive refuses or, from the test-only build, an invalid result.
// Nothing is written, nothing warm boots or rescans, both panels are byte-identical
// afterwards and F10 gives the LCD back. A missing, wrong, damaged, short,
// oversized, unreadable or misplaced overlay is never entered. KE-482: a
// failed descriptor read at entry refuses before TC takes the LCD.
// Emulator evidence: hardware remains separate. Each test prints its
// measured costs as a "TC edit cost" line. tc-text.test.mjs covers the
// editor itself.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { volume } from "./lib/fixtures.mjs";
import { GUARD, KEY, OVL, TC, bytes, ovSym, cgram, enter, failReads, inOverlay, launch, lowered, measure, press, quit, returned, rows, settle, tcCard, tcMachine, tcSym, testBuild, textFile, type, visits, waiting } from "./lib/tc.mjs";
import { transient, withTransient } from "./lib/transient.mjs";

const blank = " ".repeat(20);
const note = (text) => ` ${text}`.padEnd(20);
const cost = (what, t) => console.log(`TC edit cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: t.sp.toString(16) })}`);
const WSEND = tcSym("WSEND"), RECS = OVL.length / 128, TEXT = WSEND + OVL.length;
const ENTRY = tcSym("OVENTRY");

// W6.TXT, the file browse() leaves current, holds seven lines in 77 bytes.
const lines = (i) => Array.from({ length: i + 1 }, (_, k) => `W${i} line ${k}\n`).join("");
const W6 = lines(6).replace(/\n/g, "\r\n");
const SYSTEM = { "ABCDEFGH.ASM": bytes(300), README: bytes(128) };
const WORK = Object.fromEntries(Array.from({ length: 9 }, (_, i) => [`W${i}.TXT`, textFile(lines(i))]));
const EDIT = ["W6 line 0", "W6 line 1", "W6 line 2", "Edit: ^S saves, Esc"].map((r) => r.padEnd(20));
const word16 = (m, name) => m.read(tcSym(name)) | (m.read(tcSym(name) + 1) << 8);

/** The text at TC's text area, LENGTH bytes. */
const textAt = (m, length) => String.fromCharCode(...Array.from({ length }, (_, i) => m.read(TEXT + i)));

/** SYSTEM on A: with OVERLAY as TCEDIT.OVL unless null, WORK on B:, with EXTRA files on B:, TC.COM as TC. */
function card({ overlay = OVL, b = {}, tc } = {}) {
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: SYSTEM },
    { geometry: "G8M", label: "WORK", mount: "B", files: { ...WORK, ...b } },
  ], tc);
  if (overlay) volume(image, "A").write("TCEDIT.OVL", overlay);
  return image;
}

/** A copy of the overlay with F applied. */
const altered = (f) => {
  const o = Uint8Array.from(OVL);
  f(o);
  return o;
};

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
  press(m, KEY.DOWN, KEY.FN); // a page: W7 on the bottom row
  press(m, KEY.UP); // W6
}

/** Function key KEY (KEY.F3 or KEY.F4), run until TC or the overlay waits; with its costs. */
const fkey = (m, key) => measure(m, () => press(m, key, KEY.FN, waiting));

/** Visits to what a warm boot, an abort, a re-entry, a rescan or the overlay's entry runs. */
const trace = (m) => visits(m, ["WBOOTR", "BDDEF", "CHDROP", 0x100, tcSym("SCAN"), ENTRY]);
const NONE = (entered) => ({ WBOOTR: 0, BDDEF: 0, CHDROP: 0, 256: 0, [tcSym("SCAN")]: 0, [ENTRY]: entered });

test("F4 reads the current file into the editor and Escape returns directly to both panels as they were", () => {
  const m = tcMachine(card());
  const guest = Array.from({ length: 64 }, (_, i) => (i * 7 + 3) & 31);
  m.tec1g.state.lcdCtrl.lcdCgram.set(guest);
  browse(m);
  const before = rows(m), digest = panels(m), image = Array.from({ length: tcSym("IMAGEEND") - 0x100 }, (_, i) => m.read(0x100 + i));
  const t = trace(m);
  const open = fkey(m, KEY.F4);
  cost(`F4 on W6.TXT to the editor's first key wait (${RECS} records and one)`, open);
  assert.ok(inOverlay(m), "the editor waits for a key");
  assert.deepEqual(rows(m), EDIT);
  assert.equal(word16(m, "LEN"), W6.length, "the text up to its 1Ah");
  assert.equal(word16(m, "TXTCAP"), (m.read(6) | (m.read(7) << 8)) - TEXT, "the capacity to (0006h)");
  assert.equal(open.writes, 0);
  assert.equal(open.bdos[17] ?? 0, 0, "no directory search");
  assert.equal(open.bdos[20], RECS + 1, "one sequential read a record: the overlay's and the file's one");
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
  const low = Math.min(open.sp, back.sp), olow = Math.min(open.ovSp, back.ovSp);
  assert.ok(low >= tcSym("STKBASE"), `the stack stays in its own bytes: lowest ${low.toString(16)}h`);
  assert.ok(olow >= ovSym("STKLO"), `the overlay's stack in its own bytes: lowest ${olow.toString(16)}h`);
  console.log(`TC edit cost stack: TC's lowest SP ${low.toString(16)}h, ${tcSym("STKTOP") - low} of ${tcSym("STKTOP") - tcSym("STKBASE")} bytes; the overlay's ${olow.toString(16)}h, ${ovSym("STACK") - olow} of ${ovSym("STACK") - ovSym("STKLO")}`);
  const dma = m.sym("CURDMA");
  assert.equal(m.read(dma) | (m.read(dma + 1) << 8), 0x80, "the DMA at 0080h again");
  const step = measure(m, () => press(m, KEY.DOWN));
  assert.deepEqual([step.reads, Object.keys(step.bdos)], [0, ["6"]], "the next key from the cache");
  assert.deepEqual(rows(m), [before[0], before[1], ` ${before[2].slice(1)}`, `>${before[3].slice(1)}`], "the key moved on and repainted the note's row");
  press(m, KEY.TAB);
  assert.deepEqual(rows(m).slice(0, 2).map((r) => r[0]), ["+", ">"], "A:'s mark and cursor kept");
  quit(m);
  assert.deepEqual(cgram(m), guest, "every CGRAM byte back after F10");
  assert.match(rows(m)[3], /^A:SYSTEM> *$/);
  assert.deepEqual(m.violations, []);
});

test("F3 views without change; F4's save to a protected drive is refused and discarded only on Y; the test build's invalid results are refused", async () => {
  const build = await testBuild();
  const m = tcMachine(withTransient(card({ overlay: build.overlay.bytes, tc: build.bytes })));
  assert.ok(transient(m));
  browse(m);
  const before = rows(m), digest = panels(m);
  const t = trace(m);
  const io = measure(m, () => {
    fkey(m, KEY.F3);
    assert.deepEqual(rows(m), [...EDIT.slice(0, 3), "View: Esc returns".padEnd(20)]);
    type(m, "X");
    assert.deepEqual(rows(m), [...EDIT.slice(0, 3), "View only".padEnd(20)], "view mode takes no change");
    type(m, "\x13");
    assert.equal(rows(m)[3], "View only".padEnd(20), "nor a save request");
    press(m, KEY.DOWN, undefined, waiting);
    assert.ok(inOverlay(m), "an arrow moves the cursor");
    press(m, KEY.ESC, undefined, waiting);
    assert.deepEqual(rows(m), [...before.slice(0, 3), note("Unchanged")]);
    // B: protected as by function 28 at entry: the save is refused before a write.
    m.write(tcSym("INITRO"), 2);
    for (const [keys, want] of [["\x1b", "Unchanged"], ["X\x13 \x1bn\x1by", "Cancelled"], ["X!", "Bad return"], ["#", "Bad return"], ["X\x1by", "Cancelled"]]) {
      fkey(m, KEY.F4);
      assert.deepEqual(rows(m), EDIT, "a fresh copy of the text each time");
      let dirty = false;
      for (const k of keys) {
        if (k === "\x1b") press(m, KEY.ESC, undefined, waiting);
        else type(m, k);
        const row = rows(m);
        if (k === "X") (dirty = true), assert.equal(row[0], "XW6 line 0".padEnd(20));
        // A save request goes to TC, which refuses it, shows why, and on a key enters again: the text and cursor kept.
        if (k === "\x13") assert.deepEqual(row, ["Read-only  check", "Old   B:W6.TXT", "", ""].map((r) => r.padEnd(20)));
        if (k === " ") assert.deepEqual([row[0], row[3], m.tec1g.state.lcdCtrl.lcdAddr], ["XW6 line 0".padEnd(20), "Not saved: text kept", 0x81]);
        if (k === "\x1b" && dirty) assert.equal(row[3], "Discard edits? Y/N".padEnd(20));
        if (k === "n") assert.deepEqual([row[0], row[3]], ["XW6 line 0".padEnd(20), "W6 line 3".padEnd(20)], "N edits on");
      }
      assert.ok(!inOverlay(m), `${JSON.stringify(keys)}: returned`);
      assert.deepEqual(rows(m), [...before.slice(0, 3), note(want)], `${JSON.stringify(keys)}: ${want}`);
      assert.equal(panels(m), digest, `${JSON.stringify(keys)}: both panels byte-identical`);
    }
  });
  t.stop();
  cost("seven calls", io);
  assert.equal(io.writes, 0, "nothing written");
  assert.deepEqual(t.seen, NONE(7), "entered seven times, the refused save once more");
  quit(m);
  assert.ok(transient(m), "back at the transient shell");
  assert.deepEqual(m.violations, []);
});

// Overlays that must never be entered. Each refusal leaves a note, the
// panels and the next key; a disk error resets only TC's drive.

const word = (o, at, v) => ((o[at] = v & 0xff), (o[at + 1] = v >> 8));
const REFUSED = [
  ["missing", null, "No editor"],
  ["of another build", altered((o) => (o[4] ^= 1)), "Bad editor"],
  ["for another origin", altered((o) => word(o, 6, WSEND + 128)), "Bad editor"],
  ["of another contract version", altered((o) => (o[3] ^= 1)), "Bad editor"],
  ["damaged in its last record", altered((o) => (o[o.length - 1] ^= 0x40)), "Bad editor"],
  ["short by a record", OVL.slice(0, OVL.length - 128), "Bad editor"],
  ["oversized by a record", Uint8Array.from([...OVL, ...new Uint8Array(128)]), "Bad editor"],
  ["with one changed length bit in the same record", altered((o) => (o[8] ^= 1)), "Bad editor"],
  ["claiming a length past its records", altered((o) => word(o, 8, OVL.length + 1)), "Bad editor"],
  ["claiming no entry", altered((o) => word(o, 8, 12)), "Bad editor"],
  ["empty", new Uint8Array(0), "Bad editor"],
  ["too big for memory", new Uint8Array(512 * 128), "No room"],
];

for (const [what, overlay, want] of REFUSED) {
  test(`an overlay ${what} is refused and never entered`, () => {
    const m = tcMachine(card({ overlay }));
    browse(m);
    const before = rows(m), digest = panels(m);
    const t = trace(m);
    const f = fkey(m, KEY.F4);
    t.stop();
    cost(`refusal, ${what}`, f);
    assert.deepEqual(t.seen, NONE(0));
    assert.deepEqual(rows(m), [...before.slice(0, 3), note(want)]);
    assert.equal(f.writes, 0);
    if (want === "No room") assert.equal(f.bdos[20] ?? 0, 0, "no record read before the room check");
    assert.equal(panels(m), digest);
    press(m, KEY.UP);
    assert.equal(rows(m)[1].slice(0, 7), ">W5.TXT");
    quit(m);
    assert.deepEqual(m.violations, []);
  });
}

// Card reads rejected during F4: from the first read, the descriptor of
// TC's volume cannot be read; from the first record read, the overlay's
// data cannot; from the file's first record, the file's cannot. Each way
// nothing is entered, the panels stay, a disk error resets just the drive
// it came from and a retry once the card is healed enters the editor.

for (const [what, from, want, resets] of [
  ["from F4's first read", null, "No editor", 0],
  ["from the overlay's first record read", 1, "Read error", 1],
  ["from the file's first record read", RECS + 1, "Read error", 1],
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
    const f = fkey(m, KEY.F4);
    fault.heal();
    m.step = step;
    cost(`F4 with card reads rejected ${what}`, f);
    assert.ok(fault.failed > 0, "the card rejected a read");
    assert.deepEqual(rows(m), [...before.slice(0, 3), note(want)]);
    assert.equal(f.bdos[37] ?? 0, resets, "TC's drive reset after a returned disk error");
    assert.equal(f.writes, 0);
    assert.equal(panels(m), digest);
    const again = fkey(m, KEY.F4);
    cost(`F4 after the fault ${what}, healed`, again);
    assert.ok(inOverlay(m));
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

// The overlay comes from the drive TC was loaded from (0050h). At B>,
// B:TCEDIT.OVL is never used for A:TC, nor for TC found on A: by the
// CCP's retry, whether A: has one or not.

for (const [line, what, a, want] of [
  ["A:TC", "A: has the matched overlay and B: a wrong one", OVL, "Unchanged"],
  ["A:TC", "A: has none and B: the matched one", null, "No editor"],
  ["TC", "A: has the matched overlay and B: a wrong one", OVL, "Unchanged"],
]) {
  test(`${line} run at B>: ${what}`, () => {
    const m = tcMachine(card({ overlay: a, b: { "TCEDIT.OVL": a ? altered((o) => (o[4] ^= 1)) : OVL } }));
    m.typeMatrix("B:\r");
    m.runUntil(() => m.ready(), 100_000_000, "the B> prompt");
    launch(m, line);
    assert.equal(rows(m)[3], ">B:WORK     A:SYSTEM");
    assert.equal(m.read(tcSym("EXEDRV")), 0, "TC's drive is A:");
    const t = trace(m);
    fkey(m, KEY.F4);
    if (want === "Unchanged") press(m, KEY.ESC, undefined, waiting);
    t.stop();
    assert.deepEqual(t.seen, NONE(want === "Unchanged" ? 1 : 0));
    assert.equal(rows(m)[3], note(want));
    quit(m);
    assert.match(rows(m)[3], /^B:WORK> *$/);
    assert.deepEqual(m.violations, []);
  });
}

test("TC's volume no longer the one it came from: No editor", () => {
  const m = tcMachine(card());
  browse(m);
  m.write(tcSym("EXEID"), m.read(tcSym("EXEID")) ^ 1);
  const t = trace(m);
  fkey(m, KEY.F4);
  t.stop();
  assert.deepEqual(t.seen, NONE(0));
  assert.equal(rows(m)[3], note("No editor"));
  quit(m);
});

test("an empty or failed panel has no current file: F4 does nothing", () => {
  const m = tcMachine(tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: SYSTEM }, { geometry: "G1M", label: "EMPTY", mount: "B" }]));
  launch(m);
  press(m, KEY.TAB);
  const t = trace(m);
  const f = fkey(m, KEY.F4);
  t.stop();
  assert.deepEqual(t.seen, NONE(0));
  assert.deepEqual(Object.keys(f.bdos), ["6"], "no BDOS call but the console's");
  assert.deepEqual(rows(m), [" No files" + " ".repeat(11), blank, blank, blank]);
  quit(m);
});

// The room below (0006h): every record, padded, plus 256 bytes of text.
// Memory from TC's image end to past the jump at the ceiling is dirty
// with guards; the guards above the ceiling must survive.

for (const [what, short, want] of [
  ["exactly fits", 0, "Unchanged"],
  ["is one byte short", 1, "No room"],
]) {
  test(`with (0006h) where the overlay and its minimum text ${what}`, () => {
    const m = tcMachine(card());
    const ceiling = TEXT + 256 - short;
    const e = lowered(m, ceiling);
    settle(m);
    press(m, KEY.TAB);
    const digest = panels(m);
    const t = trace(m);
    const f = fkey(m, KEY.F4);
    if (want === "Unchanged") {
      assert.equal(word16(m, "TXTCAP"), 256, "capacity 256 to the ceiling");
      // W0.TXT, the first file on B:, has one 11-byte line.
      const n = 256 - lines(0).length - 1, left = (n - 12) & ~7, line = "X".repeat(n) + "W0 line 0";
      type(m, "X".repeat(n));
      assert.deepEqual(rows(m), [line.slice(left, left + 20), blank, blank, blank], "the text fills the capacity");
      type(m, "Y");
      assert.deepEqual(rows(m), [line.slice(left, left + 20), blank, blank, "Text full".padEnd(20)], "and no further");
      press(m, KEY.ESC, undefined, waiting);
      type(m, "y");
    }
    t.stop();
    cost(`F4 when the room ${what}`, f);
    assert.deepEqual(t.seen, NONE(short ? 0 : 1));
    assert.equal(rows(m)[3], note(short ? "No room" : "Cancelled"));
    if (short) assert.equal(f.bdos[20] ?? 0, 0, "no record read");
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
  volume(image, "A").write("TCEDIT.OVL", OVL);
  const m = tcMachine(image);
  const guest = cgram(m);
  const t = visits(m, ["WBOOTR", "BDDEF", "CHDROP", tcSym("CGPUT")]);
  const e = { sp: 0, back: 0 };
  enter(m);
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
  assert.match(rows(m).join(""), /TC: no volume/);
  assert.deepEqual(cgram(m), guest);
  assert.ok(transient(m));
  const from = m.output.length;
  m.typeMatrix("DIR TC.COM\r");
  m.runUntil(() => m.ready(), 400_000_000, "DIR after the refusal");
  assert.ok(m.text(from).includes("TC"), "the card read at the next command");
  assert.deepEqual(m.violations, []);
});
