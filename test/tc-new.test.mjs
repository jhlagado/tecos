// Commander's new file. Shift+Fn+4 reaches TC as F4, and TC reads Shift from
// the matrix's modifier row: it asks for a name on the active panel's volume
// and opens the editor empty. A save of changed text writes NAME.$$$, checks
// it and renames it to NAME.EXT with no backup, as CP/M text with a 1Ah and
// padding, and the cursor lands on the new file. A later save in the same
// session replaces it through the ordinary save. A listed name opens as F4
// opens it. A bad, wildcard or protected name, a hidden name on the volume, a
// read-only or protected drive and a full panel are refused at the prompt with
// nothing written, as are Escape, an untouched editor and N. A full directory
// or disk keeps the text in the editor. The prompt and the editor match the
// LCD on the GLCD, and both stacks stay within their bounds.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import {
  KEY, TC, cardWrites, ctrl, filesOf, inEditor, launch, measure, names, noteRow, panel, press, protect, quit, reboot,
  rows, shiftF4, state, tcCard, tcMachine, tcSym, edSym, textFile, type, waiting,
} from "./lib/tc.mjs";
const { boot, volume } = await tecos("test/lib/fixtures.mjs");

const pad = (t) => t.padEnd(20);
const A_TXT = textFile("alpha\nbeta\n");
const B_TXT = textFile("b\n");
const HID = textFile("hidden\n");
const cost = (what, t) => console.log(`TC new cost ${what}: ${JSON.stringify({ cycles: t.cycles, reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp, edSp: edSym("STACK") - t.edSp })}`);

/** SYSTEM on A: with A_FILES, WORK on B: with A.TXT, B.TXT, the SYS file HID.SYS and B_FILES, VOL the rest of B's description. */
function card(b = {}, { a = {}, vol = {}, plain = false } = {}) {
  const files = plain ? b : { "A.TXT": A_TXT, "B.TXT": B_TXT, "HID.SYS": { bytes: HID, system: true }, ...b };
  return tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: a },
    { geometry: "G1M", label: "WORK", mount: "B", files, ...vol },
  ]);
}

/** The bytes a new file holds for TEXT: a 1Ah, then 1Ah to the record's end. */
function saved(text) {
  const b = Buffer.from(text, "latin1");
  const out = Buffer.alloc((Math.floor(b.length / 128) + 1) * 128, 0x1a);
  b.copy(out);
  return out;
}

/** A machine on IMAGE with TC started, B: active and the cursor on B.TXT. */
function onB(image) {
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  if (names(m, 1).includes("B.TXT")) press(m, KEY.DOWN);
  return m;
}

/** B:'s and A:'s files as before, and both volumes consistent. */
function same(image, before) {
  for (const d of ["A", "B"]) {
    assert.deepEqual(volume(image, d).verify(), [], `${d}: consistent`);
    assert.deepEqual(filesOf(image, d), filesOf(before, d), `${d}: every file and its bytes`);
  }
}

const prompt = (name = "") => [pad("New file"), pad(`name ${name}_`), pad("on   B:WORK"), pad("Enter yes  Esc no")];
const key = (m, k, mod) => press(m, k, mod, waiting, 2_000_000_000);

/** Shift+Fn+4, NAME typed and Enter: the editor, or the panel with a note. */
function named(m, name) {
  shiftF4(m);
  if (name) type(m, name);
  return measure(m, () => key(m, KEY.ENTER));
}

/** Escape, then Y to save, with room for the save. */
const exitSave = (m) => measure(m, () => {
  key(m, KEY.ESC);
  type(m, "y", 2_000_000_000);
});

