import { tecos } from "../tools/platform.mjs";
// KG-TC3B: Commander's range marks and volume picker. CMDR.COM, built by
// TAS, on the ROM's LCD console with the matrix keyboard and cards of four
// drives and more volumes than drives. D lists every volume with its drive,
// moves without reading the card and leaves both panels as they were on
// Escape. Enter shows a mounted volume from its drive, puts another on a free
// drive, or asks before replacing a drive other than A:, TC's own or the other
// panel's. A refused mount, a failed descriptor read and a volume left out of
// the list (KE-482) leave every mapping and both panels as they were. Shift
// with Up or Down marks a range from an anchor and retracts it without
// touching other marks, and Escape clears the marks. Nothing is written to
// the card. Emulator evidence: hardware remains separate. Each test prints
// its measured costs as a "TC cost" line.

import { test } from "node:test";
import assert from "node:assert/strict";
const { createContainer } = await tecos("tools/lib/container.mjs");
const { volume } = await tecos("test/lib/fixtures.mjs");
import { KEY, TC, enter as enterTC, settle, bytes, inEditor, launch, measure, press, quit, repeat, rows, tcMachine, tcSym, textFile, type, waiting } from "./lib/tc.mjs";

const F7 = KEY.DRIVE;
const row = (mark, name, size) => `${mark}${name.padEnd(12)} ${String(size).padStart(6)}`;
const blank = " ".repeat(20);
const cost = (what, t) => console.log(`TC cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: (tcSym("STKTOP") - t.sp) })}`);

/** A picker row: the pointer, the drive or blanks, the label and a tag. */
const pick = (ptr, drive, label, tag = "") => `${ptr}${drive ? `${drive}:` : "  "}${label.padEnd(11)} ${tag.padEnd(5)}`;

/** A card of VOLUMES ({ geometry, label, mount, files }) asking for DRIVES drives, CMDR.COM on volume TCON. */
function card(volumes, { drives = 4, tcOn = "A" } = {}) {
  const image = createContainer(volumes.map(({ files, ...v }) => v), { drives });
  for (const v of volumes) {
    const disk = volume(image, v.label);
    for (const [name, data] of Object.entries(v.files ?? {})) disk.write(name, data);
  }
  volume(image, tcOn).write("CMDR.COM", TC.bytes);
  return image;
}

const name = (i) => `F${String(i).padStart(2, "0")}.DAT`;
const files = (n, size = 128) => Object.fromEntries(Array.from({ length: n }, (_, i) => [name(i), bytes(size)]));
const work = (i, mark = " ") => row(mark, name(i), 128);

const SYSTEM = { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "ABC.TXT": bytes(128), "DEF.TXT": bytes(256) } };
const WORK = { geometry: "G8M", label: "WORK", mount: "B", files: files(30) };
const GAMES = { geometry: "G1M", label: "GAMES", mount: "C", files: { "SNAKE.COM": bytes(384) } };
const LONG = { geometry: "G1M", label: "ABCDEFGHIJK", files: { "LONG.TXT": bytes(512) } };
const EMPTY = { geometry: "G1M", label: "EMPTY" };
const RO = { geometry: "G1M", label: "LOCKED", readOnly: true, files: { "KEEP.TXT": bytes(128) } };

/** The ROM's volume index + 1 on each drive A: to D:, 0 for none. */
const mapping = (m) => [0, 1, 2, 3].map((d) => m.read(m.sym("DRVIDX") + d));

/** Panel N's marked files, from its 64-byte map. */
function marks(m, n) {
  const at = tcSym(n ? "MRK1" : "MRK0"), out = [];
  for (let i = 0; i < 512; i += 1) if (m.read(at + (i >> 3)) & (1 << (i & 7))) out.push(i);
  return out;
}

