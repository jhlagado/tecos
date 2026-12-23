// The panel's row. On the GLCD and the VDP column 0 holds the cursor, column 1
// a marked file's "*", columns 2 to 13 the name and 14 to 19 the size, so a
// mark never moves a name. The LCD keeps one cell for both. The rows are
// written out here in full, apart from panelRows' own idea of them, and the
// sizes are main's at 64e5a2a on every display.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import { KEY, columns, launch, names, panelRows, press, screen, tcCard, tcSym, textFile, waiting } from "./lib/tc.mjs";
const { boot } = await tecos("test/lib/fixtures.mjs");

const DISPLAYS = { LCD: {}, GLCD: { display: "glcd" }, "VDP at 32": { tms: true, width: 32 }, "VDP at 40": { tms: true, width: 40 }, "VDP at 80": { tms: true, width: 80 } };
const FILES = Object.fromEntries(["A.TXT", "LONGNAME.TXT", "README", "Z.TXT"].map((n) => [n, textFile(`${n}\n`)]));
const start = (display) => {
  const m = boot(tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G8M", label: "WORK", mount: "B", files: FILES },
  ]), { matrix: true, ...DISPLAYS[display] });
  launch(m);
  press(m, KEY.TAB, undefined, waiting); // B:
  return m;
};

/** The first COUNT rows of panel N, 20 cells each. */
const cells = (m, n, count) => {
  const at = columns(m), x = at[n] ?? at[0];
  return screen(m).slice(m.read(tcSym("TERM")) ? 1 : 0).slice(0, count).map((l) => l.padEnd(x + 20).slice(x, x + 20));
};

for (const display of Object.keys(DISPLAYS)) {
  const lcd = display === "LCD";
  const pick = (one, two) => (lcd ? one : two);
  test(`${display}: the cursor and the mark have ${pick("one cell", "a column each")}`, () => {
    const m = start(display);
    const key = (k, mod) => press(m, k, mod, waiting);
    const whole = () => assert.deepEqual(screen(m), panelRows(m).map((l) => l.trimEnd()), "the whole screen");
    key(KEY.DOWN);
    key(KEY.SPACE); // LONGNAME.TXT marked, README the cursor's
    whole();
    assert.deepEqual(cells(m, 1, 4), pick(
      [" A.TXT           128", "+LONGNAME.TXT    128", ">README          128", " Z.TXT           128"],
      ["  A.TXT          128", " *LONGNAME.TXT   128", "> README         128", "  Z.TXT          128"],
    ), "a mark and a cursor");
    key(KEY.UP);
    whole();
    assert.deepEqual(cells(m, 1, 3), pick(
      [" A.TXT           128", "*LONGNAME.TXT    128", " README          128"],
      ["  A.TXT          128", ">*LONGNAME.TXT   128", "  README         128"],
    ), "the cursor on a marked file");
    if (columns(m).length > 1) {
      key(KEY.TAB); // the other panel active
      whole();
      assert.equal(cells(m, 1, 2)[1], "-*LONGNAME.TXT   128", "the cursor of the panel that is not active");
      key(KEY.TAB);
    }
    key(KEY.ESC);
    whole();
    assert.equal(cells(m, 1, 2)[1], pick(">LONGNAME.TXT    128", "> LONGNAME.TXT   128"), "no mark");
  });

  test(`${display}: every size ends in the last column, and six digits meet a name of 12`, () => {
    const m = start(display);
    const i = names(m, 1).indexOf("LONGNAME.TXT");
    const base = tcSym("PAN1") + tcSym("PTAB");
    const at = (m.read(base) | (m.read(base + 1) << 8)) + 14 * i + 11;
    for (const [records, size] of [
      [0, "     0"], [1, "   128"], [8, "  1024"], [781, " 99968"], [782, "100096"],
      [7812, "999936"], [7813, "  977K"], [8000, " 1000K"], [65535, " 8192K"], [65536, " 8192K"],
    ]) {
      [records & 0xff, (records >> 8) & 0xff, records >> 16].forEach((b, k) => m.write(at + k, b));
      press(m, KEY.ESC, undefined, waiting); // every row drawn
      assert.equal(cells(m, 1, 2)[1], pick(" LONGNAME.TXT ", "  LONGNAME.TXT") + size, `${records} records`);
    }
  });
}
