// LIFE.ASM, the BASIC volume's Life in Z80 assembly: TAS LIFE builds it
// on the card, each generation it shows follows Life's rules, and Q
// gives the display back with the count.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, boot, starterOn } from "./lib/fixtures.mjs";

const SOURCE = readFileSync(resolve(ROOT, "programs/LIFE.ASM"), "utf8");

test("LIFE.ASM fits the editor and 40 columns", () => {
  assert.ok(Buffer.byteLength(SOURCE) <= 24_576, "the style's 24,576-byte limit");
  assert.ok(SOURCE.split("\n").every((line) => line.length <= 40), "fits 40 columns");
  assert.ok(!SOURCE.includes("\t"), "spacing is independent of tab stops");
});

test("TAS LIFE on BASIC builds LIFE, which keeps Life's rules and gives the display back", { timeout: 900_000 }, () => {
  // The VDP's console, VDP.SVC by the card's STARTUP.CMD: with no GLCD the
  // ROM's console is not the GLCD's, so the line makes CRT the console.
  const m = boot(starterOn("BASIC"), { tms: true, matrix: true, glcd: false });
  assert.equal(m.read(m.sym("CONMOD")), 1, "CRT:, VDP.SVC's");
  const vdp = () => m.tec1g.state.display.tms9918.stateSnapshot();
  const screen = () => m.screen().map((l) => l.trimEnd());
  m.typeMatrix("tas life\r");
  m.runUntilChecked(() => m.ready() && screen().some((l) => /^LIFE\.COM written/.test(l)), 3_000_000_000, "TAS's build");

  // The shown name table: its counter, and the 32 x 24 cells, four to a
  // tile, bit 0 top left to bit 3 bottom right, in the 16 x 12 tiles
  // from row 6, column 8.
  const names = () => { const { vram, registers: r } = vdp(); return r[1] & 0x10 ? null : vram.subarray((r[2] & 15) << 10, ((r[2] & 15) << 10) + 768); };
  const shown = () => { const n = names(); const g = n && String.fromCharCode(...n).match(/GENERATION (\d+)/); return g ? Number(g[1]) : 0; };
  const field = () => { const n = names(); return Array.from({ length: 24 }, (_, y) => Array.from({ length: 32 }, (_, x) => (n[(6 + (y >> 1)) * 32 + 8 + (x >> 1)] >> ((y & 1) * 2 + (x & 1))) & 1)); };
  m.typeMatrix("life\r");
  let prev = null;
  for (let g = 1; g <= 6; g++) {
    m.runUntilChecked(() => shown() >= g, 100_000_000, `generation ${g}`, 200);
    assert.equal(shown(), g, "one generation at a time");
    const f = field();
    if (prev) {
      for (let y = 0; y < 24; y++) for (let x = 0; x < 32; x++) {
        let n = 0;
        for (let dy = -1; dy <= 1; dy++) for (let dx = -1; dx <= 1; dx++) if (dy || dx) n += prev[y + dy]?.[x + dx] ?? 0;
        assert.equal(f[y][x], n === 3 || (n === 2 && prev[y][x]) ? 1 : 0, `generation ${g}, cell ${x},${y}`);
      }
    }
    prev = f;
  }
  assert.ok(prev.flat().some((c) => c), "a live field");
  m.typeMatrix("q");
  m.runUntilChecked(() => m.ready(), 100_000_000, "Q");
  assert.ok(vdp().registers[1] & 0x10, "the console's text mode back");
  assert.ok(screen().some((l) => /^\d+ GENERATIONS$/.test(l)), "the count");
  assert.deepEqual(m.violations, []);
});