/** Panel N: drive, volume index, count, cursor and top row. */
function panel(m, n) {
  const base = tcSym(n ? "PAN1" : "PAN0");
  const w = (o) => m.read(base + o) | (m.read(base + o + 1) << 8);
  return { drive: m.read(base + tcSym("PDRV")), index: m.read(base + tcSym("PIDX")), count: w(tcSym("PCNT")), cursor: w(tcSym("PCUR")), top: w(tcSym("PTOP")) };
}

const f7 = (m) => press(m, F7);
const enter = (m) => press(m, KEY.ENTER);
const esc = (m) => press(m, KEY.ESC);

/** Every SD write M makes from here on. */
function writes(m) {
  const at = m.sym("SDWRITE");
  const t = { n: 0 };
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === at) t.n += 1;
    return step();
  };
  return t;
}

test("D lists every volume with its drive and tag, moves without the card, Escape keeps both panels and Enter shows a mounted volume from its drive", () => {
  const m = tcMachine(card([SYSTEM, WORK, GAMES, LONG, EMPTY, RO]));
  const w = writes(m);
  launch(m);
  press(m, KEY.SPACE); // ABC.TXT marked on A:
  press(m, KEY.TAB);
  press(m, KEY.SPACE);
  press(m, KEY.SPACE); // F00 and F01 marked on B:
  const before = rows(m), map = mapping(m);
  assert.deepEqual(map, [1, 2, 3, 0]);
  const open = measure(m, () => f7(m));
  cost("D open, 6 volumes", open);
  assert.deepEqual(rows(m), [
    pick("→", "B", "WORK", "this"),
    pick(" ", "C", "GAMES"),
    pick(" ", "", "ABCDEFGHIJK"),
    pick(" ", "", "EMPTY"),
  ], "the cursor on this panel's volume, unmounted ones with no drive");
  const down = measure(m, () => press(m, KEY.DOWN, KEY.CTRL));
  cost("picker page", down);
  assert.equal(down.reads, 0, "a cached move");
  assert.deepEqual(Object.keys(down.bdos), ["6"]);
  assert.deepEqual(rows(m), [pick(" ", "C", "GAMES"), pick(" ", "", "ABCDEFGHIJK"), pick(" ", "", "EMPTY"), pick("→", "", "LOCKED", "r/o")], "Fn with Down: the last page");
  press(m, KEY.LEFT, KEY.CTRL); // Home
  assert.deepEqual(rows(m), [pick("→", "A", "SYSTEM", "other"), pick(" ", "B", "WORK", "this"), pick(" ", "C", "GAMES"), pick(" ", "", "ABCDEFGHIJK")]);
  press(m, KEY.RIGHT, KEY.CTRL); // End
  assert.deepEqual(rows(m), [pick(" ", "C", "GAMES"), pick(" ", "", "ABCDEFGHIJK"), pick(" ", "", "EMPTY"), pick("→", "", "LOCKED", "r/o")]);
  const back = measure(m, () => esc(m));
  assert.equal(back.reads, 0);
  assert.deepEqual(rows(m), [work(0, "+"), work(1, "+"), work(2, ">"), work(3)], "Escape: B: as it was, marks kept");
  assert.deepEqual(marks(m, 1), [0, 1]);
  f7(m);
  press(m, KEY.DOWN); // GAMES on C:
  const show = measure(m, () => enter(m));
  cost("Enter on a mounted volume (C:, 1 file)", show);
  assert.deepEqual(rows(m), [row(">", "SNAKE.COM", 384), blank, blank, " A:SYSTEM   →C:GAMES"]);
  assert.deepEqual(mapping(m), map, "no mapping changed");
  assert.deepEqual(panel(m, 1), { drive: 2, index: 2, count: 1, cursor: 0, top: 0 });
  press(m, KEY.TAB);
  assert.deepEqual(marks(m, 0), [0], "A:'s mark kept");
  assert.deepEqual(rows(m).slice(0, 2), [row("+", "ABC.TXT", 128), row(">", "DEF.TXT", 256)]);
  f7(m);
  assert.deepEqual(rows(m), [pick("→", "A", "SYSTEM", "this"), pick(" ", "B", "WORK"), pick(" ", "C", "GAMES", "other"), pick(" ", "", "ABCDEFGHIJK")], "B: no longer on a panel");
  enter(m); // its own volume: nothing changes
  assert.deepEqual(marks(m, 0), [0]);
  assert.deepEqual(rows(m).slice(0, 2), [row("+", "ABC.TXT", 128), row(">", "DEF.TXT", 256)], "and the cursor");
  quit(m);
  assert.equal(w.n, 0, "nothing written");
  assert.deepEqual(m.violations, []);
});

