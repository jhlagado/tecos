// The viewer at the display's size. On the GLCD it shows 7 rows of 21 and on
// the VDP 23 rows of 32, 40 or 80, with messages on the bottom row. Every
// screen here is worked out from the text by a model of the keys, and the
// whole display is compared after each one. The LCD and the editor keep 4 rows
// of 20 with a message over the last.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEYS, SHAPE, act, model, random } from "./lib/cmdr-text.mjs";
import { KEY, ctrl, inEditor, launch, measure, panelRows, press, screen, tcCard, tcSym, textFile, type, waiting } from "./lib/cmdr.mjs";
import { boot } from "./lib/fixtures.mjs";

const DISPLAYS = { LCD: {}, GLCD: { display: "glcd" }, "VDP at 32": { tms: true, width: 32 }, "VDP at 40": { tms: true, width: 40 }, "VDP at 80": { tms: true, width: 80 } };
const MOVES = Object.keys(KEYS);
const word = (r) => ["ld a,(hl)", "call", "start:", "; a remark", "jr nz,.next", "\t", "\t\t", "DB 10,20", "~", "x"][Math.floor(r() * 10)];
const r0 = random(7);
const LONG = Array.from({ length: 70 }, (_, i) => `${i} ` + Array.from({ length: [0, 2, 4, 9, 24][Math.floor(r0() * 5)] }, () => word(r0)).join(" ")).join("\n");
const TEXTS = {
  "LONG.TXT": LONG + "\n",
  "EDGE.TXT": ["a".repeat(20), "b".repeat(21), "c".repeat(32), "d".repeat(40), "e".repeat(79) + "f", "g".repeat(81), "", "\t".repeat(12) + "h", "last line, no end"].join("\n"),
  "EMPTY.TXT": "",
  "SHORT.TXT": "one\n\ttwo\nthree\n",
};

