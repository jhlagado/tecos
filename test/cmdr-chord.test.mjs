// Commander's name-first chords. Ctrl or Shift held with Fn and 3 to 6
// reaches TC as F3 to F6, and TC reads the modifier from the matrix. Ctrl asks
// for the name with the field holding the name under the cursor, Shift with it
// empty, and the key's own action follows. The other keys that share the field
// are not changed by a chord before them. Each test runs on the LCD and on the
// GLCD, reads what the display shows and keeps both stacks within their
// bounds. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import {
  dialogue, KEY, cardWrites, chord, data, edSym, filesOf, inEditor, launch, measure, names, noteOn, press, queueKey, rows, state, tcCard, tcSym, textFile, type, waiting,
} from "./lib/cmdr.mjs";
import { boot, volume } from "./lib/fixtures.mjs";

const TEXT = { "A.TXT": textFile("alpha\n"), "B.TXT": textFile("bravo\n"), "C.TXT": textFile("charlie\n") };
const trim = (l) => l.trimEnd();
const [CTRL, SHIFT] = [KEY.CTRL, KEY.SHIFT];

/** SYSTEM on A: with A_FILES beside CMDR.COM and WORK on B: with B_FILES. */
const card = (a = {}, b = TEXT) => tcCard([
  { geometry: "G2M", label: "SYSTEM", mount: "A", files: a },
  { geometry: "G2M", label: "WORK", mount: "B", files: b },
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
  assert.deepEqual(dialogue(m), file("B.TXT"));
  plain(m, KEY.ESC);
  assert.equal(note(m), "Cancelled");
  assert.equal(state(m, 1).cursor, "B.TXT");
  ask(m, SHIFT, KEY.EDIT);
  assert.deepEqual(dialogue(m), file(""));
  plain(m, KEY.ESC);
  ask(m, CTRL, KEY.EDIT);
  plain(m, KEY.ENTER);
  assert.ok(inEditor(m), "Enter opens the file offered");
  assert.equal(top(m)[0], "bravo");
  plain(m, KEY.ESC);
  assert.equal(w.blocks.length, 0, "nothing written so far");
  ask(m, CTRL, KEY.EDIT);
  rub(m, 4, "2.txt");
  assert.deepEqual(dialogue(m), file("B2.TXT"), "Backspace and typing at the name's end");
  plain(m, KEY.ENTER);
  assert.ok(inEditor(m));
  type(m, "HELLO");
  plain(m, KEY.ESC);
  type(m, "\r", 2_000_000_000);
  assert.equal(note(m), "Saved");
  assert.equal(state(m, 1).cursor, "B2.TXT");
  assert.equal(filesOf(image, "B")["B2.TXT"].toString("latin1", 0, 6), "HELLO\x1a");
});

each("F2 keeps its filled field after a Shift chord, and with no file Ctrl+F4's field is empty", (m) => {
  ask(m, SHIFT, KEY.EDIT);
  plain(m, KEY.ESC);
  press(m, ...KEY.RENAME, waiting);
  assert.equal(dialogue(m)[1], "to   A.TXT_");
  plain(m, KEY.ESC);
  press(m, KEY.DEL[0], KEY.DEL[1], waiting);
  type(m, "yn");
  assert.equal(dialogue(m)[3], "Enter yes  Esc no", "letters cannot answer delete");
  plain(m, KEY.ESC);
  assert.deepEqual(names(m, 1), ["A.TXT"]);
  op(m, KEY.DEL);
  op(m, "\r");
  assert.deepEqual(names(m, 1), []);
  ask(m, CTRL, KEY.EDIT);
  assert.deepEqual(dialogue(m), file(""));
  plain(m, KEY.ESC);
}, () => card({}, { "A.TXT": TEXT["A.TXT"] }));

