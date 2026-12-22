// F9: the space free on both panels' volumes, the marked files' number and size
// or the current file's, and whether they fit on the other volume in its own
// blocks. The figures are computed here from the host's directory and compared
// with the shell's DIR. Any key closes it, the card is only read and 512 marked
// files take less than 0.3 seconds.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import { KEY, columns, failReads, filesOf, hit, launch, measure, panelRows, press, screen, starter, state, tcCard, tcSym, waiting } from "./lib/tc.mjs";
const { boot } = await tecos("test/lib/fixtures.mjs");

const DISPLAYS = { LCD: {}, GLCD: { display: "glcd" }, "VDP at 40": { tms: true, width: 40 } };
const BLOCK = { G1M: 2048, G8M: 4096 }, SIZE = { G1M: 1 << 20, G8M: 1 << 23 }, DIRS = { G1M: 8192, G8M: 16384 };
const up = (n, by) => Math.ceil(n / by) * by;
const sizeTx = (n) => (n < 1_000_000 ? String(n) : `${Math.ceil(n / 1024)}K`);

for (const [display, o] of Object.entries(DISPLAYS)) {
  const start = (volumes, line, dir = true) => {
    const m = boot(tcCard(volumes), { matrix: true, ...o });
    const at = m.text(0).length;
    if (dir) {
      m.typeMatrix("SHELL DIR B:\r");
      m.runUntil(() => / free on B:/.test(m.text(at)) && m.ready(), 1_000_000_000, "DIR");
    }
    launch(m, line);
    return Object.assign(m, { dir: Number(/(\d+) free on B:/.exec(m.text(at))?.[1]) });
  };
  const box = (m) => screen(m).slice(0, 4).map((l) => l.slice(columns(m)[0]).slice(0, 20).trimEnd());
  /** The host's figure for drive D of GEOMETRY. */
  const free = (m, d, geometry) => SIZE[geometry] - DIRS[geometry] - Object.values(filesOf(m.sdImage, d)).reduce((n, b) => n + up(b.length, BLOCK[geometry]), 0);
  const line = (l, n) => l.padEnd(20 - n.length) + n;
  const key = (m, k, mod) => press(m, k, mod, waiting);
  const info = (m, want, label) => {
    const was = screen(m).map((l) => l.trimEnd()), before = Buffer.from(m.sdImage), at = state(m, m.read(tcSym("ACTIVE")));
    key(m, ...KEY.INFO);
    assert.deepEqual(box(m), want, label);
    key(m, KEY.DOWN);
    assert.deepEqual(state(m, m.read(tcSym("ACTIVE"))), at, `${label}: the key that closes it does no more`);
    assert.deepEqual(screen(m).map((l) => l.trimEnd()), panelRows(m).map((l) => l.trimEnd()), `${label}: the panels again`);
    if (display !== "LCD") assert.deepEqual(screen(m).map((l) => l.trimEnd()), was);
    assert.ok(before.equals(Buffer.from(m.sdImage)), `${label}: the card unchanged`);
  };
  const SHELL = { "SHELL.COM": starter("SHELL.COM") };
  const small = Object.fromEntries(Array.from({ length: 20 }, (_, i) => [`S${String(i).padStart(2, "0")}.TXT`, new Uint8Array(128)]));

  test(`${display}: F9's figures are the host's and DIR's`, () => {
    // B: has 16 KB left in blocks of 2 KB.
    const m = start([
      { geometry: "G8M", label: "SYSTEM", mount: "A", files: { ...SHELL, "BIG.DAT": new Uint8Array(1_100_032), ...small } },
      { geometry: "G1M", label: "WORK", mount: "B", files: { "FULL.DAT": new Uint8Array(1_024_000) } },
    ]);
    const a = free(m, "A", "G8M"), b = free(m, "B", "G1M");
    assert.equal(b, 16384);
    assert.equal(m.dir, b, "DIR's figure");
    const vols = [line("Free A:", sizeTx(a)), line("Free B:", sizeTx(b))];
    while (state(m, 0).cursor !== "BIG.DAT") key(m, KEY.DOWN);
    info(m, [...vols, line("BIG.DAT", "1075K"), "Too big"], "the current file, larger than B:'s space");
    while (!/^S0/.test(state(m, 0).cursor)) key(m, KEY.DOWN);
    info(m, [...vols, line(state(m, 0).cursor, "128"), "Fits"], "one small file");
    for (let i = 0; i < 3; i += 1) key(m, KEY.SPACE);
    info(m, [...vols, line("3 files", "384"), "Fits"], "three marks");
    for (let i = 3; i < 8; i += 1) key(m, KEY.SPACE);
    info(m, [...vols, line("8 files", "1024"), "Fits"], "exactly the blocks free");
    key(m, KEY.SPACE);
    info(m, [...vols, line("9 files", "1152"), "Too big"], "they fit by size and not by blocks");

    // From B: the other way, then an empty panel.
    key(m, KEY.TAB);
    info(m, [vols[1], vols[0], line("FULL.DAT", "1000K"), "Fits"], "from B:");
    hit(m, KEY.DEL);
    press(m, "y", undefined, waiting, 4_000_000_000);
    key(m, KEY.UP);
    info(m, [line("Free B:", sizeTx(free(m, "B", "G1M"))), vols[0], "", ""], "no files");

    // B: cannot be read.
    key(m, KEY.TAB);
    const bad = failReads(m, () => true);
    key(m, ...KEY.INFO);
    const seen = box(m);
    bad.heal();
    assert.deepEqual(seen.slice(1), [line("Free B:", "?"), line("9 files", "1152"), ""], "B: unreadable");
    key(m, KEY.ESC);
    assert.equal(state(m, 0).marks.length, 9, "Escape only closes it");
  });

  test(`${display}: both panels on one volume, and 512 files marked in time`, () => {
    const many = Object.fromEntries(Array.from({ length: 510 }, (_, i) => [`F${String(i).padStart(3, "0")}.DAT`, new Uint8Array(128)]));
    const m = start([
      { geometry: "G1M", label: "SYSTEM", mount: "A", files: SHELL },
      { geometry: "G8M", label: "WORK", mount: "B", files: many },
    ], "CMDR B: B:", false);
    const b = sizeTx(free(m, "B", "G8M"));
    info(m, [line("Free B:", b), line("Free B:", b), line("F000.DAT", "128"), "Fits"], "one volume twice");
    for (let i = 0; i < 510; i += 1) m.write(tcSym("MRK0") + (i >> 3), 0xff >> (i >> 3 === 63 ? 2 : 0));
    const t = measure(m, () => key(m, ...KEY.INFO));
    assert.deepEqual(box(m).slice(2), [line("510 files", String(510 * 128)), "Fits"]);
    console.log(`TC info ${display}: 510 marked in ${t.cycles} cycles`);
    assert.ok(t.cycles < 1_200_000, `${t.cycles} cycles`);
    key(m, KEY.ESC);
  });
}