test("Shift+Fn+4 asks for a name, and HELLO WORLD saves as a new B:NEW.TXT under the cursor", () => {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  let sp = tcSym("STKTOP"), edSp = edSym("STACK");
  const deep = (t) => ((sp = Math.min(sp, t.sp)), (edSp = Math.min(edSp, t.edSp)), t);
  deep(measure(m, () => shiftF4(m)));
  assert.deepEqual(rows(m), prompt(), "the prompt, the field empty");
  assert.ok(!inEditor(m), "not F4's editor");
  type(m, "new.txt");
  assert.deepEqual(rows(m), prompt("NEW.TXT"));
  const open = deep(measure(m, () => key(m, KEY.ENTER)));
  cost("Enter to an empty editor", open);
  assert.ok(inEditor(m), "the editor");
  assert.deepEqual(rows(m), [pad(""), pad(""), pad(""), pad("Esc Exit     F1 Help")], "no text, the edit help");
  assert.equal(open.writes, 0, "nothing written yet");
  type(m, "HELLO\rWORLD");
  const t = deep(exitSave(m));
  cost("the first save of a new file", t);
  assert.equal(t.bdos[23], 1, "one rename: NEW.$$$ to NEW.TXT");
  assert.equal(rows(m)[3], noteRow("Saved"));
  assert.deepEqual(state(m, 1), { marks: [], cursor: "NEW.TXT" }, "the cursor on the new file");
  assert.ok(names(m, 1).includes("B.TXT"), "the other files still listed");
  const b = filesOf(image, "B");
  assert.ok(b["NEW.TXT"].equals(saved("HELLO\r\nWORLD")), "HELLO CR LF WORLD and 1Ah to the record's end");
  assert.equal(b["NEW.TXT"].length, 128);
  assert.ok(!("NEW.$$$" in b) && !("NEW.BAK" in b), "no scratch name or backup");
  for (const n of ["A.TXT", "B.TXT", "HID.SYS"]) assert.ok(b[n].equals(filesOf(before, "B")[n]), `${n} as before`);
  assert.deepEqual(volume(image, "B").verify(), []);
  assert.ok(sp >= tcSym("STKBASE"), `TC's stack: ${tcSym("STKTOP") - sp} of 64 bytes`);
  assert.ok(edSp >= edSym("STKLO"), `the editor's stack: ${edSym("STACK") - edSp} of 96 bytes`);
  console.log(`the LCD: TC's stack ${tcSym("STKTOP") - sp} of 64, the editor's ${edSym("STACK") - edSp} of 96`);

  // After F10 and a reset Commander lists it and opens the same bytes.
  quit(m);
  reboot(m);
  press(m, KEY.TAB);
  assert.ok(names(m, 1).includes("NEW.TXT"), "listed after a reset");
  assert.ok(filesOf(image, "B")["NEW.TXT"].equals(saved("HELLO\r\nWORLD")), "the same bytes");
  while (state(m, 1).cursor !== "NEW.TXT") press(m, KEY.DOWN);
  press(m, ...KEY.VIEW, waiting);
  assert.deepEqual(rows(m).slice(0, 2), [pad("HELLO"), pad("WORLD")], "F3 shows its text");
});

test("Ctrl-S creates the file, and later saves in the session replace it through the ordinary save", () => {
  const image = card();
  const m = onB(image);
  named(m, "new.txt");
  type(m, "one");
  const first = measure(m, () => ctrl(m, "s"));
  cost("Ctrl-S creating NEW.TXT", first);
  assert.ok(inEditor(m));
  assert.equal(rows(m)[3], pad("Saved"));
  assert.equal(first.bdos[23], 1, "no backup: one rename");
  assert.ok(filesOf(image, "B")["NEW.TXT"].equals(saved("one")));
  type(m, "x".repeat(150));
  const second = measure(m, () => ctrl(m, "s"));
  cost("Ctrl-S replacing NEW.TXT", second);
  assert.equal(rows(m)[3], pad("Saved"));
  assert.equal(second.bdos[23], 2, "NEW.TXT to NEW.BAK and NEW.$$$ to NEW.TXT");
  assert.ok(filesOf(image, "B")["NEW.TXT"].equals(saved(`one${"x".repeat(150)}`)), "two records");
  type(m, "y");
  ctrl(m, "s");
  assert.equal(rows(m)[3], pad("Saved"), "the third save checks the two records the second wrote");
  key(m, KEY.ESC);
  assert.ok(!inEditor(m), "Escape leaves the saved text with no question");
  const b = filesOf(image, "B");
  assert.ok(b["NEW.TXT"].equals(saved(`one${"x".repeat(150)}y`)));
  assert.ok(!("NEW.BAK" in b) && !("NEW.$$$" in b), "no backup or scratch name left");
  assert.equal(state(m, 1).cursor, "NEW.TXT");
  assert.deepEqual(volume(image, "B").verify(), []);
});

test("Escape at the prompt, Escape in an untouched editor and N after typing write nothing and say Cancelled", () => {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  const w = cardWrites(m);
  const was = { names: names(m, 1), panel: panel(m, 1) };
  const back = (what) => {
    assert.ok(!inEditor(m), what);
    assert.equal(rows(m)[3], noteRow("Cancelled"), what);
    assert.deepEqual({ names: names(m, 1), panel: panel(m, 1) }, was, `${what}: the panel and cursor`);
    assert.equal(w.blocks.length, 0, `${what}: no block written`);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)), `${what}: the card's image`);
  };
  shiftF4(m);
  type(m, "x.txt");
  key(m, KEY.ESC);
  back("Escape at the prompt");
  named(m, "x.txt");
  assert.ok(inEditor(m));
  key(m, KEY.ESC);
  back("Escape in an untouched editor");
  named(m, "x.txt");
  type(m, "abc");
  key(m, KEY.ESC);
  type(m, "n");
  back("N after typing");
});

