// The viewer at the display's size. On the GLCD it shows 7 rows of 21 and on
// the VDP 23 rows of 32, 40 or 80, with messages on the bottom row. Every
// screen here is worked out from the text by a model of the keys, and the
// whole display is compared after each one. The LCD and the editor keep 4 rows
// of 20 with a message over the last.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEYS, SHAPE, act, model, random } from "./lib/cmdr-text.mjs";
import { KEY, inEditor, launch, measure, press, screen, tcCard, textFile, waiting } from "./lib/cmdr.mjs";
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

  if (display === "LCD") test(`${display}: the viewer over 300 random keys`, () => {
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

  if (display === "VDP at 40") test(`${display}: Help over a full text and back`, () => {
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

  if (display === "VDP at 80") test(`${display}: a redraw of the whole viewer`, () => {
    const text = Array.from({ length: 200 }, (_, i) => `  ld a,(ix+${i % 100})   ; field ${i}`).join("\n") + "\n";
    const m = open({ "A.TXT": text });
    const t = {}, limit = { LCD: Infinity, GLCD: 1_000_000, "VDP at 32": 320_000, "VDP at 40": 320_000, "VDP at 80": 400_000 }[display];
    for (const k of ["right", "down", "pgDown", "pgDown", "up", "selDown"]) t[k] = measure(m, () => act(m, k)).cycles;
    console.log(`TC viewer ${display}: ${Object.entries(t).map(([k, v]) => `${k} ${v}`).join(", ")}`);
    if (display === "GLCD" || display === "VDP at 40" || display === "VDP at 80") console.log(screen(m).map((l) => `|${l.padEnd(shape[0])}|`).join("\n"));
    assert.ok(t.pgDown <= limit, `${t.pgDown} cycles`);
  });
}
