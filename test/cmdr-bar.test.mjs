// The volume row on top and the key bar. On the GLCD and the VDP each panel's
// volume is on row 0 with the files directly below it, 6 rows of them on the
// GLCD and 22 on the VDP. The VDP's bottom row names the function keys. A note
// takes the row alone until the next key. Every overlay leaves both whole, and
// no key that moves, marks or changes panels sends the bar again. The rows are
// written out here in full.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, active0, atWork, chord, columns, hit, inEditor, launch, panelRows, press, screen, tcCard, tcSym, textFile, waiting, wantActive0 } from "./lib/cmdr.mjs";
import { boot } from "./lib/fixtures.mjs";

const BAR = {
  "GLCD": "",
  "VDP at 32": "1H 2R 3V 4E 5C 6M 7V 8D 9I 0Q",
  "VDP at 40": "1He 2Re 3Vu 4Ed 5Cp 6Mv 7Vo 8De 9In 0Qt",
  "VDP at 80": "          1Help 2Rename 3View 4Edit 5Copy 6Move 7Vol 8Del 9Info 0Quit",
};
const files = (n, l = "F") => Object.fromEntries(Array.from({ length: n }, (_, i) => [`${l}${String(i).padStart(2, "0")}.TXT`, textFile(`file ${i}\n`)]));

for (const [display, bar] of Object.entries(BAR)) {
  test(`${display}: the volumes on top, the files under them and the bar`, () => {
    const width = Number(/\d+/.exec(display)?.[0] ?? 21), glcd = width === 21;
    const m = boot(tcCard([
      { geometry: "G1M", label: "SYSTEM", mount: "A", files: files(30) },
      { geometry: "G8M", label: "WORK", mount: "B", files: files(25, "G") },
    ]), { matrix: true, ...(glcd ? { display: "glcd" } : { tms: true, width }) });
    // Every row sent wider than a panel, and every one to the bottom row.
    const step = m.step.bind(m), svc = tcSym("TEC_SVC");
    let bars = 0, low = 0;
    m.step = () => {
      const c = m.cpu.cpu;
      if (m.pc === svc && c.c === tcSym("TN_ROW") && c.b) {
        if (c.b === width) bars += 1;
        if (c.d === (glcd ? 7 : 23)) low += 1;
      }
      return step();
    };
    launch(m);
    const height = glcd ? 8 : 24, page = height - 2, two = columns(m).length === 2, x = columns(m)[0];
    const shot = () => screen(m).map((l) => l.trimEnd());
    const key = (k, mod) => press(m, k, mod, waiting);
    const whole = (label) => {
      assert.deepEqual(shot(), panelRows(m).map((l) => l.trimEnd()), `${label}: the whole screen`);
      assert.equal(shot().at(-1), bar, `${label}: the bar`);
      assert.equal(active0(m), wantActive0(m), `${label}: the active volume's label alone reversed`);
    };
    const tops = two ? `${" ".repeat(x)}${"  A:SYSTEM".padEnd(columns(m)[1] - x)}  B:WORK` : "  A:SYSTEM    B:WORK";
    whole("start");
    assert.equal(shot()[0], tops);
    assert.equal(active0(m), `${" ".repeat(x)}  A:SYSTEM`);
    assert.equal(shot()[1].slice(x, x + 20), "> F00.TXT        128");
    const last = shot()[page].slice(x, x + 20);
    assert.match(last, /^  \S+ +\d+$/, "a file on every row to the bar");
    assert.equal(m.read(tcSym("PAGE")), page);

    // Neither Down, Space, Tab nor a scroll touches the bottom row.
    for (const [label, k, mod] of [["Down", KEY.DOWN], ["Space", KEY.SPACE], ["Tab", KEY.TAB], ["Down there", KEY.DOWN], ["Tab back", KEY.TAB], ["PgDn", KEY.DOWN, KEY.CTRL], ["Home", KEY.LEFT, KEY.CTRL]]) {
      bars = low = 0;
      key(k, mod);
      assert.deepEqual([bars, low], [0, 0], `${label} leaves the bottom row alone`);
      whole(label);
    }
    assert.match(shot()[0], /^ *  A:SYSTEM \(1\)/, "the count");

    // A note stands alone and the next key brings the bar back.
    atWork(m, () => hit(m, KEY.COPY)); // looks at the screen meanwhile
    assert.equal(shot().at(-1), `${" ".repeat(x)} Copied`, "the note alone");
    hit(m, KEY.ESC);
    whole("Escape");
    key(KEY.SPACE);
    chord(m, KEY.CTRL, [KEY.FN, KEY.MOVE[0]]); // a name asked for
    key(KEY.ESC);
    assert.equal(shot().at(-1), `${" ".repeat(x)} Cancelled`, "the note alone");
    assert.deepEqual(shot(), panelRows(m).map((l) => l.trimEnd()));
    key(KEY.UP);
    whole("the next key");
    key(KEY.ESC);

    // Every overlay, opened and left.
    for (const [label, open] of [
      ["the delete question", () => key(...KEY.DEL)],
      ["the rename prompt", () => key(...KEY.RENAME)],
      ["the picker", () => key(...KEY.DRIVE)],
      ["F9", () => key(...KEY.INFO)],
      ["Help", () => key(KEY.ONE, KEY.FN)],
      ["the command line", () => key(KEY.ENTER, KEY.CTRL)],
    ]) {
      open();
      assert.notDeepEqual(shot(), panelRows(m).map((l) => l.trimEnd()), `${label} shows`);
      key(KEY.ESC);
      key(KEY.DOWN); // a note goes
      whole(label);
    }
    for (const [label, k, last] of [["the viewer", KEY.VIEW, "Esc Back     F1 Help"], ["the editor", KEY.EDIT, ""]]) {
      key(...k);
      assert.ok(inEditor(m), label);
      assert.equal(shot().at(-1), last, `${label} has no bar`);
      key(KEY.ONE, KEY.FN);
      key(KEY.ESC);
      assert.equal(shot().at(-1), last, `${label} has none after Help`);
      key(KEY.ESC);
      key(KEY.DOWN);
      whole(label);
    }
    if (["GLCD", "VDP at 32", "VDP at 40"].includes(display)) console.log(shot().map((l) => `|${l}|`).join("\n"));
  });
}
