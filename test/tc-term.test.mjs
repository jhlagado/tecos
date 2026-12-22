// Commander on the GLCD and the VDP. The same tour runs on an LCD machine
// and on a machine whose console is the GLCD or the VDP at 32, 40 or 80
// columns, whose two widest show both panels. After each key that leaves the browser's panel, the terminal
// shows its whole panel, the display's height, as panelRows computes it.
// After any other key 20 x 4 cells at its left panel's top hold the LCD's
// cells as plain characters, over the panel as last drawn or alone in the
// editor, and the terminal's cursor is the editor's when the editor shows
// one and waits in the last cell otherwise. The LCD of the terminal machine
// is never touched, and both stacks stay within their bounds with CONOUT on
// them. A command run from
// the command line leaves its output on the screen, and Commander's return
// redraws it. A Down that moves the marker costs at most the gate's
// figure on each console.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import { KEY, TC, cgram, columns, filesOf, ctrl, inEditor, launch, measure, pane, panelRows, press, queueKey, rows, shiftF4, tcCard, tcSym, edSym, textFile, type, waiting } from "./lib/tc.mjs";
const { boot } = await tecos("test/lib/fixtures.mjs");

const HIGH = Uint8Array.from([...Buffer.from("esc \x1b[2J ff \x0c\r\n", "latin1"), 0x80, 0xa5, 0xff, 0x0d, 0x0a, 0x1a]);

// The LCD machine's A: lists, in the same order, the files the fixture adds
// to the other one's after CMDR.COM: its driver's name and size and a
// STARTUP.CMD that does nothing.
const card = (extra = {}) => tcCard([
  { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "A.TXT": textFile("old\n"), ...extra } },
  {
    geometry: "G8M", label: "WORK", mount: "B", files: {
      "A.TXT": textFile("one ~ two three\nline two\n\tthree\nfour\nfive\nsix runs on well past the twentieth column\n"),
      "B.TXT": textFile("b\n"), "C.TXT": textFile("c\n"), "D.TXT": textFile("d\n"),
      "HIGH.TXT": HIGH,
    },
  },
]);

/** An LCD cell as the terminal shows it: the glyphs and arrows as characters. */
const plain = (b, text) =>
  b < 8 ? "^v*.>.*."[b] : b < 0x20 || b >= 0x80 ? "." : b === 0x7e ? (text ? "~" : ">") : b === 0x7f ? "<" : String.fromCharCode(b);

const TERMS = [
  ["the GLCD", { display: "glcd" }, (m) => m.glcdScreen(21, 8), [21, 8], ["GLCD.SVC", 1024]],
  ["the VDP at 32 columns", { tms: true, width: 32 }, (m) => m.screen(32, 24), [32, 24], ["VDP.SVC", 896]],
  ["the VDP at 40 columns", { tms: true, width: 40 }, (m) => m.screen(40, 24), [40, 24], ["VDP.SVC", 896]],
  ["the VDP at 80 columns", { tms: true, width: 80 }, (m) => m.screen(80, 24), [80, 24], ["VDP.SVC", 896]],
];

