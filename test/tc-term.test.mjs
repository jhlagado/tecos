// Commander on the GLCD and the VDP. The same tour runs on an LCD machine
// and on a machine whose console is the GLCD or the VDP at 32, 40 or 80
// columns. After each
// key the terminal's top-left 20 x 4 cells hold the LCD's cells as plain
// characters, the rest of the screen stays blank, and the terminal's cursor
// is the editor's when the editor shows one and waits in the last cell
// otherwise. The LCD of the terminal machine is never touched, and both
// stacks stay within their bounds with CONOUT on them. A command run from
// the command line leaves its output on the screen, and Commander's return
// redraws it. A Down that moves the marker costs what the shadow's gate
// allows.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import { KEY, TC, cgram, filesOf, ctrl, inEditor, launch, measure, press, queueKey, tcCard, tcSym, edSym, textFile, type, waiting } from "./lib/tc.mjs";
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
    let steps = 0, sp = tcSym("STKTOP"), edSp = edSym("STACK");

    const check = (label) => {
      steps += 1;
      const cells = lcd.tec1g.state.lcdCtrl.lcd;
      const text = inEditor(lcd);
      const want = [0, 1, 2, 3].map((r) => Array.from(cells.slice(r * 20, r * 20 + 20), (b) => plain(b, text)).join("").trimEnd());
      const got = screen(term);
      assert.deepEqual(got.slice(0, 4).map((l) => l.slice(0, 20)), want, `${label}: the four rows`);
      assert.ok(got.every((l, r) => (r < 4 ? l.slice(20) : l) === ""), `${label}: nothing else drawn ${JSON.stringify(got)}`);
      assert.equal(lcdState(), lcdBefore, `${label}: the LCD untouched`);
      const c = lcd.lcdCursor();
      const at = [term.read(term.sym("VROW")), term.read(term.sym("VCOL"))];
      assert.deepEqual(at, c.mode === "off" ? [lines - 1, cols - 1] : [c.row, c.col], `${label}: the cursor`);
    };
    const both = (label, f) => {
      f(lcd);
      const t = measure(term, () => f(term));
      sp = Math.min(sp, t.sp);
      edSp = Math.min(edSp, t.edSp);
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
    keys("the command line left", [[KEY.ESC], [KEY.ENTER, KEY.CTRL]]);
    both("DIR typed again", (m) => type(m, "DIR"));
    both("DIR run and Commander back", (m) => {
      const from = m.cycles;
      press(m, KEY.ENTER, undefined, () => m.cycles - from > 2_000_000 && waiting(m));
    });
    keys("HIGH.TXT refused", [[KEY.DOWN], [KEY.DOWN], [KEY.DOWN], [KEY.DOWN], [KEY.VIEW[0], KEY.VIEW[1]]]);
    assert.match(screen(term)[3], /^ Not text/, "HIGH.TXT refused unopened");
    keys("A.TXT", [[KEY.UP, KEY.CTRL], [KEY.EDIT[0], KEY.EDIT[1]]]);
    assert.ok(inEditor(term), "the editor");
    keys("moves", [[KEY.DOWN], [KEY.DOWN], [KEY.RIGHT], [KEY.RIGHT], [KEY.UP], [KEY.UP]]);
    for (let i = 0; i < 18; i += 1) both(`along the line ${i}`, key(KEY.RIGHT));
    both("typing", (m) => type(m, "xy"));
    keys("a selection", [[KEY.LEFT, KEY.SHIFT], [KEY.DOWN, KEY.SHIFT], [KEY.DOWN, KEY.SHIFT]]);
    keys("editor Help", [[KEY.ONE, KEY.FN], ...Array(10).fill([KEY.DOWN]), [KEY.ESC]]);
    both("Find", (m) => ctrl(m, "f"));
    both("the pattern", (m) => type(m, "four"));
    keys("found", [[KEY.ENTER], [KEY.ESC]]);
    keys("leaving the editor", [[KEY.ESC]]);
    both("discarded", (m) => type(m, "n"));
    assert.ok(!inEditor(term), "back in the browser");
    assert.ok(steps > 60, `${steps} screens compared`);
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

// The gate's figures: Tab to B:, Down, then a second Down that moves only
// the marker, timed from the key to the next wait.
const LIMIT = { lcd: [55_642, 56_766], glcd: [0, 250_000], vdp: [0, 130_000] };

test("a Down that moves the marker costs at most the shadow's limit on each console", () => {
  const figures = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G8M", label: "WORK", mount: "B", files: { "A.TXT": textFile("a\n"), "B.TXT": textFile("b\n"), "C.TXT": textFile("c\n") } },
  ]);
  for (const [what, opts, kind] of [["the LCD", {}, "lcd"], ["the GLCD", { display: "glcd" }, "glcd"], ["the VDP at 32", { tms: true, width: 32 }, "vdp"], ["the VDP at 40", { tms: true, width: 40 }, "vdp"], ["the VDP at 80", { tms: true, width: 80 }, "vdp"]]) {
    const m = boot(figures.slice(), { matrix: true, ...opts });
    launch(m);
    press(m, KEY.TAB, undefined, waiting);
    press(m, KEY.DOWN, undefined, waiting);
    const { cycles } = measure(m, () => press(m, KEY.DOWN, undefined, waiting));
    const top = m.read(tcSym("MEMTOP")) | (m.read(tcSym("MEMTOP") + 1) << 8);
    console.log(`${what}: Down ${cycles} cycles, ${top - tcSym("WSEND")} bytes of text`);
    const [lo, hi] = LIMIT[kind];
    assert.ok(cycles >= lo && cycles <= hi, `${what}: ${cycles} cycles`);
  }
});