test("an unmounted volume goes on the first free drive, and two long labels take two orientation rows", () => {
  const m = tcMachine(card([SYSTEM, WORK, GAMES, LONG, EMPTY, RO]));
  const w = writes(m);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.SPACE);
  f7(m);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN); // ABCDEFGHIJK, on no drive
  const put = measure(m, () => enter(m));
  cost("Enter on an unmounted volume: mount on D: and its first scan", put);
  assert.deepEqual(mapping(m), [1, 2, 3, 4], "on D:, the free drive");
  assert.deepEqual(rows(m), [row(">", "LONG.TXT", 512), blank, " A:SYSTEM" + " ".repeat(11), "      →D:ABCDEFGHIJK"]);
  assert.deepEqual(panel(m, 1), { drive: 3, index: 3, count: 1, cursor: 0, top: 0 });
  assert.deepEqual(marks(m, 1), [], "no mark carried to the new volume");
  f7(m);
  assert.deepEqual(rows(m).slice(0, 2), [pick(" ", "C", "GAMES"), pick("→", "D", "ABCDEFGHIJK", "this")]);
  esc(m);
  press(m, KEY.TAB);
  assert.deepEqual(rows(m), [row(">", "ABC.TXT", 128), row(" ", "DEF.TXT", 256), "→A:SYSTEM" + " ".repeat(11), "       D:ABCDEFGHIJK"]);
  quit(m);
  assert.equal(w.n, 0, "a mount onto a free drive writes nothing");
});

const NEW = { geometry: "G1M", label: "NEWVOL", files: { "NEW.TXT": bytes(256) } };
const TOOLS = { geometry: "G1M", label: "TOOLS", mount: "D", files: { "T.COM": bytes(128) } };

test("with every drive taken TC asks before replacing this panel's drive: Escape keeps everything, Enter replaces it, and A: and the other panel's are never offered", () => {
  const m = tcMachine(card([SYSTEM, WORK, GAMES, TOOLS, NEW]));
  const w = writes(m);
  launch(m);
  press(m, KEY.TAB);
  repeat(m, KEY.SPACE, 2);
  const panelB = rows(m);
  f7(m);
  press(m, KEY.RIGHT, KEY.CTRL); // NEWVOL
  const ask = measure(m, () => enter(m));
  cost("Enter with no free drive: the question", ask);
  assert.deepEqual(rows(m), [" Replace B:" + " ".repeat(9), "  WORK" + " ".repeat(14), " with NEWVOL" + " ".repeat(8), " Enter yes  Esc no  "]);
  assert.deepEqual(mapping(m), [1, 2, 3, 4], "nothing changed before the answer");
  repeat(m, KEY.SPACE, 1); // not an answer
  assert.equal(rows(m)[0].trimEnd(), " Replace B:");
  esc(m);
  assert.deepEqual(rows(m), [...panelB.slice(0, 3), " Cancelled          "]);
  assert.deepEqual(marks(m, 1), [0, 1], "Escape in the dialogue keeps the marks");
  assert.deepEqual(mapping(m), [1, 2, 3, 4]);
  f7(m);
  press(m, KEY.RIGHT, KEY.CTRL);
  enter(m);
  const yes = measure(m, () => enter(m));
  cost("Enter yes: replace B: and scan", yes);
  assert.deepEqual(mapping(m), [1, 5, 3, 4], "NEWVOL on B:, WORK on no drive");
  assert.deepEqual(rows(m), [row(">", "NEW.TXT", 256), blank, blank, " A:SYSTEM  →B:NEWVOL"]);
  assert.deepEqual(marks(m, 1), [], "no stale mark");
  press(m, KEY.TAB);
  assert.deepEqual(panel(m, 0), { drive: 0, index: 0, count: 3, cursor: 0, top: 0 }, "A: untouched");
  f7(m);
  press(m, KEY.DOWN); // WORK, now on no drive
  enter(m);
  assert.deepEqual(rows(m)[0], " Replace C:" + " ".repeat(9), "A: and the other panel's B: passed over");
  assert.equal(rows(m)[1].trimEnd(), "  GAMES");
  esc(m);
  assert.deepEqual(mapping(m), [1, 5, 3, 4]);
  quit(m);
  assert.equal(w.n, 0);
  assert.deepEqual(m.violations, []);
});