for (const [what, opts, screen, [cols, lines], [driver, size]] of TERMS) {
  test(`on ${what} each screen of the tour matches the LCD's and the LCD is left alone`, () => {
    const lcd = boot(card({ "CMDR.COM": TC.bytes, [driver]: new Uint8Array(size), "STARTUP.CMD": textFile("") }), { matrix: true });
    const term = boot(card(), { matrix: true, ...opts });
    const lcdState = () => {
      const s = term.tec1g.state.lcdCtrl;
      return JSON.stringify([Array.from(s.lcd), cgram(term), s.lcdAddr, s.lcdCursorOn, s.lcdCursorBlink]);
    };
    const lcdBefore = lcdState();
    let shown = [], panels = 0, steps = 0, sp = tcSym("STKTOP"), edSp = edSym("STACK");

    const check = (label) => {
      steps += 1;
      const cells = lcd.tec1g.state.lcdCtrl.lcd;
      const text = inEditor(lcd);
      const got = screen(term);
      if (!text && rows(lcd).map((l) => l.trimEnd()).join("\n") === panelRows(lcd).join("\n")) {
        // The LCD shows the panel: the terminal shows its whole panel.
        const want = panelRows(term);
        assert.deepEqual(got.map((l) => l.trimEnd()), [...want, ...Array(lines - want.length).fill("")], `${label}: the panel`);
        shown = got.map((l) => l.trimEnd());
        panels += 1;
      } else {
        // Four rows at the top as the LCD's, over the panel as last drawn
        // or alone in the editor.
        const want = [0, 1, 2, 3].map((r) => Array.from(cells.slice(r * 20, r * 20 + 20), (b) => plain(b, text)).join("").trimEnd());
        const x = columns(term)[0];
        assert.deepEqual(got.slice(0, 4).map((l) => l.slice(x, x + 20).trimEnd()), want, `${label}: the four rows`);
        if (text) shown = []; // the editor clears the screen
        const beside = (l) => l.slice(0, x).padEnd(x) + l.slice(x + 20).trimEnd();
        const rest = (l, r) => (r < 4 ? beside(l) : l).trimEnd();
        assert.ok(got.every((l, r) => rest(l, r) === rest(shown[r] ?? "", r)), `${label}: the rest ${JSON.stringify(got)}`);
      }
      assert.equal(lcdState(), lcdBefore, `${label}: the LCD untouched`);
      const c = lcd.lcdCursor();
      const at = [term.read(term.sym("VROW")), term.read(term.sym("VCOL"))];
      assert.deepEqual(at, c.mode === "off" ? [lines - 1, cols - 1] : [c.row, columns(term)[0] + c.col], `${label}: the cursor`);
    };
    const both = (label, f) => {
      f(lcd);
      const t = measure(term, () => f(term));
      sp = Math.min(sp, t.sp);
      edSp = Math.min(edSp, t.edSp);
      check(label);
    };
    const key = (k, mod) => (m) => press(m, k, mod, waiting);
    // Help: the terminal shows more rows than the LCD, which tc-help checks.
    const help = (label, count) => {
      for (const m of [lcd, term]) {
        key(KEY.ONE, KEY.FN)(m);
        for (let i = 0; i < count; i += 1) key(KEY.DOWN)(m);
        key(KEY.UP)(m);
      }
      assert.equal(lcdState(), lcdBefore, `${label}: the LCD untouched`);
      keys(`${label} left`, [[KEY.ESC]]);
    };
    const keys = (label, list) => list.forEach(([k, mod], i) => both(`${label} ${i}`, key(k, mod)));

    both("start", (m) => launch(m));
    keys("marks and a range", [[KEY.DOWN], [KEY.SPACE], [KEY.DOWN, KEY.SHIFT], [KEY.DOWN, KEY.SHIFT], [KEY.UP]]);
    keys("both orientations", [[KEY.TAB], [KEY.TAB], [KEY.TAB]]);
    keys("copy and its Replace question", [[KEY.COPY[0], KEY.COPY[1]], [KEY.ESC]]);
    both("the copy answered no", (m) => type(m, "n"));
    keys("rename", [[KEY.RENAME[0], KEY.RENAME[1]], [KEY.ESC]]);
    keys("the volume picker", [[KEY.DRIVE[0], KEY.DRIVE[1]], [KEY.DOWN], [KEY.ESC]]);
    help("Help", 4);
    keys("the command line", [[KEY.ENTER, KEY.CTRL]]);
    both("a command typed", (m) => type(m, "DIR"));
    keys("the command line left", [[KEY.ESC], [KEY.ENTER, KEY.CTRL]]);
    both("DIR typed again", (m) => type(m, "DIR"));
    both("DIR run and Commander back", (m) => {
      const from = m.cycles;
      press(m, KEY.ENTER, undefined, () => m.cycles - from > 2_000_000 && waiting(m));
    });
    keys("HIGH.TXT refused", [[KEY.DOWN], [KEY.DOWN], [KEY.DOWN], [KEY.DOWN], [KEY.VIEW[0], KEY.VIEW[1]]]);
    assert.match(pane(term, screen(term), 1)[lines - 1], /^ Not text/, "HIGH.TXT refused unopened, the note on the bottom row");
    keys("A.TXT", [[KEY.UP, KEY.CTRL], [KEY.EDIT[0], KEY.EDIT[1]]]);
    assert.ok(inEditor(term), "the editor");
    keys("moves", [[KEY.DOWN], [KEY.DOWN], [KEY.RIGHT], [KEY.RIGHT], [KEY.UP], [KEY.UP]]);
    for (let i = 0; i < 18; i += 1) both(`along the line ${i}`, key(KEY.RIGHT));
    both("typing", (m) => type(m, "xy"));
    keys("a selection", [[KEY.LEFT, KEY.SHIFT], [KEY.DOWN, KEY.SHIFT], [KEY.DOWN, KEY.SHIFT]]);
    help("editor Help", 10);
    both("Find", (m) => ctrl(m, "f"));
    both("the pattern", (m) => type(m, "four"));
    keys("found", [[KEY.ENTER], [KEY.ESC]]);
    keys("leaving the editor", [[KEY.ESC]]);
    both("discarded", (m) => type(m, "n"));
    assert.ok(!inEditor(term), "back in the browser");

    // The cursor on the last cell with the view moved sideways, on the last
    // row under a message, and over a selected line's "*" in that cell.
    const x = columns(term)[0];
    const at = () => [term.read(term.sym("VROW")), term.read(term.sym("VCOL")) - x];
    keys("A.TXT again", [[KEY.UP, KEY.CTRL], [KEY.EDIT[0], KEY.EDIT[1]], ...Array(5).fill([KEY.DOWN])]);
    for (let i = 0; i < 27; i += 1) both(`past the edge ${i}`, key(KEY.RIGHT));
    assert.ok(term.read(tcSym("EDLEFT")) > 0, "the view moved sideways");
    assert.deepEqual(at(), [3, 19], "the last cell of the last row");
    both("unchanged, not saved", (m) => ctrl(m, "s"));
    assert.ok((term.read(tcSym("MSG")) | (term.read(tcSym("MSG") + 1) << 8)) !== 0, "a message on the last row");
    assert.deepEqual(at(), [3, 19], "the cursor on the message's row");
    keys("a selection back to the edge", [[KEY.UP, KEY.SHIFT], [KEY.DOWN, KEY.SHIFT]]);
    assert.equal(screen(term)[3][x + 19], "*", "the selected line's mark");
    assert.deepEqual(at(), [3, 19], "the cursor on the mark");
    keys("leaving again", [[KEY.ESC], [KEY.ESC]]);
    assert.ok(!inEditor(term), "back in the browser again");
    assert.ok(steps > 60, `${steps} screens compared`);
    assert.ok(panels > 20, `${panels} of them whole panels`);
    assert.ok(sp >= tcSym("STKBASE"), `TC's stack: ${tcSym("STKTOP") - sp} of 64 bytes`);
    assert.ok(edSp >= edSym("STKLO"), `the editor's stack: ${edSym("STACK") - edSp} of 96 bytes`);
    console.log(`${what}: TC's stack ${tcSym("STKTOP") - sp} of 64, the editor's ${edSym("STACK") - edSp} of 96`);

    for (const m of [lcd, term]) press(m, KEY.QUIT, undefined, () => m.ready(), 200_000_000);
    const out = screen(term);
    assert.match(out[0] + out[1], /^B:WORK>$/, `the screen cleared for the prompt ${JSON.stringify(out)}`);
    assert.ok(out.slice(2).every((l) => l === ""), "nothing else on it");
    assert.equal(lcdState(), lcdBefore, "the terminal machine's LCD after leaving");
  });
}

