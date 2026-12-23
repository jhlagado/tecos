// Both panels on the VDP at 40 and 80 columns, through the operations. The
// display is compared after each key with both panels computed from
// Commander's state, and after each operation the names it lists with the
// card's own directories: a copy shows on the other panel, a move leaves one
// and joins the other, a delete goes, F7 gives one panel another volume, and
// a new file, a copy under a new name and a rename show where they are. Each
// question lies over the left panel and leaves nothing behind. A panel with no
// files or whose directory cannot be read says so in its own columns, with
// the active panel named on its volume line. A return from a program shows
// both panels again.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, active0, columns, edSym, failReads, filesOf, inEditor, launch, marks, measure, names, noteOn, noteRow, pane, panel, panelRows, press, shiftF4, tcCard, tcSym, textFile, type, waiting, wantActive0 } from "./lib/cmdr.mjs";
import { boot, volume } from "./lib/fixtures.mjs";

const text = (n) => Object.fromEntries(Array.from({ length: n }, (_, i) => [`W${String(i).padStart(2, "0")}.TXT`, textFile(`work ${i}\n`)]));
const card = (b = text(30), a = {}) => tcCard([
  { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "A.TXT": textFile("a\n"), "B.TXT": textFile("b\n"), ...a } },
  { geometry: "G1M", label: "WORK", mount: "B", files: b },
  { geometry: "G1M", label: "SPARE", mount: "-", files: {} },
]);

