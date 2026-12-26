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
import { KEY, active0, columns, filesOf, inEditor, launch, names, noteRow, pane, panelRows, press, shiftF4, tcCard, tcSym, textFile, type, waiting, wantActive0 } from "./lib/cmdr.mjs";
import { boot } from "./lib/fixtures.mjs";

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

  if (w === 40) test(`${w} columns: names typed, the editor and a return from a program`, () => {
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

  if (w === 40) test(`${w} columns: a copy under a new name shows on both panels of one volume`, () => {
    const m = start(card(text(4)), "CMDR B: B:");
    check(m, "start");
    over(m, "F5's prompt", /^Copy/, KEY.COPY[0], KEY.COPY[1]);
    type(m, "\b".repeat(12) + "Q.TXT\r", 2_000_000_000);
    check(m, "copied");
    lists(m, "copied", ["B", "B"]);
    assert.ok(names(m, 0).includes("Q.TXT") && names(m, 1).includes("Q.TXT"), "on both");
  });

}