test("TC's own volume is never offered, and with A: and the other panel's drive the only ones there is no drive", () => {
  const sys = { ...SYSTEM, files: { ...SYSTEM.files } };
  const m = tcMachine(card([sys, WORK, GAMES, NEW], { drives: 3, tcOn: "B" }));
  launch(m, "B:CMDR");
  assert.deepEqual(panel(m, 0).drive, 0);
  press(m, KEY.TAB); // B:, TC's own
  f7(m);
  press(m, KEY.RIGHT, KEY.CTRL);
  enter(m);
  assert.equal(rows(m)[0].trimEnd(), " Replace C:", "B: holds TC: C: offered instead");
  esc(m);
  const two = tcMachine(card([SYSTEM, WORK, NEW], { drives: 2 }));
  launch(two);
  press(two, KEY.SPACE);
  const before = rows(two);
  f7(two);
  press(two, KEY.RIGHT, KEY.CTRL);
  enter(two);
  assert.deepEqual(rows(two), [...before.slice(0, 3), " No drive           "]);
  assert.deepEqual(mapping(two), [1, 2, 0, 0]);
  assert.deepEqual(marks(two, 0), [0]);
  quit(two);
  quit(m);
});

test("a refused mount keeps the drive's volume and the panel: no slot on C: or D: and too small a slot on B:", () => {
  const BIG = { geometry: "G8M", label: "BIG", files: { "B.DAT": bytes(128) } };
  const m = tcMachine(card([SYSTEM, { ...WORK, geometry: "G1M" }, BIG], { drives: 0 }));
  const w = writes(m);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.SPACE);
  const before = rows(m);
  f7(m);
  press(m, KEY.RIGHT, KEY.CTRL);
  enter(m);
  assert.equal(rows(m)[0].trimEnd(), " Replace B:", "C: and D: refused it first");
  const no = measure(m, () => enter(m));
  cost("a refused replacement", no);
  assert.deepEqual(rows(m), [...before.slice(0, 3), " Not mapped         "]);
  assert.deepEqual(mapping(m), [1, 2, 0, 0], "WORK still on B:");
  assert.deepEqual(marks(m, 1), [0]);
  press(m, KEY.DOWN);
  assert.deepEqual(rows(m).slice(0, 3), [work(0, "+"), work(1), work(2, ">")], "B:'s cache still current");
  quit(m);
  assert.equal(w.n, 0);
});

