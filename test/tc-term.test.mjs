// Commander on the GLCD and the VDP. The same tour runs on an LCD machine
// and on a machine whose console is the GLCD or the 40-column VDP. After each
// key the terminal's top-left 20 x 4 cells hold the LCD's cells as plain
// characters, the rest of the screen stays blank, and the terminal's cursor
// is the editor's when the editor shows one and waits in the last cell
// otherwise. The LCD of the terminal machine is never touched. Emulator
// evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import { KEY, TC, cgram, ctrl, inEditor, launch, press, tcCard, textFile, type, waiting } from "./lib/tc.mjs";
const { boot } = await tecos("test/lib/fixtures.mjs");

const HIGH = Uint8Array.from([...Buffer.from("esc \x1b[2J ff \x0c\r\n", "latin1"), 0x80, 0xa5, 0xff, 0x0d, 0x0a, 0x1a]);

// The LCD machine's A: lists, in the same order, the files the fixture adds
// to the other one's after CMDR.COM: its driver's name and size and a
// STARTUP.CMD that does nothing.
const card = (extra = {}) => tcCard([
  { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "A.TXT": textFile("old\n"), ...extra } },
  {
    geometry: "G8M", label: "WORK", mount: "B", files: {
      "A.TXT": textFile("one ~ two three\nline two\n\tthree\nfour\nfive\n"),
      "B.TXT": textFile("b\n"), "C.TXT": textFile("c\n"), "D.TXT": textFile("d\n"),
      "HIGH.TXT": HIGH,
    },
  },
]);

/** An LCD cell as the terminal shows it: the glyphs and arrows as characters. */
const plain = (b, text) =>
  b < 8 ? "^v+.>.*."[b] : b < 0x20 || b >= 0x80 ? "." : b === 0x7e ? (text ? "~" : ">") : b === 0x7f ? "<" : String.fromCharCode(b);

const TERMS = [
  ["the GLCD", { display: "glcd" }, (m) => m.glcdScreen(21, 8), [21, 8], ["GLCD.SVC", 1024]],
  ["the VDP at 40 columns", { tms: true, width: 40 }, (m) => m.screen(40, 24), [40, 24], ["VDP.SVC", 896]],
];

for (const [what, opts, screen, [cols, lines], [driver, size]] of TERMS) {
  test(`on ${what} each screen of the tour matches the LCD's and the LCD is left alone`, () => {
    const lcd = boot(card({ "CMDR.COM": TC.bytes, [driver]: new Uint8Array(size), "STARTUP.CMD": textFile("") }), { matrix: true });
    const term = boot(card(), { matrix: true, ...opts });
    const lcdText = Array.from(term.tec1g.state.lcdCtrl.lcd);
    const glyphs = cgram(term);
    let steps = 0;

    const check = (label) => {
      steps += 1;
      const cells = lcd.tec1g.state.lcdCtrl.lcd;
      const text = inEditor(lcd);
      const want = [0, 1, 2, 3].map((r) => Array.from(cells.slice(r * 20, r * 20 + 20), (b) => plain(b, text)).join("").trimEnd());
      const got = screen(term);
      assert.deepEqual(got.slice(0, 4).map((l) => l.slice(0, 20)), want, `${label}: the four rows`);
      assert.ok(got.every((l, r) => (r < 4 ? l.slice(20) : l) === ""), `${label}: nothing else drawn ${JSON.stringify(got)}`);
      const c = lcd.lcdCursor();
      const at = [term.read(term.sym("VROW")), term.read(term.sym("VCOL"))];
      assert.deepEqual(at, c.mode === "off" ? [lines - 1, cols - 1] : [c.row, c.col], `${label}: the cursor`);
    };
    const both = (label, f) => {
      f(lcd);
      f(term);
      check(label);
    };
    const key = (k, mod) => (m) => press(m, k, mod, waiting);
    const keys = (label, list) => list.forEach(([k, mod], i) => both(`${label} ${i}`, key(k, mod)));

    both("start", (m) => launch(m));
    keys("marks and a range", [[KEY.DOWN], [KEY.SPACE], [KEY.DOWN, KEY.SHIFT], [KEY.DOWN, KEY.SHIFT], [KEY.UP]]);
    keys("both orientations", [[KEY.TAB], [KEY.TAB], [KEY.TAB]]);
    keys("copy and its Replace question", [[KEY.COPY[0], KEY.COPY[1]], [KEY.ESC]]);
    both("the copy answered no", (m) => type(m, "n"));
    keys("rename", [[KEY.RENAME[0], KEY.RENAME[1]], [KEY.ESC]]);
    keys("the volume picker", [[KEY.DRIVE[0], KEY.DRIVE[1]], [KEY.DOWN], [KEY.ESC]]);
    keys("Help", [[KEY.ONE, KEY.FN], [KEY.DOWN], [KEY.DOWN], [KEY.DOWN], [KEY.DOWN], [KEY.UP], [KEY.ESC]]);
    keys("the command line", [[KEY.ENTER, KEY.CTRL]]);
    both("a command typed", (m) => type(m, "DIR"));
    keys("the command line left", [[KEY.ESC]]);
    keys("HIGH.TXT refused", [[KEY.DOWN], [KEY.DOWN], [KEY.DOWN], [KEY.DOWN], [KEY.VIEW[0], KEY.VIEW[1]]]);
    keys("A.TXT", [[KEY.UP, KEY.CTRL], [KEY.EDIT[0], KEY.EDIT[1]]]);
    assert.ok(inEditor(term), "the editor");
    keys("moves", [[KEY.DOWN], [KEY.DOWN], [KEY.RIGHT], [KEY.RIGHT], [KEY.UP], [KEY.UP]]);
    for (let i = 0; i < 18; i += 1) both(`along the line ${i}`, key(KEY.RIGHT));
    both("typing", (m) => type(m, "xy"));
    keys("a selection", [[KEY.LEFT, KEY.SHIFT], [KEY.DOWN, KEY.SHIFT], [KEY.DOWN, KEY.SHIFT]]);
    keys("editor Help", [[KEY.ONE, KEY.FN], [KEY.DOWN], [KEY.ESC]]);
    both("Find", (m) => ctrl(m, "f"));
    both("the pattern", (m) => type(m, "four"));
    keys("found", [[KEY.ENTER], [KEY.ESC]]);
    keys("leaving the editor", [[KEY.ESC]]);
    both("discarded", (m) => type(m, "n"));
    assert.ok(!inEditor(term), "back in the browser");
    assert.ok(steps > 60, `${steps} screens compared`);

    for (const m of [lcd, term]) press(m, KEY.QUIT, undefined, () => m.ready(), 200_000_000);
    const out = screen(term);
    assert.match(out[0] + out[1], /^A:SYSTEM>$/, `the screen cleared for the prompt ${JSON.stringify(out)}`);
    assert.ok(out.slice(2).every((l) => l === ""), "nothing else on it");
    assert.deepEqual(Array.from(term.tec1g.state.lcdCtrl.lcd), lcdText, "the terminal machine's LCD text");
    assert.deepEqual(cgram(term), glyphs, "the terminal machine's CGRAM");
  });
}
