// Commander's name-first chords. Ctrl or Shift held with Fn and 3 to 6
// reaches TC as F3 to F6, and TC reads the modifier from the matrix. Ctrl asks
// for the name with the field holding the name under the cursor, Shift with it
// empty, and the key's own action follows. The other keys that share the field
// are not changed by a chord before them. Each test runs on the LCD and on the
// GLCD, reads what the display shows and keeps both stacks within their
// bounds. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import {
  KEY, cardWrites, chord, edSym, filesOf, inEditor, launch, measure, names, press, queueKey, rows, state, tcCard, tcSym, textFile, type, waiting,
} from "./lib/tc.mjs";
const { boot, volume } = await tecos("test/lib/fixtures.mjs");

const TEXT = { "A.TXT": textFile("alpha\n"), "B.TXT": textFile("bravo\n"), "C.TXT": textFile("charlie\n") };
const trim = (l) => l.trimEnd();
const [CTRL, SHIFT] = [KEY.CTRL, KEY.SHIFT];

/** SYSTEM on A: with A_FILES beside CMDR.COM and WORK on B: with B_FILES. */
const card = (a = {}, b = TEXT) => tcCard([
  { geometry: "G1M", label: "SYSTEM", mount: "A", files: a },
  { geometry: "G1M", label: "WORK", mount: "B", files: b },
]);

/** The display's top four rows, and its bottom row, where the notes go. */
const glcd = (m) => m.read(tcSym("TERM")) !== 0;
const top = (m) => (glcd(m) ? m.glcdScreen(21, 8).slice(0, 4) : rows(m)).map(trim);
const note = (m) => (glcd(m) ? m.glcdScreen(21, 8)[7] : rows(m)[3]).trim();

const ask = (m, mod, key) => chord(m, mod, [KEY.FN, key[0]]);
const plain = (m, key) => press(m, key, undefined, waiting, 2_000_000_000);
const rub = (m, n, name) => type(m, "\b".repeat(n) + name);

/** Queue KEY and run until TC waits with no key pending, for long copies. */
function op(m, key) {
  queueKey(m, key);
  m.runUntil(() => (m.pumpInput(), m.pending.length === 0 && waiting(m)), 2_000_000_000, `TC after ${JSON.stringify(key)}`);
}

/** The active panel's cursor to NAME. */
function to(m, name) {
  const n = m.read(tcSym("ACTIVE"));
  press(m, KEY.LEFT, CTRL);
  while (state(m, n).cursor !== name) press(m, KEY.DOWN);
}

/** Run STEPS on the LCD and the GLCD with B: active, and check both stacks. */
function each(what, steps, make = card) {
  for (const [on, opts] of [["the LCD", {}], ["the GLCD", { display: "glcd" }]]) {
    test(`${on}: ${what}`, () => {
      const image = make();
      const m = boot(image, { matrix: true, ...opts });
      launch(m);
      assert.equal(glcd(m), on === "the GLCD");
      const t = measure(m, () => {
        press(m, KEY.TAB);
        steps(m, image, image.slice());
      });
      const [sp, ed] = [tcSym("STKTOP") - t.sp, edSym("STACK") - t.edSp];
      console.log(`${on}: ${what}: TC's stack ${sp} of 64, the editor's ${ed} of 96`);
      assert.ok(sp <= 64 && t.edSp >= edSym("STKLO"), "both stacks");
      for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), [], `${d}: consistent`);
    });
  }
}

const file = (name, title = "New file") => [title, `name ${name}_`, "on   B:WORK", "Enter yes  Esc no"];

each("Ctrl+F4 offers the cursor's name and Shift+F4 an empty field, to edit a listed or a new file", (m, image) => {
  to(m, "B.TXT");
  const w = cardWrites(m);
  ask(m, CTRL, KEY.EDIT);
  assert.deepEqual(top(m), file("B.TXT"));
  plain(m, KEY.ESC);
  assert.equal(note(m), "Cancelled");
  assert.equal(state(m, 1).cursor, "B.TXT");
  ask(m, SHIFT, KEY.EDIT);
  assert.deepEqual(top(m), file(""));
  plain(m, KEY.ESC);
  ask(m, CTRL, KEY.EDIT);
  plain(m, KEY.ENTER);
  assert.ok(inEditor(m), "Enter opens the file offered");
  assert.equal(top(m)[0], "bravo");
  plain(m, KEY.ESC);
  assert.equal(w.blocks.length, 0, "nothing written so far");
  ask(m, CTRL, KEY.EDIT);
  rub(m, 4, "2.txt");
  assert.deepEqual(top(m), file("B2.TXT"), "Backspace and typing at the name's end");
  plain(m, KEY.ENTER);
  assert.ok(inEditor(m));
  type(m, "HELLO");
  plain(m, KEY.ESC);
  type(m, "y", 2_000_000_000);
  assert.equal(note(m), "Saved");
  assert.equal(state(m, 1).cursor, "B2.TXT");
  assert.equal(filesOf(image, "B")["B2.TXT"].toString("latin1", 0, 6), "HELLO\x1a");
});

each("F2 keeps its filled field after a Shift chord, and with no file Ctrl+F4's field is empty", (m) => {
  ask(m, SHIFT, KEY.EDIT);
  plain(m, KEY.ESC);
  press(m, ...KEY.RENAME, waiting);
  assert.equal(top(m)[1], "to   A.TXT_");
  plain(m, KEY.ESC);
  press(m, KEY.DEL[0], KEY.DEL[1], waiting);
  type(m, "y", 2_000_000_000);
  assert.deepEqual(names(m, 1), []);
  ask(m, CTRL, KEY.EDIT);
  assert.deepEqual(top(m), file(""));
  plain(m, KEY.ESC);
}, () => card({}, { "A.TXT": TEXT["A.TXT"] }));

each("Ctrl+F3 and Shift+F3 ask for a listed file to view, and refuse any other", (m, image, before) => {
  to(m, "B.TXT");
  ask(m, CTRL, KEY.VIEW);
  assert.deepEqual(top(m), file("B.TXT", "View"));
  plain(m, KEY.ENTER);
  assert.ok(inEditor(m));
  assert.equal(top(m)[0], "bravo");
  type(m, "x");
  assert.equal(top(m)[0], "bravo", "the viewer, which takes no text");
  plain(m, KEY.ESC);
  assert.equal(state(m, 1).cursor, "B.TXT");

  ask(m, SHIFT, KEY.VIEW);
  assert.deepEqual(top(m), file("", "View"));
  type(m, "c.txt");
  plain(m, KEY.ENTER);
  assert.ok(inEditor(m));
  assert.equal(top(m)[0], "charlie");
  type(m, "x");
  assert.equal(top(m)[0], "charlie");
  plain(m, KEY.ESC);
  assert.equal(state(m, 1).cursor, "C.TXT", "the cursor on the file viewed");

  for (const name of ["NONE.TXT", "", "A?.TXT"]) {
    ask(m, SHIFT, KEY.VIEW);
    type(m, name);
    plain(m, KEY.ENTER);
    assert.ok(!inEditor(m), `${name}: not opened`);
    assert.equal(note(m), "Bad name", name);
    assert.equal(state(m, 1).cursor, "C.TXT");
  }
  ask(m, SHIFT, KEY.VIEW);
  plain(m, KEY.ESC);
  assert.equal(note(m), "Cancelled");
  assert.ok(Buffer.from(image).equals(Buffer.from(before)), "the card's image");
  press(m, ...KEY.VIEW, waiting);
  assert.ok(inEditor(m), "plain F3 opens at once");
  plain(m, KEY.ESC);
});