test("a failed descriptor read refuses D or the choice with Read error and leaves both panels and every mapping", () => {
  const m = tcMachine(card([SYSTEM, WORK, GAMES, LONG]));
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.SPACE);
  const before = rows(m);
  const sd = m.sd, handle = sd.handleCommand.bind(sd);
  let failing = true;
  sd.handleCommand = (c) => {
    if (c.cmd === 17 && failing && c.arg === 0) {
      sd.pendingResponse = [0x40];
      sd.delayBytes = 1;
      return;
    }
    return handle(c);
  };
  f7(m);
  assert.deepEqual(rows(m), [...before.slice(0, 3), " Read error         "], "no list at all");
  failing = false;
  f7(m);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN); // ABCDEFGHIJK
  failing = true;
  enter(m);
  failing = false;
  assert.deepEqual(rows(m), [...before.slice(0, 3), " Read error         "], "the choice refused");
  assert.deepEqual(mapping(m), [1, 2, 3, 0]);
  assert.deepEqual(marks(m, 1), [0]);
  quit(m);
});

test("KE-482: a volume left out of a short list is never replaced: its drive is found taken through the BIOS and the next free one used", () => {
  // Sixteen volumes: the sixteenth, in the table's second block, on C:.
  const extra = Array.from({ length: 11 }, (_, i) => ({ geometry: "G1M", label: `V${i}` }));
  const late = { geometry: "G1M", label: "LATE", mount: "C", files: { "L.TXT": bytes(128) } };
  const vols = [SYSTEM, WORK, LONG, EMPTY, ...extra, late];
  assert.equal(vols.length, 16);
  const m = tcMachine(card(vols));
  const w = writes(m);
  launch(m);
  press(m, KEY.TAB);
  assert.deepEqual(mapping(m), [1, 2, 16, 0]);
  const sd = m.sd, handle = sd.handleCommand.bind(sd);
  let failing = true;
  sd.handleCommand = (c) => {
    if (c.cmd === 17 && failing && c.arg === 1) {
      sd.pendingResponse = [0x40];
      sd.delayBytes = 1;
      return;
    }
    return handle(c);
  };
  f7(m);
  press(m, KEY.RIGHT, KEY.CTRL);
  assert.deepEqual(rows(m)[3], pick("→", "", "V10"), "the list ends at the failed block");
  press(m, KEY.UP, KEY.CTRL);
  press(m, KEY.UP, KEY.CTRL);
  press(m, KEY.UP, KEY.CTRL);
  press(m, KEY.LEFT, KEY.CTRL);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN); // ABCDEFGHIJK
  failing = false;
  // The drives each function 37 names: the mount's reset, then the panel's before it reads.
  const resets = [], bdos = m.read(6) | (m.read(7) << 8), step = m.step.bind(m);
  m.step = () => {
    const c = m.cpu.cpu;
    if (m.pc === bdos && c.c === 37) resets.push((c.d << 8) | c.e);
    return step();
  };
  const t = measure(m, () => enter(m));
  m.step = step;
  cost("Enter past a short list: C: probed, default restored, D: mounted and scanned", t);
  assert.deepEqual(resets, [8, 8], "only the mounted drive reset");
  assert.deepEqual(mapping(m), [1, 2, 16, 3], "LATE kept on C:, the new volume on D:");
  assert.deepEqual(rows(m)[0], row(">", "LONG.TXT", 512));
  press(m, KEY.TAB);
  assert.equal(rows(m)[0], row(">", "ABC.TXT", 128));
  quit(m);
  for (const [line, want] of [["CMDR C:L.TXT", "L.TXT"], ["CMDR B:F29.DAT", "F29.DAT"], ["CMDR D:LONG.TXT", "LONG.TXT"]]) {
    // TC again on that drive: the BDOS lists the volume the mapping names.
    launch(m, line);
    assert.ok(rows(m).some((r) => r.startsWith(`>${want}`)), `${line}: ${JSON.stringify(rows(m))}`);
    quit(m);
  }
  assert.equal(w.n, 0);
});

const sUp = (m, n = 1) => repeat(m, KEY.UP, n, KEY.SHIFT);
const sDown = (m, n = 1) => repeat(m, KEY.DOWN, n, KEY.SHIFT);