// TN_ROW with no cells places the cursor. After a Down in the browser it
// waits in the terminal's last cell, and after each move in the editor it
// is on the text's cell. Without that call it stays past the last row
// drawn.
test("on the GLCD and the VDP each move puts the cursor on its cell", () => {
  for (const [what, opts, , [cols, lines]] of TERMS) {
    const m = boot(card(), { matrix: true, ...opts });
    launch(m);
    const at = (x = columns(m)[0]) => [m.read(m.sym("VROW")), m.read(m.sym("VCOL")) - x];
    press(m, KEY.DOWN, undefined, waiting);
    assert.deepEqual(at(0), [lines - 1, cols - 1], `${what}: the browser's Down`);
    press(m, KEY.TAB, undefined, waiting); // B:, A.TXT first
    press(m, KEY.EDIT[0], KEY.EDIT[1], waiting);
    assert.ok(inEditor(m), `${what}: the editor`);
    assert.deepEqual(at(), [0, 0], `${what}: the editor's start`);
    press(m, KEY.DOWN, undefined, waiting);
    assert.deepEqual(at(), [1, 0], `${what}: the editor's Down`);
    press(m, KEY.RIGHT, undefined, waiting);
    press(m, KEY.RIGHT, undefined, waiting);
    assert.deepEqual(at(), [1, 2], `${what}: the editor's Right`);
  }
});

