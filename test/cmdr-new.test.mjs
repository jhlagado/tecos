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
import { KEY, cardWrites, filesOf, inEditor, launch, measure, names, noteRow, press, quit, rows, shiftF4, state, tcCard, tcMachine, tcSym, edSym, textFile, type, waiting } from "./lib/cmdr.mjs";
import { volume } from "./lib/fixtures.mjs";

const pad = (t) => t.padEnd(20);
const A_TXT = textFile("alpha\nbeta\n");
const B_TXT = textFile("b\n");
const HID = textFile("hidden\n");
const cost = (what, t) => console.log(`TC new cost ${what}: ${JSON.stringify({ cycles: t.cycles, reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp, edSp: edSym("STACK") - t.edSp })}`);

/** SYSTEM on A: with A_FILES, WORK on B: with A.TXT, B.TXT, the SYS file HID.SYS and B_FILES, VOL the rest of B's description. */
function card(b = {}, { a = {}, vol = {}, plain = false } = {}) {
  const files = plain ? b : { "A.TXT": A_TXT, "B.TXT": B_TXT, "HID.SYS": { bytes: HID, system: true }, ...b };
  return tcCard([
    { geometry: "G2M", label: "SYSTEM", mount: "A", files: a },
    { geometry: "G2M", label: "WORK", mount: "B", files, ...vol },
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

const key = (m, k, mod) => press(m, k, mod, waiting, 2_000_000_000);

/** Shift+Fn+4, NAME typed and Enter: the editor, or the panel with a note. */
function named(m, name) {
  shiftF4(m);
  if (name) type(m, name);
  return measure(m, () => key(m, KEY.ENTER));
}

/** Escape, then Enter to save, with room for the save. */
const exitSave = (m) => measure(m, () => {
  key(m, KEY.ESC);
  type(m, "\r", 2_000_000_000);
});

test("a full directory and a full disk keep the text in the editor and leave no NEW.$$$", () => {
  const fill = Object.fromEntries(Array.from({ length: 509 }, (_, i) => [`F${i}.DAT`, new Uint8Array()]));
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