test("Shift with Up and Down marks from an anchor, retracts to the marks from before, keeps the others and reads nothing; Escape clears them after a dialogue", () => {
  const m = tcMachine(card([SYSTEM, WORK]));
  launch(m);
  press(m, KEY.SPACE); // A:'s ABC.TXT
  press(m, KEY.TAB);
  press(m, KEY.DOWN);
  press(m, KEY.SPACE); // F01
  repeat(m, KEY.DOWN, 6);
  press(m, KEY.SPACE); // F08, the cursor on F09
  repeat(m, KEY.UP, 5);
  assert.deepEqual(marks(m, 1), [1, 8]);
  const step = measure(m, () => sDown(m));
  cost("Shift with Down", step);
  assert.equal(step.reads, 0);
  assert.deepEqual(Object.keys(step.bdos), ["6"], "no directory call");
  sDown(m);
  assert.deepEqual(marks(m, 1), [1, 4, 5, 6, 8], "the anchor F04 to the cursor");
  assert.deepEqual(rows(m), [work(4, "+"), work(5, "+"), work(6, "*"), work(7)]);
  sUp(m, 3);
  assert.deepEqual(marks(m, 1), [1, 3, 4, 8], "retracted, then past the anchor");
  sUp(m, 3);
  assert.deepEqual(marks(m, 1), [0, 1, 2, 3, 4, 8]);
  sDown(m, 4);
  assert.deepEqual(marks(m, 1), [1, 4, 8], "F01 still marked as before the range");
  sDown(m, 5);
  sUp(m, 2);
  assert.deepEqual(marks(m, 1), [1, 4, 5, 6, 7, 8]);
  assert.equal(panel(m, 1).cursor, 7);
  press(m, KEY.DOWN); // ends the range
  sUp(m);
  sUp(m);
  sDown(m, 3);
  sDown(m);
  assert.deepEqual(marks(m, 1), [1, 4, 5, 6, 7, 8, 9, 10], "a new anchor at F08");
  sUp(m, 2);
  assert.deepEqual(marks(m, 1), [1, 4, 5, 6, 7, 8], "F09 and F10 back as they were");
  f7(m);
  esc(m);
  assert.deepEqual(marks(m, 1), [1, 4, 5, 6, 7, 8], "Escape leaves the picker first");
  const clear = measure(m, () => esc(m));
  assert.equal(clear.reads, 0);
  assert.deepEqual(marks(m, 1), [], "then clears this panel's marks");
  assert.deepEqual(marks(m, 0), [0], "and only this panel's");
  assert.deepEqual(rows(m), [work(7), work(8, ">"), work(9), work(10)]);
  quit(m);
});

test("the first and last of 512 entries in a range, and Shift and Escape on an empty volume", () => {
  const m = tcMachine(card([SYSTEM, { ...WORK, files: files(512) }]));
  launch(m);
  press(m, KEY.TAB);
  assert.equal(panel(m, 1).count, 512);
  press(m, KEY.RIGHT, KEY.CTRL); // End
  sUp(m, 2);
  assert.deepEqual(marks(m, 1), [509, 510, 511]);
  sDown(m, 3);
  assert.deepEqual(marks(m, 1), [511], "the last stays current");
  press(m, KEY.LEFT, KEY.CTRL); // Home
  const first = measure(m, () => sUp(m));
  assert.equal(first.reads, 0);
  assert.deepEqual(marks(m, 1), [0, 511], "the first alone at the top");
  sDown(m);
  assert.deepEqual(marks(m, 1), [0, 1, 511]);
  assert.deepEqual(rows(m), [row("+", name(0), 128), row("*", name(1), 128), row(" ", name(2), 128), row(" ", name(3), 128)]);
  f7(m);
  esc(m);
  assert.deepEqual(panel(m, 1), { drive: 1, index: 1, count: 512, cursor: 1, top: 0 });
  esc(m);
  assert.deepEqual(marks(m, 1), []);
  quit(m);

  const e = tcMachine(card([SYSTEM, { ...EMPTY, mount: "B" }]));
  launch(e);
  press(e, KEY.TAB);
  sDown(e);
  sUp(e);
  esc(e);
  assert.deepEqual(rows(e), [" No files" + " ".repeat(11), blank, blank, blank]);
  assert.deepEqual(panel(e, 1), { drive: 1, index: 1, count: 0, cursor: 0, top: 0 });
  quit(e);
});