// CMD-1: a "~" typed in a field shows as itself, stored as 7Eh, while the
// active volume's and Help's arrows still show as ">" and "<". The LCD's ROM
// has an arrow at 7Eh and shows that.
const TILDE = 0x3f; // backslash, with Fn "~"
test("a typed ~ shows as ~ in every field on the GLCD and the VDP, and the arrows stay", () => {
  for (const [what, opts, screen] of [["the LCD", {}, rows], ...TERMS]) {
    const m = boot(card(), { matrix: true, ...opts });
    const tilde = what === "the LCD" ? "→" : "~";
    const cells = () => pane(m, screen(m).slice(0, 4), 0);
    const key = (k, mod) => press(m, k, mod, waiting);
    launch(m);
    key(KEY.TAB); // B:, A.TXT first
    if (tilde === "~") assert.match(screen(m).join("\n"), />B:WORK/, `${what}: the active volume's arrow`);
    const typed = (label, row, before) => {
      key(TILDE, KEY.FN);
      assert.equal(cells()[row], `${before}${tilde}_`, `${what}: ${label}`);
    };

    key(...KEY.RENAME);
    typed("Rename", 1, cells()[1].slice(0, -1));
    assert.equal(m.read(tcSym("INP") + m.read(tcSym("INPLEN")) - 1), 0x7e, `${what}: 7Eh stored`);
    key(KEY.ESC);
    shiftF4(m);
    typed("New file", 1, cells()[1].slice(0, -1));
    key(KEY.ESC);
    key(KEY.ENTER, KEY.CTRL);
    typed("the command line", 1, cells()[1].slice(0, -1));
    key(KEY.ESC);

    key(...KEY.EDIT);
    ctrl(m, "f");
    typed("Find", 1, "");
    key(KEY.ENTER); // finds the "~" in "one ~ two"
    key(KEY.ESC);
    assert.equal(m.read(tcSym("FNDSTR") + 1), 0x7e, `${what}: the pattern holds 7Eh`);
    if (tilde === "~") {
      key(KEY.ONE, KEY.FN);
      let help = "";
      for (let i = 0; i < 12; i += 1) {
        help += pane(m, screen(m), 1).join("\n");
        key(KEY.DOWN);
      }
      assert.match(help, /\^Left\/\^Right/, `${what}: Help names the arrows`);
      key(KEY.ESC);
    }
  }
});

// The gate's figures: Tab to B:, Down, then a second Down that moves only
// the marker, timed from the key to the next wait. The LCD's is within 1 %
// of 56,217 and the GLCD keeps at least 16,000 bytes of text.
const LIMIT = { lcd: [55_655, 56_779], glcd: [0, 130_000], vdp: [0, 75_000] };

