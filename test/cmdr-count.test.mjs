// The marked count. On the GLCD and the VDP a panel with marked files shows
// their number in brackets after its volume's label, and nothing when none is
// marked. It follows Space, a Shift range, Escape, each file of a batch, a file
// the batch keeps, Tab and a volume change. Of two volumes too long for one
// row the one not active is cut. The LCD shows none. The volume rows are written out in full.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, active0, atWork, columns, hit, launch, panelRows, press, screen, tcCard, tcSym, textFile, type, waiting, wantActive0 } from "./lib/cmdr.mjs";
import { boot } from "./lib/fixtures.mjs";

const DISPLAYS = { LCD: {}, GLCD: { display: "glcd" }, "VDP at 32": { tms: true, width: 32 }, "VDP at 40": { tms: true, width: 40 }, "VDP at 80": { tms: true, width: 80 } };
const some = (names) => Object.fromEntries(names.map((n) => [n, textFile(`${n}\n`)]));
const FILES = some(["A.TXT", "B.TXT", "C.TXT", "D.TXT", "E.TXT"]);
const start = (display, { label = "SYSTEM", other = {} } = {}) => {
  const m = boot(tcCard([
    { geometry: "G1M", label, mount: "A", files: FILES },
    { geometry: "G8M", label: "WORK", mount: "B", files: other },
    { geometry: "G1M", label: "GAMES", mount: "C", files: {} },
  ]), { matrix: true, ...DISPLAYS[display] });
  launch(m);
  return m;
};

for (const display of Object.keys(DISPLAYS).slice(1)) {
  const pair = /40|80/.test(display);
  // The top row with LEFT and RIGHT, or on one panel both in its 20 columns.
  const volumes = (m) => (pair ? columns(m) : [0]).map((x) => screen(m)[0].padEnd(x + 20).slice(x, x + 20).trimEnd());
  const vols = (left, right) => (pair ? [`  ${left}`, `  ${right}`] : [`  ${left}${right.padStart(18 - left.length)}`]);
  const shows = (m, left, right, label) => {
    assert.deepEqual(volumes(m), vols(left, right), label);
    assert.deepEqual(screen(m), panelRows(m).map((l) => l.trimEnd()), `${label}: the whole screen`);
    assert.equal(active0(m), wantActive0(m), `${label}: the active volume's label alone reversed`);
  };

  test(`${display}: the number of files marked follows every change of the marks`, () => {
    const m = start(display, { other: some(["C.TXT"]) });
    const key = (k, mod) => press(m, k, mod, waiting);
    shows(m, "A:SYSTEM", "B:WORK", "none marked");
    key(KEY.SPACE);
    shows(m, "A:SYSTEM (1)", "B:WORK", "Space");
    key(KEY.DOWN, KEY.SHIFT);
    key(KEY.DOWN, KEY.SHIFT);
    shows(m, "A:SYSTEM (4)", "B:WORK", "a Shift range from the row under it");
    key(KEY.UP, KEY.SHIFT);
    shows(m, "A:SYSTEM (3)", "B:WORK", "one back");
    key(KEY.TAB);
    shows(m, "A:SYSTEM (3)", "B:WORK", "the other panel active");
    key(KEY.SPACE);
    assert.deepEqual(volumes(m), pair ? ["  A:SYSTEM (3)", "  B:WORK (1)"] : ["  A:SYSTEMB:WORK (1)"], "a count on both, or the one not active cut");
    key(KEY.ESC);
    shows(m, "A:SYSTEM (3)", "B:WORK", "Escape for this panel alone");
    key(KEY.TAB);

    // A, B and C to B:, where C is. N keeps C with its mark.
    const seen = new Set();
    const { shots } = atWork(m, () => {
      hit(m, KEY.COPY);
      type(m, "n", 4_000_000_000);
    });
    for (const s of shots) for (const [n] of s.join("\n").matchAll(/\(\d+\)/g)) seen.add(n);
    assert.deepEqual([...seen], ["(3)", "(2)", "(1)"], "one less for each file done");
    key(KEY.LEFT); // the note goes
    shows(m, "A:SYSTEM (1)", "B:WORK", "the kept file");
    key(KEY.ESC);
    shows(m, "A:SYSTEM", "B:WORK", "Escape");

    // The cursor's file and the next one deleted.
    key(KEY.SPACE);
    key(KEY.SPACE);
    shows(m, "A:SYSTEM (2)", "B:WORK", "two to delete");
    hit(m, KEY.DEL);
    type(m, "y", 4_000_000_000);
    key(KEY.LEFT);
    shows(m, "A:SYSTEM", "B:WORK", "deleted");

    // Another volume has none of the marks.
    key(KEY.SPACE);
    shows(m, "A:SYSTEM (1)", "B:WORK", "one");
    hit(m, KEY.DRIVE);
    hit(m, KEY.DOWN);
    hit(m, KEY.DOWN);
    press(m, KEY.ENTER, undefined, waiting);
    shows(m, "C:GAMES", "B:WORK", "another volume");
  });

  test(`${display}: 512 after the longest label fills the 20 cells and has no closing bracket`, () => {
    const m = start(display, { label: "ABCDEFGHIJK" });
    for (let i = 0; i < 64; i++) m.write(tcSym("MRK0") + i, 0xff);
    m.write(tcSym("PAN0") + tcSym("PBND"), 0xff); // every row again
    press(m, KEY.DOWN, undefined, waiting);
    if (pair) assert.deepEqual(volumes(m), ["  A:ABCDEFGHIJK (512", "  B:WORK"], "beside the other panel's");
    else assert.deepEqual(volumes(m), ["  A:ABCDEFGHIJK (512"], "no room for the other");
    assert.deepEqual(screen(m), panelRows(m).map((l) => l.trimEnd()), "and the rows under it are whole");
    assert.equal(active0(m), wantActive0(m), "the label alone reversed");
  });
}

test("LCD: the volumes show no count", () => {
  const m = start("LCD");
  press(m, KEY.SPACE, undefined, waiting);
  press(m, KEY.LEFT, undefined, waiting);
  assert.equal(screen(m)[3], "→A:SYSTEM     B:WORK");
});