test("KE-482 with no drive left: a cancelled replacement after the probe leaves the BDOS reading the right volume on every drive", () => {
  const extra = Array.from({ length: 12 }, (_, i) => ({ geometry: "G1M", label: `V${i}` }));
  const late = { geometry: "G1M", label: "LATE", mount: "C", files: { "L.TXT": bytes(128) } };
  const m = tcMachine(card([SYSTEM, WORK, LONG, ...extra, late], { drives: 3 }));
  enterTC(m);
  // Exercise BDOS 28 before TC takes over, using the caller's stack.
  const cpu = m.cpu.cpu;
  const code = [0x0e, 28, 0xcd, 5, 0, 0xc3, 0, 1];
  code.forEach((v, i) => m.write(0x80 + i, v));
  cpu.pc = 0x80;
  settle(m);
  assert.equal(m.read(m.sym("ROVEC")) & 1, 1);
  press(m, KEY.TAB); // B: read last, so the BDOS is bound to it
  const sd = m.sd, handle = sd.handleCommand.bind(sd);
  let failing = true;
  sd.handleCommand = (c) => {
    if (c.cmd === 17 && failing && c.arg === 1) {
      sd.pendingResponse = [0x40];
      sd.delayBytes = 1;
      return;
    }
    return handle(c);
  };
  f7(m);
  press(m, KEY.DOWN); // ABCDEFGHIJK
  failing = false;
  const t = measure(m, () => enter(m));
  assert.equal(rows(m)[0].trimEnd(), " Replace B:", "C: taken by a volume not listed, D: has no slot");
  assert.equal(m.read(m.sym("ROVEC")) & 1, 1, "D kept A: write protection");
  esc(m);
  assert.deepEqual(mapping(m), [1, 2, 16, 0]);
  quit(m);
  for (const [line, want] of [["CMDR B:F29.DAT", "F29.DAT"], ["CMDR C:L.TXT", "L.TXT"]]) {
    // TC again on that drive: the BDOS lists the volume the mapping names.
    launch(m, line);
    assert.ok(rows(m).some((r) => r.startsWith(`>${want}`)), `${line}: ${JSON.stringify(rows(m))}`);
    quit(m);
  }
  assert.deepEqual(m.violations, []);
});