each("Ctrl+F3 and Shift+F3 ask for a listed file to view, and refuse any other", (m, image, before) => {
  to(m, "B.TXT");
  ask(m, CTRL, KEY.VIEW);
  assert.deepEqual(dialogue(m), file("B.TXT", "View"));
  plain(m, KEY.ENTER);
  assert.ok(inEditor(m));
  assert.equal(top(m)[0], "bravo");
  type(m, "x");
  assert.equal(top(m)[0], "bravo", "the viewer, which takes no text");
  plain(m, KEY.ESC);
  assert.equal(state(m, 1).cursor, "B.TXT");

  ask(m, SHIFT, KEY.VIEW);
  assert.deepEqual(dialogue(m), file("", "View"));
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

const named = (verb, src, typed, on) => [`${verb} ${src}`, `to   ${typed}_`, `on   ${on}`, "Enter yes  Esc no"];
const same = (b) => Buffer.from(b);

/** A.TXT and C.TXT of B: marked and the cursor on NAME. */
function marked(m, name) {
  for (const f of ["A.TXT", "C.TXT"]) {
    to(m, f);
    press(m, KEY.SPACE);
  }
  to(m, name);
  assert.deepEqual(state(m, 1), { marks: ["A.TXT", "C.TXT"], cursor: name });
}

/** F7 on the left panel picks B:, so both panels show it, B: active on the right. */
function bothB(m) {
  press(m, KEY.LEFT, undefined, waiting);
  press(m, ...KEY.DRIVE, waiting);
  plain(m, KEY.DOWN);
  plain(m, KEY.ENTER);
  press(m, KEY.RIGHT, undefined, waiting);
  assert.deepEqual(names(m, 0), names(m, 1), "both panels on B:");
}

each("Ctrl+F5 and Shift+F5 copy the cursor's file to the other panel under the name typed, and leave the marks", (m, image, before) => {
  marked(m, "B.TXT");
  const w = cardWrites(m);
  ask(m, CTRL, KEY.COPY);
  assert.deepEqual(dialogue(m), named("Copy", "B.TXT", "B.TXT", "A:SYSTEM"));
  plain(m, KEY.ESC);
  assert.equal(note(m), "Cancelled");
  ask(m, SHIFT, KEY.COPY);
  assert.deepEqual(dialogue(m), named("Copy", "B.TXT", "", "A:SYSTEM"));
  plain(m, KEY.ENTER);
  assert.equal(note(m), "Bad name", "an empty name");
  assert.equal(w.blocks.length, 0, "nothing written so far");
  assert.deepEqual(state(m, 1), { marks: ["A.TXT", "C.TXT"], cursor: "B.TXT" });

  ask(m, CTRL, KEY.COPY);
  rub(m, 4, "2.txt");
  op(m, "\r");
  assert.equal(note(m), "Copied");
  ask(m, SHIFT, KEY.COPY);
  type(m, "third");
  op(m, "\r");
  assert.equal(note(m), "Copied");
  to(m, "A.TXT"); // a marked file keeps its mark
  ask(m, CTRL, KEY.COPY);
  op(m, "\r");
  assert.equal(note(m), "Copied", "the name offered will do on another volume");
  assert.deepEqual(state(m, 1), { marks: ["A.TXT", "C.TXT"], cursor: "A.TXT" });
  assert.deepEqual(filesOf(image, "B"), filesOf(before, "B"), "B: as before");
  const a = filesOf(before, "A");
  assert.deepEqual(filesOf(image, "A"), { ...a, "B2.TXT": same(TEXT["B.TXT"]), THIRD: same(TEXT["B.TXT"]), "A.TXT": same(TEXT["A.TXT"]) });
  press(m, KEY.LEFT, undefined, waiting);
  for (const n of ["B2.TXT", "THIRD", "A.TXT"]) assert.ok(names(m, 0).includes(n), `the other panel lists ${n}`);
});

each("a name typed for F5 that exists asks to replace that name: N keeps it and Enter replaces it", (m, image, before) => {
  to(m, "B.TXT");
  for (const [mod, n, yes] of [[CTRL, 5, false], [SHIFT, 0, true]]) {
    ask(m, mod, KEY.COPY);
    rub(m, n, "old.txt");
    op(m, "\r");
    assert.deepEqual(dialogue(m).slice(0, 2), ["Replace OLD.TXT", "on   A:SYSTEM"]);
    assert.deepEqual(dialogue(m).slice(2), ["N skip  A all", "Enter yes  Esc no"]);
    op(m, yes ? "\r" : "n");
    assert.equal(note(m), yes ? "Copied" : "Cancelled");
    assert.deepEqual(filesOf(image, "A")["OLD.TXT"], same(TEXT[yes ? "B.TXT" : "A.TXT"]));
  }
  assert.deepEqual(filesOf(image, "B"), filesOf(before, "B"), "B: as before");
  assert.equal(Object.keys(filesOf(image, "A")).length, Object.keys(filesOf(before, "A")).length, "no scratch name");
}, () => card({ "OLD.TXT": TEXT["A.TXT"] }));

each("on one volume the F5 chords copy the cursor's file beside it, and plain F5 still takes the mark", (m, image, before) => {
  bothB(m);
  marked(m, "B.TXT");
  ask(m, CTRL, KEY.COPY);
  assert.deepEqual(dialogue(m), named("Copy", "B.TXT", "B.TXT", "B:WORK"));
  rub(m, 4, "2.txt");
  op(m, "\r");
  assert.equal(note(m), "Copied");
  assert.deepEqual(state(m, 1), { marks: ["A.TXT", "C.TXT"], cursor: "B2.TXT" });
  ask(m, SHIFT, KEY.COPY);
  assert.deepEqual(dialogue(m), named("Copy", "B2.TXT", "", "B:WORK"));
  type(m, "b.txt");
  op(m, "\r");
  assert.equal(note(m), "Exists", "no replacement on one volume");
  assert.deepEqual(filesOf(image, "B"), { ...filesOf(before, "B"), "B2.TXT": same(TEXT["B.TXT"]) });
  to(m, "A.TXT");
  press(m, KEY.SPACE); // C.TXT alone marked
  op(m, KEY.COPY);
  assert.deepEqual(dialogue(m), named("Copy", "C.TXT", "C.TXT", "B:WORK"), "plain F5: the mark, its name offered");
  plain(m, KEY.ESC);
});

each("Ctrl+F6 and Shift+F6 move the cursor's file to the other panel under the name typed, and leave the marks", (m, image, before) => {
  marked(m, "B.TXT");
  const w = cardWrites(m);
  ask(m, CTRL, KEY.MOVE);
  assert.deepEqual(dialogue(m), named("Move", "B.TXT", "B.TXT", "A:SYSTEM"));
  plain(m, KEY.ESC);
  assert.equal(note(m), "Cancelled");
  ask(m, SHIFT, KEY.MOVE);
  assert.deepEqual(dialogue(m), named("Move", "B.TXT", "", "A:SYSTEM"));
  plain(m, KEY.ENTER);
  assert.equal(note(m), "Bad name", "an empty name");
  assert.equal(w.blocks.length, 0, "nothing written so far");

  ask(m, CTRL, KEY.MOVE);
  rub(m, 4, "2.txt");
  op(m, "\r");
  assert.equal(note(m), "Moved");
  assert.deepEqual(state(m, 1).marks, ["A.TXT", "C.TXT"]);
  assert.deepEqual(names(m, 1).sort(), ["A.TXT", "C.TXT", "D.TXT"]);
  to(m, "D.TXT");
  ask(m, SHIFT, KEY.MOVE);
  type(m, "old.txt");
  op(m, "\r");
  assert.deepEqual(dialogue(m).slice(0, 2), ["Replace OLD.TXT", "on   A:SYSTEM"]);
  type(m, "n");
  assert.equal(note(m), "Cancelled");
  assert.ok(filesOf(image, "B")["D.TXT"], "N keeps both files");
  assert.deepEqual(filesOf(image, "A")["OLD.TXT"], same(TEXT["A.TXT"]));
  ask(m, CTRL, KEY.MOVE);
  rub(m, 5, "old.txt");
  op(m, "\r");
  type(m, "\r", 2_000_000_000);
  assert.equal(note(m), "Moved");
  assert.deepEqual(state(m, 1).marks, ["A.TXT", "C.TXT"]);
  const { "B.TXT": b, "D.TXT": d, ...rest } = filesOf(before, "B");
  assert.deepEqual(filesOf(image, "B"), rest);
  assert.deepEqual(filesOf(image, "A"), { ...filesOf(before, "A"), "B2.TXT": b, "OLD.TXT": d });
}, () => card({ "OLD.TXT": TEXT["A.TXT"] }, { ...TEXT, "D.TXT": textFile("delta\n") }));

each("on one volume the F6 chords rename the cursor's file, and plain F6 is still refused", (m, image, before) => {
  bothB(m);
  marked(m, "B.TXT");
  ask(m, CTRL, KEY.MOVE);
  assert.deepEqual(dialogue(m), named("Move", "B.TXT", "B.TXT", "B:WORK"));
  rub(m, 4, "2.txt");
  op(m, "\r");
  assert.equal(note(m), "Renamed");
  assert.deepEqual(state(m, 1), { marks: ["A.TXT", "C.TXT"], cursor: "B2.TXT" });
  assert.deepEqual(names(m, 0), names(m, 1), "both panels list the new name");
  const { "B.TXT": b, ...rest } = filesOf(before, "B");
  assert.deepEqual(filesOf(image, "B"), { ...rest, "B2.TXT": b });
  to(m, "A.TXT"); // a marked file keeps its mark under its new name
  ask(m, SHIFT, KEY.MOVE);
  assert.deepEqual(dialogue(m), named("Move", "A.TXT", "", "B:WORK"));
  type(m, "z.txt");
  op(m, "\r");
  assert.equal(note(m), "Renamed");
  assert.deepEqual(state(m, 1), { marks: ["C.TXT", "Z.TXT"].sort((x, y) => names(m, 1).indexOf(x) - names(m, 1).indexOf(y)), cursor: "Z.TXT" });
  ask(m, SHIFT, KEY.MOVE);
  type(m, "c.txt");
  op(m, "\r");
  assert.equal(note(m), "Exists", "no replacement on one volume");
  ask(m, CTRL, KEY.MOVE);
  op(m, "\r");
  assert.equal(note(m), "Unchanged", "the name offered");
  op(m, KEY.MOVE);
  assert.equal(note(m), noteOn(m, "Same file", "0/2").trim(), "plain F6 takes the two marks");
  const { "A.TXT": a, ...others } = rest;
  assert.deepEqual(filesOf(image, "B"), { ...others, "B2.TXT": b, "Z.TXT": a });
});

each("Help names the chords", (m) => {
  press(m, KEY.ONE, KEY.FN, waiting);
  for (let i = 0; i < 5; i += 1) plain(m, KEY.DOWN);
  assert.deepEqual(top(m).slice(0, 2), ["^/Shift+F3-F6 Name", "Tab Switch panel"]);
  plain(m, KEY.ESC);
});

const BIG = data(300 * 128, 5); // more than one directory entry
const bigCard = () => card({}, { ...TEXT, "BIG.DAT": BIG });

/** Both panels on B: and Ctrl+F6 on BIG.DAT to BIG.NEW, its second directory write refused. */
function split(m) {
  bothB(m);
  to(m, "BIG.DAT");
  const w = cardWrites(m, 1);
  ask(m, CTRL, KEY.MOVE);
  rub(m, 3, "new");
  op(m, "\r");
  assert.equal(note(m), "Split name");
  w.heal();
  to(m, "BIG.DAT");
}

each("a rename the F6 chord left split keeps through Escape and a bad name, and the chord again finishes it", (m, image, before) => {
  assert.ok(volume(image, "B").find("BIG.DAT").entries.length > 1);
  split(m);
  ask(m, CTRL, KEY.MOVE);
  plain(m, KEY.ESC);
  assert.equal(note(m), "Cancelled");
  ask(m, SHIFT, KEY.MOVE);
  type(m, "a?");
  op(m, "\r");
  assert.equal(note(m), "Bad name");
  ask(m, CTRL, KEY.MOVE);
  assert.deepEqual(dialogue(m), named("Move", "BIG.DAT", "BIG.DAT", "B:WORK"));
  rub(m, 3, "new");
  op(m, "\r");
  assert.equal(note(m), "Renamed");
  assert.equal(state(m, 1).cursor, "BIG.NEW");
  const { "BIG.DAT": big, ...rest } = filesOf(before, "B");
  assert.deepEqual(filesOf(image, "B"), { ...rest, "BIG.NEW": big }, "the file whole under its new name");
}, bigCard);

// What ended the chance to finish before the chords still does, as does a
// chord whose copy goes ahead: another operation came between.
each("plain F5, F6 and F8, and a chord's copy that goes ahead, end the chance to finish a split rename", (m, image) => {
  split(m);
  const pend = () => m.read(tcSym("PEND"));
  const kept = pend();
  assert.notEqual(kept, 0);
  const ends = (what, f) => {
    m.write(tcSym("PEND"), kept);
    f();
    assert.equal(pend(), 0, what);
  };
  to(m, "A.TXT");
  ends("plain F5, then Escape", () => { op(m, KEY.COPY); assert.equal(pend(), 0, "at its prompt"); plain(m, KEY.ESC); });
  ends("plain F6", () => op(m, KEY.MOVE));
  ends("F8, then Escape", () => { op(m, KEY.DEL); plain(m, KEY.ESC); });
  ends("Ctrl+F5 to E.TXT", () => { ask(m, CTRL, KEY.COPY); rub(m, 5, "e.txt"); op(m, "\r"); });
  assert.equal(note(m), "Copied");
  assert.deepEqual(filesOf(image, "B")["E.TXT"], same(TEXT["A.TXT"]));
}, bigCard);