test("a Down that moves the marker costs at most the gate's limit on each console", () => {
  const figures = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G8M", label: "WORK", mount: "B", files: { "A.TXT": textFile("a\n"), "B.TXT": textFile("b\n"), "C.TXT": textFile("c\n") } },
  ]);
  for (const [what, opts, kind] of [["the LCD", {}, "lcd"], ["the GLCD", { display: "glcd" }, "glcd"], ["the VDP at 32", { tms: true, width: 32 }, "vdp"], ["the VDP at 40", { tms: true, width: 40 }, "vdp"], ["the VDP at 80", { tms: true, width: 80 }, "vdp"]]) {
    const m = boot(figures.slice(), { matrix: true, ...opts });
    launch(m);
    press(m, KEY.TAB, undefined, waiting);
    const first = measure(m, () => press(m, KEY.DOWN, undefined, waiting)).cycles;
    const { cycles } = measure(m, () => press(m, KEY.DOWN, undefined, waiting));
    const text = (m.read(6) | (m.read(7) << 8)) - tcSym("WSEND");
    console.log(`${what}: Down after Tab ${first} cycles, Down ${cycles} cycles, ${text} bytes of text`);
    const [lo, hi] = LIMIT[kind];
    assert.ok(cycles >= lo && cycles <= hi, `${what}: ${cycles} cycles`);
    if (kind === "glcd") assert.ok(text >= 16_000, `${what}: ${text} bytes of text`);
  }
});

// A text filling all but a few bytes of the room below (0006h) draws on the
// GLCD as on the LCD, and a copy larger than the room ends in the panel with
// its note on the bottom row.
test("on the GLCD a near-full text and a large copy draw as on the LCD", () => {
  const glcd = { matrix: true, display: "glcd" };
  const probe = boot(card(), glcd);
  launch(probe);
  const room = (probe.read(6) | (probe.read(7) << 8)) - tcSym("WSEND");
  const lines = Math.floor((room - 140) / 21); // 19 characters and CR LF
  const near = textFile(Array.from({ length: lines }, (_, i) => `${String(i).padStart(5, "0")} the text runs`).join("\n") + "\n");
  const big = Uint8Array.from({ length: 40 * 1024 }, (_, i) => (i * 7) & 0x7f);
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G8M", label: "WORK", mount: "B", files: { "NEAR.TXT": near, "BIG.DAT": big } },
  ]);
  const m = boot(image, glcd);
  const lcd = boot(image.slice(), { matrix: true });
  launch(m);
  launch(lcd);
  const drawn = (label) => {
    const text = inEditor(lcd);
    const cells = lcd.tec1g.state.lcdCtrl.lcd;
    const got = m.glcdScreen(21, 8);
    if (!text) {
      // The browser: the GLCD's whole panel, the LCD's own panel on it.
      assert.deepEqual(rows(lcd).map((l) => l.trimEnd()), panelRows(lcd), `${label}: the LCD's panel`);
      assert.deepEqual(got.map((l) => l.trimEnd()), panelRows(m), `${label}: the panel`);
      return;
    }
    const want = [0, 1, 2, 3].map((r) => Array.from(cells.slice(r * 20, r * 20 + 20), (b) => plain(b, text)).join("").trimEnd());
    assert.deepEqual(got.slice(0, 4).map((l) => l.slice(0, 20)), want, `${label}: the four rows`);
  };
  const both = (f) => [m, lcd].forEach(f);
  both((x) => press(x, KEY.TAB, undefined, waiting));
  both((x) => press(x, ...KEY.VIEW, waiting)); // NEAR.TXT, the first
  assert.ok(inEditor(m), `NEAR.TXT, ${near.length} bytes in ${room} of room, opens`);
  both((x) => press(x, KEY.DOWN, KEY.CTRL, waiting));
  drawn("NEAR.TXT's end");
  both((x) => press(x, KEY.ESC, undefined, waiting));
  both((x) => press(x, KEY.DOWN, undefined, waiting)); // BIG.DAT
  both((x) => {
    queueKey(x, KEY.COPY);
    x.runUntil(() => (x.pumpInput(), x.pending.length === 0 && waiting(x)), 2_000_000_000, "TC after the copy");
  });
  drawn("BIG.DAT copied");
  assert.equal(filesOf(m.sdImage, "A")["BIG.DAT"]?.length, big.length, "the copy whole");
});
