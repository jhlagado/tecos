// Help. On the GLCD and the VDP it takes the full height of the panel that is
// not active, or of the one panel shown, and names the arrow keys in words. It
// scrolls only when its rows do not fit. The active panel stays as it was and
// the covered one comes back whole. In the viewer and the editor it takes the
// right panel's columns. The LCD keeps its arrows and four rows. Every row is
// written out here.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import { KEY, columns, inEditor, launch, measure, pane, panelRows, press, screen, tcCard, tcSym, textFile, waiting } from "./lib/tc.mjs";
const { boot } = await tecos("test/lib/fixtures.mjs");

const BROWSER = [
  "F1 Help    F2 Rename", "F3 View    F4 Edit", "F5 Copy    F6 Move", "F7 Volume  F8 Delete", "F9 Info    F10 Exit",
  "^/Shift+F3-F6 Name", "Tab Switch panel", "Left/Right Panel", "Space Mark", "Shift+Up/Dn Select", "A Replace all",
  "Enter Open/Run", "^Enter Command", "Esc Clear/Cancel", "^Up/^Dn Page", "^Left/^Right Ends",
];
const EDITOR = [
  "Y Save  N Discard", "Enter Split BS Erase", "Esc Exit", "^X Cut   ^V Paste", "^Y Delete line(s)",
  "Type replaces lines", "^S Save", "^R Replace",
];
const VIEWER = [
  "Up/Dn/Left/Right Go", "^Up/^Dn Page", "^Left/^Right Ends", "Shift+Left/Right 20", "Shift+Up/Dn Select",
  "^C Copy line(s)", "^F Find",
];
const LCD = (l) => l.replace(/Left/g, "←").replace(/Right/g, "→").replace(/Up/g, "↑").replace(/Dn/g, "↓");

const DISPLAYS = { LCD: {}, GLCD: { display: "glcd" }, "VDP at 32": { tms: true, width: 32 }, "VDP at 40": { tms: true, width: 40 }, "VDP at 80": { tms: true, width: 80 } };
const files = (n) => Object.fromEntries(Array.from({ length: n }, (_, i) => [`F${String(i).padStart(2, "0")}.TXT`, textFile(`one\ntwo\n${i}\n`)]));

for (const [display, o] of Object.entries(DISPLAYS)) {
  test(`${display}: Help in the browser, the viewer and the editor`, () => {
    const m = boot(tcCard([
      { geometry: "G1M", label: "SYSTEM", mount: "A", files: files(30) },
      { geometry: "G8M", label: "WORK", mount: "B", files: files(12) },
    ]), { matrix: true, ...o });
    launch(m);
    const lcd = display === "LCD", at = columns(m), two = at.length === 2;
    const height = m.read(tcSym("HEIGHT"));
    const key = (k, mod) => press(m, k, mod, waiting);
    const shot = () => screen(m).map((l) => l.trimEnd());

    /** Help over panel N with each view of ROWS, the rest of the screen REST. */
    const help = (label, n, rows, rest) => {
      const all = lcd ? rows.map(LCD) : rows;
      const want = (top) => Array.from({ length: height }, (_, r) => all[top + r] ?? "");
      const shows = (top) => {
        if (lcd) return assert.deepEqual(shot(), want(top), `${label} from row ${top}`);
        assert.deepEqual(pane(m, screen(m), n), want(top), `${label} from row ${top}`);
        const x = at[n] ?? at[0], beside = (s) => s.map((l) => (l.padEnd(x + 20).slice(0, x) + l.slice(x + 20)).trimEnd());
        assert.deepEqual(beside(shot()), beside(rest), `${label}: beside it`);
      };
      key(KEY.ONE, KEY.FN);
      shows(0);
      key(KEY.UP);
      shows(0);
      const last = Math.max(0, all.length - height);
      for (let i = 1; i <= last; i += 1) {
        key(KEY.DOWN);
        shows(i);
      }
      key(KEY.DOWN);
      shows(last);
      if (last) {
        key(KEY.UP);
        shows(last - 1);
      }
      key(KEY.ONE, KEY.FN);
    };

    for (const active of two ? [0, 1] : [0]) {
      if (active) key(KEY.TAB);
      key(KEY.DOWN);
      key(KEY.SPACE);
      const was = shot();
      help(`panel ${active} active`, two ? 1 - active : 0, BROWSER, was);
      assert.deepEqual(shot(), was, "the panels whole");
      if (!lcd) assert.deepEqual(shot(), panelRows(m).map((l) => l.trimEnd()));
      key(KEY.DOWN);
      assert.deepEqual(shot(), panelRows(m).map((l) => l.trimEnd()), "and a Down after it");
    }
    for (const [label, k, rows] of [["the viewer", KEY.VIEW, VIEWER], ["the editor", KEY.EDIT, [...EDITOR, ...VIEWER]]]) {
      key(k[0], k[1]);
      assert.ok(inEditor(m), label);
      const was = shot();
      help(label, 1, rows, was);
      assert.deepEqual(shot(), was, `${label}'s text whole and nothing else`);
      assert.ok(inEditor(m), label);
      key(KEY.ESC);
      assert.deepEqual(shot(), panelRows(m).map((l) => l.trimEnd()), "the panels after it");
    }
    const t = measure(m, () => key(KEY.ONE, KEY.FN));
    console.log(`TC help ${display}: opened in ${t.cycles} cycles`);
    if (["GLCD", "VDP at 40"].includes(display)) console.log(shot().map((l) => `|${l}|`).join("\n"));
  });
}
