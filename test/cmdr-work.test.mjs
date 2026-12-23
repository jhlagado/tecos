// Work in progress. While Commander copies, moves or deletes, on one file or
// many, the panels stay on screen. The cursor walks the marked files and each
// one done loses its mark. One block flashes in the last cell of the display
// and is gone when the work ends. Every display is looked at as each file
// starts and at every 20th BDOS call, after a question or a typed name too.
// The note and the cursor at the end are as before. The block flashes for a
// load and a save too, and the editor opens on a clear screen.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, atWork, block, chord, ctrl, data, filesOf, hit, inEditor, launch, noteOn, panelRows, press, screen, state, tcCard, tcSym, textFile, type, waiting } from "./lib/cmdr.mjs";
import { boot } from "./lib/fixtures.mjs";

const DISPLAYS = { LCD: {}, GLCD: { display: "glcd" }, "VDP at 32": { tms: true, width: 32 }, "VDP at 40": { tms: true, width: 40 }, "VDP at 80": { tms: true, width: 80 } };
const BIG = data(20480);
const FILES = { "BIG.DAT": BIG, "NOTE.TXT": textFile("a note\n"), "OLD.TXT": textFile("new text\n") };
const NAMES = Object.keys(FILES);

/** The same files on both sides, so either can be the source, and CMDR.COM on A:. */
const start = (display, side, other = {}) => {
  const files = side ? [other, FILES] : [FILES, other];
  const m = boot(tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: files[0] },
    { geometry: "G8M", label: "WORK", mount: "B", files: files[1] },
  ]), { matrix: true, ...DISPLAYS[display] });
  launch(m);
  if (side) press(m, KEY.TAB, undefined, waiting);
  return m;
};
const mark3 = (m) => {
  for (let i = 0; i < 3; i++) press(m, KEY.SPACE, undefined, waiting);
};
const done = (m, note) => assert.deepEqual(screen(m), panelRows(m, note).map((l) => l.trimEnd()), "both panels and the note");
/** The block showed at least LEAST times, off between. */
const flashed = (frames, least) => assert.ok(frames.filter((on) => on).length >= least, `${frames.length} turns`);

for (const display of Object.keys(DISPLAYS)) for (const side of [0, 1]) {
  test(`${display}, ${side ? "right" : "left"} panel: a copy of three marked files walks them and flashes the block`, () => {
    const m = start(display, side);
    mark3(m);
    const at = state(m, side).cursor;
    const { frames, files, shots } = atWork(m, () => hit(m, KEY.COPY));
    console.log([`TC work ${display} ${side}`, ...shots.at(-1).filter((l) => l.trim()).map((l) => `|${l}|`)].join("\n"));
    assert.deepEqual(files, NAMES, "the cursor on each file in work");
    flashed(frames, 10);
    done(m, noteOn(m, "Copied", "3/3"));
    assert.deepEqual(state(m, side), { marks: [], cursor: at }, "the cursor where it was");
    const to = filesOf(m.sdImage, side ? "A" : "B");
    for (const [n, b] of Object.entries(FILES)) assert.ok(to[n].equals(Buffer.from(b)), n);
  });
}

for (const display of ["LCD", "VDP at 40"]) {
  test(`${display}: move and delete work with the panels on screen`, () => {
    const m = start(display, 1);
    mark3(m);
    let w = atWork(m, () => hit(m, KEY.MOVE));
    assert.deepEqual(w.files, NAMES);
    flashed(w.frames, 10);
    done(m, noteOn(m, "Moved", "3/3"));
    assert.deepEqual(Object.keys(filesOf(m.sdImage, "B")), []);
    press(m, KEY.TAB, undefined, waiting);
    press(m, KEY.LEFT, KEY.CTRL, waiting);
    press(m, KEY.SPACE, undefined, waiting);
    press(m, KEY.DOWN, undefined, waiting);
    press(m, KEY.SPACE, undefined, waiting);
    press(m, KEY.SPACE, undefined, waiting);
    const marked = state(m, 0).marks;
    hit(m, KEY.DEL);
    assert.match(screen(m).join("\n"), /Delete 3 files/);
    w = atWork(m, () => type(m, "y", 4_000_000_000));
    assert.deepEqual(w.files, marked);
    assert.deepEqual(w.frames.filter((on, i) => i || on), [true, false, true], "once over for each file");
    done(m, noteOn(m, "Deleted", "3/3"));
  });

  test(`${display}: a replaced file and a copy under a typed name bring the panels back`, () => {
    const m = start(display, 1, { "BIG.DAT": textFile("old\n") });
    flashed(atWork(m, () => {
      hit(m, KEY.COPY);
      assert.match(screen(m).join("\n"), /Replace BIG\.DAT/);
      type(m, "y", 4_000_000_000);
    }).frames, 5);
    done(m, noteOn(m, "Copied"));
    assert.ok(filesOf(m.sdImage, "A")["BIG.DAT"].equals(Buffer.from(BIG)));
    chord(m, KEY.CTRL, [KEY.FN, KEY.COPY[0]]);
    assert.match(screen(m).join("\n"), /Copy BIG\.DAT/);
    type(m, "\b".repeat(7) + "c.dat");
    flashed(atWork(m, () => hit(m, KEY.ENTER)).frames, 5);
    done(m, noteOn(m, "Copied"));
    assert.ok(filesOf(m.sdImage, "A")["C.DAT"].equals(Buffer.from(BIG)));
  });

  test(`${display}: loading and saving flash the block and leave none in the editor`, () => {
    const long = textFile(Array.from({ length: 1000 }, (_, i) => `line ${i}`).join("\n") + "\n");
    const n = boot(tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: { "A.TXT": long } }, { geometry: "G1M", label: "WORK", mount: "B", files: {} }]), { matrix: true, ...DISPLAYS[display] });
    launch(n);
    const seen = (f) => {
      const step = n.step.bind(n), frames = [], at = tcSym("DOSCALL");
      n.step = () => {
        if (n.pc === at && frames.at(-1) !== block(n)) frames.push(block(n));
        return step();
      };
      try {
        f();
      } finally {
        n.step = step;
      }
      assert.ok(!block(n), "no block after it");
      return frames.filter((on) => on).length;
    };
    assert.ok(seen(() => hit(n, KEY.EDIT)) >= 3, "loading");
    assert.ok(inEditor(n));
    if (display !== "LCD") assert.deepEqual(screen(n).slice(4).join(""), "", "a clear screen under the text");
    type(n, "x");
    assert.ok(seen(() => ctrl(n, "s")) >= 3, "saving");
    assert.ok(inEditor(n));
    assert.match(screen(n)[3], /Saved/);
    if (display !== "LCD") assert.deepEqual(screen(n).slice(4).join(""), "", "and after a save");
    hit(n, KEY.ESC);
    done(n);
  });
}