test("KE-482 on TC's own drive: after the probe finds C: taken the next read from B:, the editor's, reads B:'s volume", () => {
  const extra = Array.from({ length: 12 }, (_, i) => ({ geometry: "G1M", label: `V${i}` }));
  const late = { geometry: "G1M", label: "LATE", mount: "C", files: { "L.TXT": bytes(128) } };
  const own = { ...WORK, files: files(3) };
  const m = tcMachine(card([SYSTEM, own, LONG, ...extra, late], { drives: 3, tcOn: "B" }));
  launch(m, "B:CMDR");
  press(m, KEY.TAB); // B: read last, so the BDOS is bound to it
  const sd = m.sd, handle = sd.handleCommand.bind(sd);
  let failing = true;
  sd.handleCommand = (c) => {
    if (c.cmd === 17 && failing && c.arg === 1) {
      sd.pendingResponse = [0x40];
      sd.delayBytes = 1;
      return;
    }
    return handle(c);
  };
  f7(m);
  press(m, KEY.DOWN); // ABCDEFGHIJK
  failing = false;
  enter(m);
  assert.equal(rows(m)[3], " No drive           ", "B: is TC's, C: not listed, D: has no slot");
  press(m, KEY.VIEW, undefined, waiting);
  assert.ok(inEditor(m), `a file of B: read: ${JSON.stringify(rows(m))}`);
  press(m, KEY.ESC);
  assert.deepEqual(mapping(m), [1, 2, 16, 0]);
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("D also cancels, Shift with Left or Tab ends a range, a range starts afresh after a volume change, and two panels on one drive keep it", () => {
  const m = tcMachine(card([SYSTEM, WORK, NEW], { drives: 2 }));
  launch(m);
  press(m, KEY.TAB);
  sDown(m, 2);
  assert.deepEqual(marks(m, 1), [0, 1, 2]);
  press(m, KEY.LEFT, KEY.SHIFT); // not a range key: the range ends, nothing else
  assert.equal(panel(m, 1).cursor, 2);
  sDown(m);
  assert.deepEqual(marks(m, 1), [0, 1, 2, 3], "a new anchor at F02");
  sUp(m);
  assert.deepEqual(marks(m, 1), [0, 1, 2]);
  press(m, KEY.TAB, KEY.SHIFT); // back-tab ends it too
  sDown(m);
  sUp(m);
  assert.deepEqual(marks(m, 1), [0, 1, 2], "anchored at F03, which was not marked");
  f7(m);
  const before = mapping(m);
  f7(m); // D again: cancelled
  assert.deepEqual(rows(m).slice(0, 3), [work(0, "+"), work(1, "+"), work(2, "*")]);
  f7(m);
  press(m, KEY.LEFT, KEY.CTRL); // SYSTEM, the other panel's
  enter(m);
  assert.deepEqual(panel(m, 1), { drive: 0, index: 0, count: 3, cursor: 0, top: 0 }, "both panels on A:");
  sDown(m);
  assert.deepEqual(marks(m, 1), [0, 1], "a range on the new volume only");
  f7(m);
  press(m, KEY.RIGHT, KEY.CTRL); // NEWVOL, on no drive
  enter(m);
  assert.equal(rows(m)[0].trimEnd(), " Replace B:", "A: is shared and the system's: B:, on neither panel, is offered");
  esc(m);
  assert.deepEqual(mapping(m), before);
  quit(m);
});

test("D and the editor reuse the same memory without losing either panel", () => {
  const fresh = { ...NEW, files: { "ABC.TXT": textFile("on NEWVOL"), "DEF.TXT": textFile("second") } };
  const image = card([SYSTEM, WORK, fresh]);
  const original = image.slice();
  const m = tcMachine(image);
  const w = writes(m);
  launch(m);
  press(m, KEY.SPACE);
  press(m, KEY.TAB);
  f7(m);
  press(m, KEY.DOWN);
  enter(m);
  assert.deepEqual(mapping(m), [1, 2, 3, 0]);
  press(m, KEY.DOWN, KEY.SHIFT);
  press(m, KEY.UP);
  const before = [panel(m, 0), panel(m, 1)];
  for (const k of [KEY.EDIT, KEY.VIEW]) {
    press(m, k, undefined, waiting);
    assert.ok(inEditor(m));
    assert.equal(rows(m)[0], "on NEWVOL".padEnd(20));
    if (k === KEY.EDIT) {
      type(m, "x");
      press(m, KEY.ESC, undefined, waiting);
      type(m, "n");
    } else esc(m);
    f7(m);
    assert.ok(rows(m).some(r => r.startsWith("→C:NEWVOL")));
    esc(m);
    assert.deepEqual([panel(m, 0), panel(m, 1)], before);
    assert.deepEqual(marks(m, 0), [0]);
    assert.deepEqual(marks(m, 1), [0, 1]);
  }
  quit(m);
  assert.equal(w.n, 0);
  assert.deepEqual(image, original);
  assert.deepEqual(m.violations, []);
});
