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
// LCD on the GLCD, where the panel shows whole at the display's height, and
// both stacks stay within their bounds.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import {
  KEY, TC, cardWrites, ctrl, filesOf, inEditor, launch, measure, names, noteRow, panel, panelRows, press, protect, quit, reboot,
  rows, chord, shiftF4, state, tcCard, tcMachine, tcSym, edSym, textFile, type, waiting,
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
  const { "NEW.TXT": made, ...rest } = b;
  assert.deepEqual(rest, filesOf(before, "B"), "A.TXT, B.TXT and HID.SYS as before");
  assert.deepEqual(filesOf(image, "A"), filesOf(before, "A"), "A:'s files as before");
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
  let sp = tcSym("STKTOP");
  for (const [want, text] of [
    ["Bad name", "A?.TXT"], ["Bad name", "*.TXT"], ["Bad name", "A.B.C"], ["Bad name", ""],
    ["Bad name", "X.BAK"], ["Bad name", "X.$$$"], ["Bad name", "TC.CLP"], ["Exists", "HID.SYS"],
  ]) {
    const t = named(m, text);
    sp = Math.min(sp, t.sp);
    assert.ok(!inEditor(m), JSON.stringify(text));
    assert.equal(rows(m)[3], noteRow(want), JSON.stringify(text));
    assert.equal(t.writes, 0);
    assert.equal(state(m, 1).cursor, "B.TXT", "the cursor kept");
  }
  assert.equal(w.blocks.length, 0, "no block written");
  assert.ok(Buffer.from(image).equals(Buffer.from(before)), "the card's image");
  // F2's rename through the same field, Escape and a refused name.
  sp = Math.min(sp, measure(m, () => press(m, KEY.RENAME[0], KEY.RENAME[1])).sp);
  assert.deepEqual(rows(m)[1], pad("to   B.TXT_"), "F2's field");
  sp = Math.min(sp, measure(m, () => press(m, KEY.ESC)).sp);
  sp = Math.min(sp, measure(m, () => press(m, KEY.RENAME[0], KEY.RENAME[1])).sp);
  sp = Math.min(sp, measure(m, () => type(m, "\b\b\b\b\bA.TXT")).sp);
  sp = Math.min(sp, measure(m, () => press(m, KEY.ENTER, undefined, waiting, 2_000_000_000)).sp);
  assert.equal(rows(m)[3], noteRow("Exists"), "F2 onto A.TXT");
  quit(m);

  for (const [what, vol, soft] of [["a read-only volume", { readOnly: true }], ["BDOS 28", {}, true]]) {
    const image = card({}, { vol });
    const before = image.slice();
    const m = tcMachine(image);
    if (soft) protect(m, 1);
    else launch(m);
    press(m, KEY.TAB);
    const w = cardWrites(m);
    sp = Math.min(sp, named(m, "N.TXT").sp);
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
  assert.ok(sp >= tcSym("STKBASE"), `TC's stack on refusals and F2: ${tcSym("STKTOP") - sp} of 64 bytes`);
  console.log(`refusals and F2: TC's stack ${tcSym("STKTOP") - sp} of 64`);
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

// Refused writes: before the rename a retry after the card heals makes the
// file. A refused rename leaves the checked NEW.$$$, which TC never deletes,
// so the retry is refused and names it, as for any save.

test("a first save refused at each card write keeps the text, and a retry after the card heals makes the file or names NEW.$$$", () => {
  for (let n = 0; n < 4; n += 1) {
    const image = card();
    const before = image.slice();
    const m = onB(image);
    named(m, "new.txt");
    type(m, "HELLO");
    const w = cardWrites(m, n);
    exitSave(m);
    assert.ok(w.refused > 0, `write ${n} refused`);
    assert.match(rows(m)[0], /^Write fail/, `write ${n}`);
    w.heal();
    key(m, KEY.SPACE);
    assert.equal(rows(m)[3], pad("Not saved: text kept"), `write ${n}`);
    exitSave(m);
    const b = filesOf(image, "B");
    const { "NEW.TXT": made, "NEW.$$$": left, ...rest } = b;
    if (n < 3) {
      assert.equal(rows(m)[3], noteRow("Saved"), `write ${n}: the retry`);
      assert.ok(made.equals(saved("HELLO")), `write ${n}: the bytes`);
      assert.ok(!left && !("NEW.BAK" in b), `write ${n}: no scratch name or backup`);
    } else {
      assert.deepEqual(rows(m), [pad("Exists     check"), pad("New   B:NEW.$$$"), pad(""), pad("")], "the rename refused");
      assert.ok(!made && left.equals(saved("HELLO")), "the checked copy kept");
    }
    assert.deepEqual(rest, filesOf(before, "B"), `write ${n}: the other files`);
    assert.deepEqual(volume(image, "B").verify(), []);
  }
});

// A failure once NEW.$$$ is NEW.TXT: no card fault reaches it, since the
// checks after the rename read only what the BDOS holds, so the open after
// the rename is made to fail as a read error would.

test("a first save failing after its rename names NEW.TXT, and the retry replaces it through the ordinary save", () => {
  const image = card();
  const m = onB(image);
  named(m, "new.txt");
  type(m, "HELLO");
  const at = tcSym("SRCOPEN"), stage = tcSym("STAGE"), step = m.step.bind(m);
  let failed = 0;
  m.step = () => {
    if (m.pc === at && m.read(stage) === 6 && !failed) {
      failed = 1;
      const c = m.cpu.cpu;
      c.a = 2; // Read error
      c.flags.C = 1;
      c.pc = m.read(c.sp) | (m.read(c.sp + 1) << 8);
      c.sp += 2;
    }
    return step();
  };
  exitSave(m);
  m.step = step;
  assert.equal(failed, 1, "the open after the rename failed");
  assert.deepEqual(rows(m), [pad("Read error rename"), pad("New   B:NEW.TXT"), pad(""), pad("")]);
  assert.ok(filesOf(image, "B")["NEW.TXT"].equals(saved("HELLO")), "NEW.TXT made");
  key(m, KEY.SPACE);
  type(m, " WORLD");
  const t = exitSave(m);
  assert.equal(rows(m)[3], noteRow("Saved"), "the retry");
  assert.equal(t.bdos[23], 2, "NEW.TXT to NEW.BAK and NEW.$$$ to NEW.TXT");
  const b = filesOf(image, "B");
  assert.ok(b["NEW.TXT"].equals(saved("HELLO WORLD")), "the retry's bytes");
  assert.ok(!("NEW.$$$" in b) && !("NEW.BAK" in b), "no scratch name or backup");
  assert.equal(state(m, 1).cursor, "NEW.TXT");
  assert.deepEqual(volume(image, "B").verify(), []);
});

test("a first save failing after its rename leaves a NEW.BAK that was there unnamed, and the retry it blocks calls it File", () => {
  const image = card({ "NEW.BAK": textFile("other\n") });
  const m = onB(image);
  named(m, "new.txt");
  type(m, "HELLO");
  const at = tcSym("SRCOPEN"), stage = tcSym("STAGE"), step = m.step.bind(m);
  m.step = () => {
    if (m.pc === at && m.read(stage) === 6) {
      const c = m.cpu.cpu;
      c.a = 2; // Read error
      c.flags.C = 1;
      c.pc = m.read(c.sp) | (m.read(c.sp + 1) << 8);
      c.sp += 2;
      m.step = step;
    }
    return step();
  };
  exitSave(m);
  assert.deepEqual(rows(m), [pad("Read error rename"), pad("New   B:NEW.TXT"), pad(""), pad("")], "NEW.BAK is not this save's");
  key(m, KEY.SPACE);
  for (const again of ["the retry", "and again"]) {
    exitSave(m);
    assert.deepEqual(rows(m), [pad("Exists     check"), pad("Old   B:NEW.TXT"), pad("File  B:NEW.BAK"), pad("")], again);
    key(m, KEY.SPACE);
  }
  const b = filesOf(image, "B");
  assert.ok(b["NEW.TXT"].equals(saved("HELLO")), "NEW.TXT as the first save made it");
  assert.ok(b["NEW.BAK"].equals(Buffer.from(textFile("other\n"))), "NEW.BAK as it was");
  assert.ok(!("NEW.$$$" in b), "no scratch name");
});

test("in one run a new file, then plain F4 on B.TXT, save each, and B.TXT is replaced through the ordinary save", () => {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  named(m, "new.txt");
  type(m, "HELLO");
  exitSave(m);
  assert.equal(state(m, 1).cursor, "NEW.TXT");
  key(m, KEY.LEFT, KEY.CTRL);
  while (state(m, 1).cursor !== "B.TXT") key(m, KEY.DOWN);
  press(m, ...KEY.EDIT, waiting);
  assert.ok(inEditor(m));
  assert.equal(rows(m)[0], pad("b"));
  type(m, "x");
  const t = exitSave(m);
  assert.equal(rows(m)[3], noteRow("Saved"));
  assert.equal(t.bdos[23], 2, "B.TXT to B.BAK and B.$$$ to B.TXT");
  const b = filesOf(image, "B");
  assert.ok(b["B.TXT"].equals(saved("xb\r\n")), "B.TXT's new bytes");
  assert.ok(b["NEW.TXT"].equals(saved("HELLO")), "NEW.TXT unchanged");
  assert.ok(!("B.BAK" in b) && !("B.$$$" in b) && !("NEW.BAK" in b), "no backup or scratch name left");
  assert.ok(b["A.TXT"].equals(filesOf(before, "B")["A.TXT"]) && b["HID.SYS"].equals(filesOf(before, "B")["HID.SYS"]));
  assert.equal(state(m, 1).cursor, "B.TXT");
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

test("Enter, with Shift held or not, opens a text file in the editor and never the prompt", () => {
  for (const [what, enter] of [["Shift+Enter", (m) => chord(m, KEY.SHIFT, [KEY.ENTER])], ["Enter", (m) => press(m, KEY.ENTER, undefined, waiting)]]) {
    const m = onB(card());
    enter(m);
    assert.ok(inEditor(m), `${what}: the editor, not ${JSON.stringify(rows(m))}`);
    assert.deepEqual(rows(m), [pad("b"), pad(""), pad(""), pad("Esc Exit     F1 Help")], `${what}: B.TXT's text`);
  }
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
  const aBefore = [lcd, term].map((m) => filesOf(m.sdImage, "A"));
  let steps = 0, sp = tcSym("STKTOP"), edSp = edSym("STACK");
  const plain = (b, text) => (b < 8 ? "^v*.>.*."[b] : b < 0x20 || b >= 0x80 ? "." : b === 0x7e ? (text ? "~" : ">") : b === 0x7f ? "<" : String.fromCharCode(b));
  const both = (label, f) => {
    f(lcd);
    const t = measure(term, () => f(term));
    sp = Math.min(sp, t.sp);
    edSp = Math.min(edSp, t.edSp);
    steps += 1;
    const cells = lcd.tec1g.state.lcdCtrl.lcd, text = inEditor(lcd);
    if (!text && rows(lcd).map((l) => l.trimEnd()).join("\n") === panelRows(lcd).join("\n")) {
      // The LCD shows its panel: the GLCD shows its whole panel.
      assert.deepEqual(term.glcdScreen(21, 8).map((l) => l.trimEnd()), panelRows(term), label);
      return;
    }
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
  assert.deepEqual([lcd, term].map((m) => filesOf(m.sdImage, "A")), aBefore, "each card's A: files as before");
  const { "NEW.TXT": made, ...rest } = filesOf(term.sdImage, "B");
  assert.deepEqual(rest, filesOf(files({}), "B"), "B:'s other files as before");
  assert.ok(filesOf(term.sdImage, "B")["NEW.TXT"].equals(saved("HELLO\r\nWORLD")));
  assert.ok(steps > 30, `${steps} screens compared`);
  assert.ok(sp >= tcSym("STKBASE"), `TC's stack: ${tcSym("STKTOP") - sp} of 64 bytes`);
  assert.ok(edSp >= edSym("STKLO"), `the editor's stack: ${edSym("STACK") - edSp} of 96 bytes`);
  console.log(`the GLCD: TC's stack ${tcSym("STKTOP") - sp} of 64, the editor's ${edSym("STACK") - edSp} of 96`);
});