for (const w of [40, 80]) {
  const start = (image, line, before = () => {}) => {
    const m = boot(image, { matrix: true, tms: true, width: w });
    before(m);
    launch(m, line);
    return m;
  };
  const shot = (m) => m.screen(w, 24).map((l) => l.trimEnd());
  const check = (m, label, note) => {
    assert.deepEqual(shot(m), panelRows(m, note), label);
    assert.equal(active0(m), wantActive0(m), `${label}: the active volume's label alone reversed`);
  };
  const key = (m, label, k, mod, note) => {
    press(m, k, mod, waiting, 4_000_000_000);
    check(m, label, note);
  };
  // Each panel lists its volume's files, whichever is active. The card's own
  // directory is read by the host.
  const lists = (m, label, drives = ["A", "B"]) => {
    for (const n of [0, 1]) assert.deepEqual([...names(m, n)].sort(), Object.keys(filesOf(m.sdImage, drives[n])).sort(), `${label}: panel ${n}'s files`);
  };
  // A question: the left panel's four top rows are its own and the rest of
  // the screen is both panels as they were.
  const over = (m, label, first, k, mod) => {
    const was = shot(m).map((l) => l.padEnd(w)), x = columns(m)[0];
    press(m, k, mod, waiting);
    const now = shot(m).map((l) => l.padEnd(w));
    assert.match(pane(m, now, 0)[0], first, `${label}: its first row`);
    const rest = (s) => s.map((l, r) => (r < 4 ? l.slice(0, x) + l.slice(x + 20) : l));
    assert.deepEqual(rest(now), rest(was), `${label}: the rest of the screen`);
  };

  test(`${w} columns: copy, move, delete and a volume change show on both panels`, () => {
    const m = start(card());
    let stack = tcSym("STKTOP"), ed = edSym("STACK");
    const step = (f) => {
      const t = measure(m, f);
      stack = Math.min(stack, t.sp);
      ed = Math.min(ed, t.edSp);
    };
    check(m, "start");
    lists(m, "start");
    assert.match(shot(m)[0], /^ *  A:SYSTEM +B:WORK$/, "the volumes");

    // A copy of two marked files from the left to the right.
    while (names(m, 0)[m.read(tcSym("PAN0") + tcSym("PCUR"))] !== "A.TXT") key(m, "to A.TXT", KEY.DOWN);
    key(m, "mark A.TXT", KEY.SPACE);
    key(m, "mark B.TXT", KEY.SPACE);
    step(() => key(m, "two copied", KEY.COPY[0], KEY.COPY[1], noteOn(m, "Copied", "2/2")));
    lists(m, "copied");
    assert.ok(names(m, 1).includes("A.TXT"), "the copy listed on the right");
    assert.deepEqual(marks(m, 0), [], "the marks gone");
    key(m, "the note goes", KEY.UP);

    // A move of two from the right to the left, the count clear of the last
    // cell at 40 columns.
    key(m, "Tab", KEY.TAB);
    key(m, "mark one", KEY.SPACE);
    key(m, "mark two", KEY.SPACE);
    step(() => key(m, "two moved", KEY.MOVE[0], KEY.MOVE[1], noteOn(m, "Moved", "2/2")));
    lists(m, "moved");
    assert.equal(names(m, 1).includes("W00.TXT"), false, "the source gone");
    key(m, "the note goes on Tab", KEY.TAB);
    key(m, "Tab back", KEY.TAB);

    // A delete, first refused.
    over(m, "the delete question", /^Delete/, KEY.DEL[0], KEY.DEL[1]);
    key(m, "refused", "n");
    over(m, "the question again", /^Delete/, KEY.DEL[0], KEY.DEL[1]);
    step(() => key(m, "deleted", "y"));
    lists(m, "deleted");

    // F7 gives the right panel the spare volume, which is empty, asked
    // first. The left panel keeps its place.
    const spare = () => {
      over(m, "the picker", /^.[AB]:/, KEY.DRIVE[0], KEY.DRIVE[1]);
      press(m, KEY.RIGHT, KEY.CTRL, waiting);
      press(m, KEY.ENTER, undefined, waiting);
      assert.match(pane(m, shot(m), 0)[0], /^ Replace B:/, "SPARE takes B:'s drive");
    };
    spare();
    key(m, "SPARE refused", KEY.ESC);
    spare();
    key(m, "SPARE taken", KEY.ENTER);
    assert.match(pane(m, shot(m), 1)[1], /^ No files/, "an empty panel says so in its columns");
    assert.match(pane(m, shot(m), 1)[0], /^  B:SPARE$/, "under its volume");
    assert.equal(active0(m).trim(), "B:SPARE", "the active one");
    for (const k of [KEY.DOWN, KEY.UP, KEY.SPACE]) key(m, "a move on no files", k);
    key(m, "Page Down on no files", KEY.DOWN, KEY.CTRL);
    key(m, "Tab from no files", KEY.TAB);
    assert.match(pane(m, shot(m), 1)[0], /^  B:SPARE$/, "in the same place when not active");

    assert.ok(stack >= tcSym("STKBASE"), `TC's stack: ${tcSym("STKTOP") - stack} of 64 bytes`);
    assert.ok(ed >= edSym("STKLO"), `the editor's stack: ${edSym("STACK") - ed} of 96 bytes`);
    console.log(`${w} columns: TC's stack ${tcSym("STKTOP") - stack} of 64 in the operations`);
  });

  test(`${w} columns: names typed, the editor and a return from a program`, () => {
    const m = start(card(text(4)));

    // The viewer opened from the left panel leaves both to be drawn, and a
    // file refused unopened puts its note on a panel drawn already.
    press(m, KEY.VIEW[0], KEY.VIEW[1], waiting);
    assert.ok(inEditor(m), "the viewer");
    key(m, "the viewer left", KEY.ESC);
    while (names(m, 0)[m.read(tcSym("PAN0") + tcSym("PCUR"))] !== "CMDR.COM") key(m, "to CMDR.COM", KEY.DOWN);
    key(m, "CMDR.COM refused", KEY.VIEW[0], KEY.VIEW[1], noteRow("Not text"));
    key(m, "the note goes", KEY.UP);
    key(m, "Tab", KEY.TAB);
    key(m, "Down", KEY.DOWN);

    // A new file on the right panel: the prompt at the left panel's place
    // and the editor alone on the screen.
    const before = shot(m);
    shiftF4(m);
    assert.match(pane(m, shot(m), 0)[0], /^New file/, "the prompt");
    assert.deepEqual(pane(m, shot(m), 1), pane(m, before, 1), "the right panel beside it");
    type(m, "NEW.TXT\r");
    assert.ok(inEditor(m), "the editor");
    type(m, "hello");
    assert.equal(shot(m)[0], "hello", "the text from the first column");
    assert.ok(shot(m).slice(1).every((l) => l === ""), "nothing else on the screen");
    press(m, KEY.ESC, undefined, waiting);
    type(m, "y", 2_000_000_000);
    check(m, "saved");
    lists(m, "saved");
    assert.equal(names(m, 1)[m.read(tcSym("PAN1") + tcSym("PCUR"))], "NEW.TXT", "the cursor on it");
    key(m, "a key after the save", KEY.UP);

    // F2, first left by Escape.
    over(m, "the rename prompt", /^Rename/, KEY.RENAME[0], KEY.RENAME[1]);
    key(m, "rename left", KEY.ESC);
    over(m, "the rename prompt again", /^Rename/, KEY.RENAME[0], KEY.RENAME[1]);
    type(m, "\b".repeat(12) + "Z.TXT\r", 2_000_000_000);
    check(m, "renamed");
    lists(m, "renamed");
    assert.ok(names(m, 1).includes("Z.TXT"), "the new name");

    // Help, then a command and the return to both panels.
    const active = pane(m, shot(m), 1);
    press(m, KEY.ONE, KEY.FN, waiting);
    assert.match(pane(m, shot(m), 0)[0], /^F1 Help/, "Help over the left panel");
    assert.deepEqual(pane(m, shot(m), 1), active, "the active panel as it was");
    key(m, "Help left", KEY.ESC);
    over(m, "the command line", /^Run/, KEY.ENTER, KEY.CTRL);
    key(m, "the command line left", KEY.ESC);
    press(m, KEY.ENTER, KEY.CTRL, waiting);
    type(m, "DIR");
    const from = m.cycles;
    press(m, KEY.ENTER, undefined, () => m.cycles - from > 2_000_000 && waiting(m), 400_000_000);
    check(m, "back from DIR");
    lists(m, "back from DIR");
    assert.equal(m.read(tcSym("ACTIVE")), 1, "the right panel active again");
  });

  test(`${w} columns: a copy under a new name shows on both panels of one volume`, () => {
    const m = start(card(text(4)), "CMDR B: B:");
    check(m, "start");
    over(m, "F5's prompt", /^Copy/, KEY.COPY[0], KEY.COPY[1]);
    type(m, "\b".repeat(12) + "Q.TXT\r", 2_000_000_000);
    check(m, "copied");
    lists(m, "copied", ["B", "B"]);
    assert.ok(names(m, 0).includes("Q.TXT") && names(m, 1).includes("Q.TXT"), "on both");
  });

  // A read that fails part way lists nothing and leaves names in the table. The
  // copy takes the directory's first slot, so the first of them is listed second.
  test(`${w} columns: a panel with no files listed has its cursor on the first file once it is read`, () => {
    const image = card(text(3));
    volume(image, "B").erase("W00.TXT");
    let second = false, failed = 0;
    const m = start(image, undefined, (m) => {
      const step = m.step.bind(m);
      m.step = () => {
        const c = m.cpu.cpu;
        if (m.pc === tcSym("READTWO")) second = true;
        if (second && !failed && m.pc === tcSym("FCBDO") && c.c === 18) {
          failed = 1;
          c.a = 0xff; // a disk error: H is not 0
          c.h = 1;
          c.pc = m.read(c.sp) | (m.read(c.sp + 1) << 8);
          c.sp += 2;
        }
        return step();
      };
    });
    assert.match(pane(m, shot(m), 1)[1], /^ Read error/, "the right panel's note");
    while (names(m, 0)[panel(m, 0).cursor] !== "A.TXT") key(m, "to A.TXT", KEY.DOWN);
    key(m, "copied", KEY.COPY[0], KEY.COPY[1]);
    assert.deepEqual(names(m, 1), ["A.TXT", "W01.TXT", "W02.TXT"], "the copy in the first slot");
    assert.equal(panel(m, 1).cursor, 0, "the cursor on the first file");
  });

  // CMD-9: no key is seen while a directory is read, so no list shows until both are read.
  test(`${w} columns: both panels say Reading until both are read, at the start and after a program`, () => {
    for (const [line, active] of [["CMDR A:R.COM", 0], ["CMDR A: B:R.COM", 1]]) {
      let seen = [], second = false;
      const prog = { "R.COM": Uint8Array.of(0xc9) };
      const m = start(card({ ...text(4), ...prog }, prog), line, (m) => {
        const step = m.step.bind(m);
        m.step = () => {
          if (m.pc === tcSym("READTWO")) second = true;
          else if (second && m.pc === tcSym("ADDENT")) seen.push(Object.assign(shot(m), { reversed: active0(m) })); // an entry of the second read
          else if (second && m.pc === tcSym("MAIN")) second = false;
          return step();
        };
      });
      const reading = (label) => {
        assert.ok(seen.length >= 3, `${label}: the second read seen`);
        for (const s of [seen[0], seen.at(-1)]) for (const n of [0, 1]) {
          const p = pane(m, s, n);
          assert.equal(p[1], " Reading", `${label}: panel ${n}'s note`);
          assert.equal(p.slice(2, 23).join(""), "", `${label}: panel ${n} lists nothing`);
          assert.equal(p[0], `  ${["A:SYSTEM", "B:WORK"][n]}`, `${label}: panel ${n}'s volume`);
          if (n === active) assert.equal(s.reversed, `${" ".repeat(columns(m)[n])}${p[0]}`, `${label}: the active one reversed`);
        }
        seen = [];
        check(m, `${label}: both lists`);
        lists(m, label);
      };
      reading(`${line}: start`);
      key(m, `${line}: a program and back`, KEY.ENTER);
      reading(`${line}: return`);
    }
  });

  test(`${w} columns: a volume that cannot be read says so in its panel and Tab reads it`, () => {
    let fault;
    const m = start(card(text(4)), undefined, (m) => {
      const at = tcSym("READTWO"), step = m.step.bind(m);
      m.step = () => {
        if (m.pc === at && !fault) fault = failReads(m, () => true);
        return step();
      };
    });
    assert.ok(fault.failed > 0, "the card rejected a read");
    check(m, "start");
    assert.match(pane(m, shot(m), 1)[1], /^ Read error/, "the right panel's note");
    key(m, "Down on the left", KEY.DOWN);
    fault.heal();
    key(m, "Tab", KEY.TAB);
    lists(m, "read again");
    key(m, "Tab back", KEY.TAB);
  });

  // CMD-8: a panel whose first read failed, then a copy to its volume. A copy
  // leaves the directory in the ROM's cache, where no card fault reaches the
  // read after it, so there the second entry's search is made to fail.
  for (const still of [false, true]) test(`${w} columns: a copy to a panel that could not be read reads it again${still ? " and keeps Read error when that fails" : ""}`, () => {
    let fault, renewed = false, failed = 0;
    const m = start(card(text(4)), undefined, (m) => {
      const step = m.step.bind(m);
      m.step = () => {
        const c = m.cpu.cpu;
        if (m.pc === tcSym("READTWO") && !fault) fault = failReads(m, () => true);
        if (m.pc === tcSym("RENEW")) renewed = true;
        if (still && renewed && !failed && m.pc === tcSym("FCBDO") && c.c === 18) {
          failed = 1;
          c.a = 0xff; // a disk error: H is not 0
          c.h = 1;
          c.pc = m.read(c.sp) | (m.read(c.sp + 1) << 8);
          c.sp += 2;
        }
        return step();
      };
    });
    check(m, "start");
    assert.match(pane(m, shot(m), 1)[1], /^ Read error/, "the right panel's note");
    while (names(m, 0)[m.read(tcSym("PAN0") + tcSym("PCUR"))] !== "A.TXT") key(m, "to A.TXT", KEY.DOWN);
    fault.heal();
    key(m, "copied", KEY.COPY[0], KEY.COPY[1]);
    assert.match(pane(m, shot(m), 0)[23], /^ Copied/, "the note");
    assert.deepEqual(filesOf(m.sdImage, "B")["A.TXT"], filesOf(m.sdImage, "A")["A.TXT"], "the copy on the card");
    if (still) {
      assert.equal(failed, 1, "the panel tried again");
      assert.match(pane(m, shot(m), 1)[1], /^ Read error/, "and says so still");
      assert.deepEqual(names(m, 1), [], "with no part of the list");
      key(m, "Tab", KEY.TAB);
    }
    lists(m, "read again");
    key(m, "Down", KEY.DOWN);
  });

  test(`${w} columns: a scroll, marks and Escape on either panel leave the other as it was`, () => {
    const m = start(card(text(30), text(26)));
    for (const side of ["left", "right"]) {
      const n = side === "left" ? 0 : 1;
      const other = pane(m, shot(m), 1 - n);
      const k = (label, code, mod) => {
        key(m, `${side}: ${label}`, code, mod);
        assert.deepEqual(pane(m, shot(m), 1 - n), other, `${side}: ${label} leaves the other panel`);
      };
      k("End", KEY.RIGHT, KEY.CTRL);
      k("Space at the last file", KEY.SPACE);
      k("Home", KEY.LEFT, KEY.CTRL);
      for (let i = 0; i < 22; i += 1) k(`Down ${i}`, KEY.DOWN);
      for (let i = 0; i < 3; i += 1) k(`Shift+Up ${i}`, KEY.UP, KEY.SHIFT);
      k("Shift+Down", KEY.DOWN, KEY.SHIFT);
      k("Page Up", KEY.UP, KEY.CTRL);
      k("Escape", KEY.ESC);
      key(m, `${side}: Tab`, KEY.TAB);
    }
    key(m, "Left on the left", KEY.LEFT);
    key(m, "Right", KEY.RIGHT);
    key(m, "Right on the right", KEY.RIGHT);
  });
}