test("a listed name opens as F4 opens it, and the cursor is on it afterwards", () => {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  assert.equal(state(m, 1).cursor, "B.TXT");
  const w = cardWrites(m);
  named(m, "A.TXT");
  assert.ok(inEditor(m), "the editor");
  assert.deepEqual(rows(m).slice(0, 2), [pad("alpha"), pad("beta")], "A.TXT's text");
  key(m, KEY.ESC);
  assert.equal(rows(m)[3], noteRow("Unchanged"), "as F4 leaves untouched text");
  assert.equal(state(m, 1).cursor, "A.TXT");
  assert.equal(w.blocks.length, 0);
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
});

test("bad, wild, protected and hidden names, read-only drives and a full panel are refused with nothing written", () => {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  const w = cardWrites(m);
  for (const [want, text] of [
    ["Bad name", "A?.TXT"], ["Bad name", "*.TXT"], ["Bad name", "A.B.C"], ["Bad name", ""],
    ["Bad name", "X.BAK"], ["Bad name", "X.$$$"], ["Bad name", "TC.CLP"], ["Exists", "HID.SYS"],
  ]) {
    const t = named(m, text);
    assert.ok(!inEditor(m), JSON.stringify(text));
    assert.equal(rows(m)[3], noteRow(want), JSON.stringify(text));
    assert.equal(t.writes, 0);
    assert.equal(state(m, 1).cursor, "B.TXT", "the cursor kept");
  }
  assert.equal(w.blocks.length, 0, "no block written");
  assert.ok(Buffer.from(image).equals(Buffer.from(before)), "the card's image");
  quit(m);

  for (const [what, vol, soft] of [["a read-only volume", { readOnly: true }], ["BDOS 28", {}, true]]) {
    const image = card({}, { vol });
    const before = image.slice();
    const m = tcMachine(image);
    if (soft) protect(m, 1);
    else launch(m);
    press(m, KEY.TAB);
    const w = cardWrites(m);
    named(m, "N.TXT");
    assert.ok(!inEditor(m), what);
    assert.equal(rows(m)[3], noteRow("Read-only"), what);
    assert.equal(w.blocks.length, 0, what);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)), what);
  }

  const many = Object.fromEntries(Array.from({ length: 512 }, (_, i) => [`${i}.DAT`, new Uint8Array(0)]));
  const full = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G8M", label: "WORK", mount: "B", files: many },
  ]);
  const was = full.slice();
  const f = tcMachine(full);
  launch(f);
  press(f, KEY.TAB);
  assert.equal(names(f, 1).length, 512);
  const fw = cardWrites(f);
  named(f, "N.TXT");
  assert.ok(!inEditor(f));
  assert.equal(rows(f)[3], noteRow("Panel full"));
  assert.equal(fw.blocks.length, 0);
  assert.ok(Buffer.from(full).equals(Buffer.from(was)));
});

test("a full directory and a full disk keep the text in the editor and leave no NEW.$$$", () => {
  const fill = Object.fromEntries(Array.from({ length: 253 }, (_, i) => [`F${i}.DAT`, new Uint8Array(1)]));
  const dir = card(fill);
  const block = volume(card(), "B").blockBytes;
  const free = volume(card(), "B").freeBytes();
  const disk = card({ "FILL.DAT": new Uint8Array(free).fill(7) });
  assert.equal(volume(disk, "B").freeBytes(), 0, "no block free");
  assert.ok(block > 0);
  for (const [image, want] of [[dir, "Dir full   make"], [disk, "Disk full  write"]]) {
    const before = image.slice();
    const m = onB(image);
    named(m, "new.txt");
    type(m, "HELLO");
    const t = exitSave(m);
    cost(want.trim(), t);
    assert.deepEqual(rows(m), [want, "", "", ""].map(pad), want);
    key(m, KEY.SPACE);
    assert.ok(inEditor(m), "back in the editor");
    assert.deepEqual(rows(m)[0], pad("HELLO"), "the text kept");
    assert.equal(rows(m)[3], pad("Not saved: text kept"));
    key(m, KEY.ESC);
    type(m, "n");
    assert.equal(rows(m)[3], noteRow("Cancelled"));
    assert.ok(!("NEW.$$$" in filesOf(image, "B")), "no NEW.$$$");
    same(image, before);
    quit(m);
  }
});