for (const [display, o] of Object.entries(DISPLAYS)) {
  const shape = SHAPE[display];
  const open = (texts, k = KEY.VIEW) => {
    const files = Object.fromEntries(Object.entries(texts).map(([n, t]) => [n, textFile(t)]));
    const m = boot(tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: {} }, { geometry: "G8M", label: "WORK", mount: "B", files }]), { matrix: true, ...o });
    launch(m);
    press(m, KEY.TAB, undefined, waiting);
    if (k) press(m, ...k, waiting);
    return m;
  };
  const cursor = (m) => {
    if (display !== "LCD") return [m.read(m.sym("VROW")), m.read(m.sym("VCOL"))];
    const c = m.lcdCursor();
    return [c.row, c.col];
  };
  const agrees = (m, want, label) => {
    const got = screen(m), rows = want.screen();
    // The LCD's ROM has an arrow at 7Eh.
    assert.deepEqual(got.map((l) => l.replaceAll("→", "~")), [...rows, ...Array(got.length - rows.length).fill("")], label);
    assert.deepEqual(cursor(m), want.cursor(), `${label}: the cursor`);
  };

  test(`${display}: the viewer over 300 random keys`, () => {
    const m = open({ "LONG.TXT": TEXTS["LONG.TXT"] }), want = model(TEXTS["LONG.TXT"], shape), r = random(23);
    assert.ok(inEditor(m));
    agrees(m, want, "opened");
    const names = [...MOVES, "down", "down", "right", "pgDown", "selDown", "selDown", "end"];
    for (let i = 0; i < 300; i += 1) {
      const name = names[Math.floor(r() * names.length)];
      act(m, name);
      want.key(name);
      agrees(m, want, `${name}, key ${i}`);
    }
  });

  // The editor keeps the LCD's 4 rows of 20, at column 0, on every display.
  test(`${display}: the editor over 400 random keys and edits`, () => {
    const m = open({ "LONG.TXT": TEXTS["LONG.TXT"] }, KEY.EDIT), want = model(TEXTS["LONG.TXT"], SHAPE.LCD, "Esc Exit     F1 Help"), r = random(91);
    assert.ok(inEditor(m));
    agrees(m, want, "opened");
    const names = [...MOVES, ..."abc xyz;~", "\t", "enter", "enter", "enter", "back", "back", "back", "back", "cut", "copy", "paste", "del", "down", "end", "end", "selDown"];
    for (let i = 0; i < 400; i += 1) {
      const name = names[Math.floor(r() * names.length)];
      act(m, name);
      want.key(name);
      agrees(m, want, `${JSON.stringify(name)}, key ${i}`);
    }
  });

  test(`${display}: the edges, an empty file and one that ends in view`, () => {
    for (const name of ["EDGE.TXT", "EMPTY.TXT", "SHORT.TXT"]) {
      const m = open({ [name]: TEXTS[name] }), want = model(TEXTS[name], shape);
      agrees(m, want, `${name} opened`);
      for (const k of ["end", "end", "home", "down", "end", "down", "end", "right", "down", "end", "left", "down", "end", "fastL", "down", "end", "pgDown", "end", "selUp", "selUp", "left", "home", "home", "pgDown", "pgUp"]) {
        act(m, k);
        want.key(k);
        agrees(m, want, `${name} ${k}`);
      }
    }
  });

  test(`${display}: the end of the text leaves the last screenful showing`, () => {
    const rows = shape[1], n = (k) => Array.from({ length: k }, (_, i) => `line ${i}`).join("\n");
    const NONE = "", FIVE = "one\ntwo\nthree\nfour\nfive\n";
    // Five lines, one line more than the rows with and without an end, exactly the rows, a long file and none.
    for (const text of [FIVE, n(rows + 1), `${n(rows)}\n`, n(rows), `${n(3 * rows + 2)}\n`, NONE]) {
      const lines = text.split("\n");
      for (const keys of [["pgDown", "pgDown", "pgDown", "pgDown", "pgDown"], ["down", "pgDown", "pgDown", "pgDown", "pgDown"], ["end", "end"], Array(lines.length).fill("down")]) {
        const m = open({ "A.TXT": text }), want = model(text, shape), label = `${lines.length} lines, ${keys[0]} ${keys[1]}`;
        for (const k of keys) {
          act(m, k);
          want.key(k);
          agrees(m, want, label);
        }
        // From the text itself, apart from the model.
        const last = lines.slice(-rows), got = screen(m).slice(0, rows);
        assert.deepEqual(got, [...last, ...Array(rows - last.length).fill("")], `${label}: the last screenful`);
        assert.equal(cursor(m)[0], last.length - 1, `${label}: the cursor on the last line`);
      }
    }
  });

  test(`${display}: Find, its box and a message`, () => {
    const text = Array.from({ length: 40 }, (_, i) => `line ${i} of the text, well past the box and its columns`).join("\n") + "\nneedle\n";
    const m = open({ "A.TXT": text }), want = model(text, shape), [cols, rows] = shape;
    ctrl(m, "f");
    type(m, "need");
    let got = screen(m);
    const under = want.screen();
    assert.deepEqual(got.slice(0, 4), ["Find", "need_", "", ""], "the box, blank to the right edge");
    if (rows > 4) assert.deepEqual(got.slice(4, rows), under.slice(4, rows), "the text under it");
    press(m, KEY.ENTER, undefined, waiting);
    got = screen(m);
    if (rows > 4) {
      assert.equal(got[rows - 1], "needle", "the match on the last row, not under the message");
      assert.match(got[rows], /^Match       Esc Back$/);
    } else assert.deepEqual([got[2], got[3]], ["needle", "Match       Esc Back"]);
    press(m, KEY.ESC, undefined, waiting);
    ctrl(m, "r");
    assert.equal(screen(m).at(-1), "View only", "a message on the bottom row");
    if (rows > 4) assert.equal(screen(m)[rows - 1], "needle", "over no text");
    press(m, KEY.ESC, undefined, waiting);
    assert.ok(!inEditor(m));
    assert.ok(cols);
  });

  test(`${display}: Help over a full text and back`, () => {
    if (display === "LCD") return; // its rows: tc-help
    const text = Array.from({ length: 40 }, (_, i) => `${i} `.padEnd(100, "0123456789")).join("\n") + "\n";
    const m = open({ "A.TXT": text }), want = model(text, shape), [cols, rows] = shape;
    press(m, KEY.ONE, KEY.FN, waiting);
    const got = screen(m), at = { 40: 20, 80: 50 }[cols] ?? 0, under = want.screen();
    assert.equal(got[0].slice(at), "Up/Dn/Left/Right Go", "from the right panel's column, blank to the edge");
    for (let r = 0; r <= rows; r += 1) {
      assert.equal(got[r].slice(0, at).trimEnd(), under[r].slice(0, at).trimEnd(), `row ${r}: the text beside it`);
      assert.ok(got[r].length <= at + 20, `row ${r}: nothing to its right`);
    }
    press(m, KEY.ESC, undefined, waiting);
    agrees(m, want, "after it");
  });

  test(`${display}: the panels whole after the viewer and the editor, from each panel`, () => {
    const m = open(TEXTS, null);
    for (const side of [0, 1]) {
      press(m, KEY.TAB, undefined, waiting);
      for (const k of [KEY.VIEW, KEY.EDIT]) {
        press(m, KEY.UP, KEY.CTRL, waiting);
        if (m.read(tcSym("ACTIVE")) === 1) press(m, KEY.DOWN, undefined, waiting);
        if (m.read(tcSym("ACTIVE")) === 0) continue; // only CMDR.COM there
        press(m, ...k, waiting);
        assert.ok(inEditor(m), `side ${side}`);
        press(m, KEY.DOWN, undefined, waiting);
        press(m, KEY.ESC, undefined, waiting);
        const all = panelRows(m).map((l) => l.trimEnd());
        assert.deepEqual(screen(m), [...all, ...Array(screen(m).length - all.length).fill("")]);
      }
    }
  });

  test(`${display}: a redraw of the whole viewer`, () => {
    const text = Array.from({ length: 200 }, (_, i) => `  ld a,(ix+${i % 100})   ; field ${i}`).join("\n") + "\n";
    const m = open({ "A.TXT": text });
    const t = {}, limit = { LCD: Infinity, GLCD: 1_000_000, "VDP at 32": 320_000, "VDP at 40": 320_000, "VDP at 80": 400_000 }[display];
    for (const k of ["right", "down", "pgDown", "pgDown", "up", "selDown"]) t[k] = measure(m, () => act(m, k)).cycles;
    console.log(`TC viewer ${display}: ${Object.entries(t).map(([k, v]) => `${k} ${v}`).join(", ")}`);
    if (display === "GLCD" || display === "VDP at 40" || display === "VDP at 80") console.log(screen(m).map((l) => `|${l.padEnd(shape[0])}|`).join("\n"));
    assert.ok(t.pgDown <= limit, `${t.pgDown} cycles`);
  });
}