// The shadow sits above the text and a copy's records: a text filling all
// but a few bytes of the room, and a copy larger than the room, leave its
// 80 bytes as the screen shows them.
test("on the GLCD a near-full text and a large copy stop below the shadow", () => {
  const glcd = { matrix: true, display: "glcd" };
  const probe = boot(card(), glcd);
  launch(probe);
  const memTop = () => probe.read(tcSym("MEMTOP")) | (probe.read(tcSym("MEMTOP") + 1) << 8);
  const room = memTop() - tcSym("WSEND");
  const lines = Math.floor((room - 140) / 21); // 19 characters and CR LF
  const near = textFile(Array.from({ length: lines }, (_, i) => `${String(i).padStart(5, "0")} the text runs`).join("\n") + "\n");
  const big = Uint8Array.from({ length: 40 * 1024 }, (_, i) => (i * 7) & 0x7f);
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G8M", label: "WORK", mount: "B", files: { "NEAR.TXT": near, "BIG.DAT": big } },
  ]);
  const m = boot(image, glcd);
  launch(m);
  const top = m.read(tcSym("MEMTOP")) | (m.read(tcSym("MEMTOP") + 1) << 8);
  const shadowed = (label) => {
    const shadow = Array.from({ length: 4 }, (_, r) => Buffer.from(Array.from({ length: 20 }, (_, c) => m.read(top + r * 20 + c))).toString("latin1").trimEnd());
    assert.deepEqual(m.glcdScreen(21, 8).slice(0, 4).map((l) => l.slice(0, 20)), shadow, `${label}: the shadow holds the screen`);
  };
  press(m, KEY.TAB, undefined, waiting);
  press(m, ...KEY.VIEW, waiting); // NEAR.TXT, the first
  assert.ok(inEditor(m), `NEAR.TXT, ${near.length} bytes in ${room} of room, opens`);
  press(m, KEY.DOWN, KEY.CTRL, waiting);
  shadowed("NEAR.TXT's end");
  press(m, KEY.ESC, undefined, waiting);
  press(m, KEY.DOWN, undefined, waiting); // BIG.DAT
  queueKey(m, KEY.COPY);
  m.runUntil(() => (m.pumpInput(), m.pending.length === 0 && waiting(m)), 2_000_000_000, "TC after the copy");
  shadowed("BIG.DAT copied");
  assert.equal(filesOf(m.sdImage, "A")["BIG.DAT"]?.length, big.length, "the copy whole");
});