test("on an empty panel Shift+Fn+4 makes the panel's only file", () => {
  const image = card({}, { plain: true });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  assert.equal(names(m, 1).length, 0);
  shiftF4(m);
  assert.deepEqual(rows(m), prompt(), "the prompt on an empty panel");
  type(m, "new.txt");
  key(m, KEY.ENTER);
  assert.ok(inEditor(m));
  type(m, "HELLO");
  exitSave(m);
  assert.equal(rows(m)[3], noteRow("Saved"));
  assert.deepEqual(names(m, 1), ["NEW.TXT"]);
  assert.deepEqual(panel(m, 1), { cursor: 0, top: 0 });
  assert.ok(filesOf(image, "B")["NEW.TXT"].equals(saved("HELLO")));
});

test("plain Fn+4 still edits the cursor's file", () => {
  const m = onB(card());
  press(m, ...KEY.EDIT, waiting);
  assert.ok(inEditor(m));
  assert.equal(rows(m)[0], pad("b"));
});

test("on the GLCD the prompt, the editor and the cancelled paths match the LCD, and the cards match", () => {
  const files = (extra) => tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: extra },
    { geometry: "G1M", label: "WORK", mount: "B", files: { "A.TXT": A_TXT, "B.TXT": B_TXT, "HID.SYS": { bytes: HID, system: true } } },
  ]);
  const lcd = boot(files({ "CMDR.COM": TC.bytes, "GLCD.SVC": new Uint8Array(1024), "STARTUP.CMD": textFile("") }), { matrix: true });
  const term = boot(files({}), { matrix: true, display: "glcd" });
  let steps = 0, sp = tcSym("STKTOP"), edSp = edSym("STACK");
  const plain = (b, text) => (b < 8 ? "^v+.>.*."[b] : b < 0x20 || b >= 0x80 ? "." : b === 0x7e ? (text ? "~" : ">") : b === 0x7f ? "<" : String.fromCharCode(b));
  const both = (label, f) => {
    f(lcd);
    const t = measure(term, () => f(term));
    sp = Math.min(sp, t.sp);
    edSp = Math.min(edSp, t.edSp);
    steps += 1;
    const cells = lcd.tec1g.state.lcdCtrl.lcd, text = inEditor(lcd);
    const want = [0, 1, 2, 3].map((r) => Array.from(cells.slice(r * 20, r * 20 + 20), (b) => plain(b, text)).join("").trimEnd());
    assert.deepEqual(term.glcdScreen(21, 8).slice(0, 4).map((l) => l.slice(0, 20)), want, label);
  };
  both("start", (m) => launch(m));
  both("Tab", (m) => press(m, KEY.TAB, undefined, waiting));
  both("Down", (m) => press(m, KEY.DOWN, undefined, waiting));
  both("Shift+Fn+4", (m) => shiftF4(m));
  assert.deepEqual(rows(lcd), prompt());
  for (const ch of "new.txt") both(`typed ${ch}`, (m) => type(m, ch));
  both("Enter", (m) => key(m, KEY.ENTER));
  assert.ok(inEditor(term));
  for (const ch of "HELLO\rWORLD") both(`typed ${JSON.stringify(ch)}`, (m) => type(m, ch));
  both("Escape", (m) => key(m, KEY.ESC));
  both("saved", (m) => type(m, "y", 2_000_000_000));
  assert.equal(rows(lcd)[3], noteRow("Saved"));
  both("prompt again", (m) => shiftF4(m));
  both("typed", (m) => type(m, "x.txt"));
  both("Escape at the prompt", (m) => key(m, KEY.ESC));
  both("prompt for the editor", (m) => shiftF4(m));
  both("typed for the editor", (m) => type(m, "x.txt"));
  both("an untouched editor", (m) => key(m, KEY.ENTER));
  both("left", (m) => key(m, KEY.ESC));
  both("prompt for N", (m) => shiftF4(m));
  both("typed for N", (m) => type(m, "x.txt"));
  both("the editor for N", (m) => key(m, KEY.ENTER));
  both("text for N", (m) => type(m, "abc"));
  both("Escape for N", (m) => key(m, KEY.ESC));
  both("N", (m) => type(m, "n"));
  assert.equal(rows(lcd)[3], noteRow("Cancelled"));
  assert.deepEqual(filesOf(term.sdImage, "B"), filesOf(lcd.sdImage, "B"), "the cards' B: files");
  assert.ok(filesOf(term.sdImage, "B")["NEW.TXT"].equals(saved("HELLO\r\nWORLD")));
  assert.ok(steps > 30, `${steps} screens compared`);
  assert.ok(sp >= tcSym("STKBASE"), `TC's stack: ${tcSym("STKTOP") - sp} of 64 bytes`);
  assert.ok(edSp >= edSym("STKLO"), `the editor's stack: ${edSym("STACK") - edSp} of 96 bytes`);
  console.log(`the GLCD: TC's stack ${tcSym("STKTOP") - sp} of 64, the editor's ${edSym("STACK") - edSp} of 96`);
});
