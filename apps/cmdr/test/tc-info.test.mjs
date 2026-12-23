// F9: the space free on both panels' volumes, the marked files' number and size
// or the current file's, and whether they fit on the other volume in its own
// blocks. The figures are computed here from the host's directory and compared
// with the shell's DIR. Any key closes it, the card is only read and 512 marked
// files open in the time accepted for each display, up to 0.43 seconds. A card
// read that fails while F9 logs a drive in leaves nothing behind that a later
// copy could overwrite files by.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import { KEY, columns, failReads, filesOf, hit, launch, measure, panelRows, press, screen, starter, state, tcCard, tcSym, waiting } from "./lib/tc.mjs";
const { boot, volume } = await tecos("test/lib/fixtures.mjs");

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

  const data = (seed, n) => Uint8Array.from({ length: n }, (_, i) => (seed * 37 + i * 7 + (i >> 7)) & 0xff);
  const six = (l, seed) => Object.fromEntries([1, 2, 3, 4, 5, 6].map((i) => [`${l}${i}.DAT`, data(seed + i, 4096)]));
  const NEW = data(99, 12288);
  /** F9 with its Nth card read failing once, then closed. */
  const fault = (m, n, want) => {
    const bad = failReads(m, (i) => i === n);
    key(m, ...KEY.INFO);
    bad.heal();
    assert.equal(bad.failed, 1, "one read failed");
    assert.ok(box(m).includes(want), `${want} in ${box(m)}`);
    key(m, KEY.ESC);
  };
  /** Copy NEW.DAT from the active panel, with every file of drive D that was there before the same after it. */
  const copyNew = (m, d) => {
    const old = filesOf(m.sdImage, d);
    while (state(m, m.read(tcSym("ACTIVE"))).cursor !== "NEW.DAT") key(m, KEY.DOWN);
    hit(m, KEY.COPY);
    assert.ok(screen(m).some((l) => l.includes("Copied")), "copied");
    const now = filesOf(m.sdImage, d);
    for (const [name, b] of Object.entries(old)) assert.ok(b.equals(now[name]), `${d}:${name} as it was`);
    assert.ok(now["NEW.DAT"].equals(NEW), "the copy");
  };

  // One panel leaves the other drive unread until F9 asks for its space.
  if (display !== "VDP at 40") {
    test(`${display}: a read that fails as F9 logs the other drive in, then a copy to it`, () => {
      const m = start([
        { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "NEW.DAT": NEW } },
        { geometry: "G8M", label: "WORK", mount: "B", files: six("OLD", 1) },
      ], undefined, false);
      fault(m, 2, line("Free B:", "?"));
      copyNew(m, "B");
    });
  }

  test(`${display}: a read that fails as F9 logs the active drive in, then a copy to it`, () => {
    const m = start([
      { geometry: "G1M", label: "SYSTEM", mount: "A", files: six("OLD", 1) },
      { geometry: "G8M", label: "WORK", mount: "B", files: { "NEW.DAT": NEW } },
    ], undefined, false);
    // A copy that cannot read its source leaves A: to be logged in again.
    while (state(m, 0).cursor !== "OLD1.DAT") key(m, KEY.DOWN);
    const logged = () => m.read(m.sym("LOGINV")) & 1;
    assert.ok(logged());
    for (let n = 1; n < 20 && logged(); n += 1) {
      const bad = failReads(m, (i) => i === n);
      hit(m, KEY.COPY);
      bad.heal();
    }
    assert.ok(!logged(), "A: not logged in");
    fault(m, 1, line("Free A:", "?"));
    key(m, KEY.TAB);
    copyNew(m, "A");
  });

  test(`${display}: a sparse file whose last block ends at 65,536 records is too big`, () => {
    const image = tcCard([
      { geometry: "G8M", label: "SYSTEM", mount: "A", files: { "SPARSE.DAT": new Uint8Array(128) } },
      { geometry: "G8M", label: "WORK", mount: "B", files: {} },
    ]);
    // One entry, for the last extent, with record 65,530 its last.
    const v = volume(image, "A"), [e] = v.find("SPARSE.DAT").entries, raw = v.entry(e.index);
    [raw[12], raw[14], raw[15]] = [31, 15, 122];
    const m = boot(image, { matrix: true, ...o });
    launch(m);
    while (state(m, 0).cursor !== "SPARSE.DAT") key(m, KEY.DOWN);
    key(m, ...KEY.INFO);
    assert.deepEqual(box(m).slice(1), [line("Free B:", sizeTx(SIZE.G8M - DIRS.G8M)), line("SPARSE.DAT", "8192K"), "Too big"]);
    key(m, KEY.ESC);
  });

  test(`${display}: a file with no records fits, alone and with another`, () => {
    const m = start([
      { geometry: "G8M", label: "SYSTEM", mount: "A", files: { "EMPTY.DAT": new Uint8Array(0), "ONE.DAT": new Uint8Array(128) } },
      { geometry: "G8M", label: "WORK", mount: "B", files: {} },
    ], undefined, false);
    const b = line("Free B:", sizeTx(SIZE.G8M - DIRS.G8M));
    const at = (name) => {
      while (state(m, 0).cursor !== name) key(m, KEY.DOWN);
    };
    at("EMPTY.DAT");
    key(m, ...KEY.INFO);
    assert.deepEqual(box(m).slice(1), [b, line("EMPTY.DAT", "0"), "Fits"]);
    key(m, KEY.ESC);
    key(m, KEY.SPACE);
    at("ONE.DAT");
    key(m, KEY.SPACE);
    key(m, ...KEY.INFO);
    assert.deepEqual(box(m).slice(1), [b, line("2 files", "128"), "Fits"]);
    key(m, KEY.ESC);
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
    const limit = { LCD: 1_292_000, GLCD: 1_724_000, "VDP at 40": 1_298_000 }[display];
    assert.ok(t.cycles < limit, `${t.cycles} cycles, less than ${limit}`);
    key(m, KEY.ESC);
  });
}
