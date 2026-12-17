// KG-TC1: Tec Commander's read-only browser. TC.COM, built by TAS, on the
// ROM's LCD console with the matrix keyboard and two mounted volumes: four
// full 8.3 rows, one combined marker cell, independent cursors and marks,
// Tab's orientation row, paging, empty and full directories, extents
// combined as DIR combines them, no SD read or directory call on a cached
// step or Tab, the screen and CGRAM given back, refusals that write nothing
// (KE-479) and rejected card reads that leave the other panel, a retry and
// the prompt intact (KE-480). Emulator evidence: hardware remains separate.
// Each test prints its measured costs as a "TC cost" line.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, TC, bytes, cgram, enter, failReads, launch, measure, press, quit, repeat, rows, settle, tcCard, tcMachine, tcSym, visits } from "./lib/tc.mjs";
import { transient, withTransient } from "./lib/transient.mjs";

/** A row as TC draws it: marker, NAME.EXT in twelve cells, a gap and the size in six. */
const row = (mark, name, size) => `${mark}${name.padEnd(12)} ${String(size).padStart(6)}`;
const blank = " ".repeat(20);
const TC_SIZE = Math.ceil(TC.bytes.length / 128) * 128;
const cost = (what, t) => console.log(`TC cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), own: t.own, reads: t.reads, writes: t.writes, bdos: t.bdos })}`);

const SYSTEM = {
  "ABCDEFGH.ASM": bytes(300),
  README: bytes(128),
  "HIDDEN.SYS": { bytes: bytes(10), system: true },
  "BIG.DAT": bytes(40960), // three extents on G1M
};
const name = (i) => `F${String(i).padStart(2, "0")}.DAT`;
const WORK = Object.fromEntries(Array.from({ length: 30 }, (_, i) => [name(i), bytes(128 * (i + 1))]));
const work = (i, mark = " ") => row(mark, name(i), 128 * (i + 1));

/** SYSTEM on A: and B: as given, WORK by default. */
const twoVolumes = (b = { geometry: "G8M", label: "WORK", mount: "B", files: WORK }) =>
  tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: SYSTEM }, b]);

/** TC's panel N (0 or 1) on M: count, cursor and top row. */
function panel(m, n) {
  const base = tcSym(n ? "PAN1" : "PAN0");
  const w = (o) => m.read(base + o) | (m.read(base + o + 1) << 8);
  return { count: w(tcSym("PCNT")), cursor: w(tcSym("PCUR")), top: w(tcSym("PTOP")) };
}

/** The scan alone, from SCAN's entry to the DRAW after it, in cycles; with SD reads. */
function scanCost(m, f) {
  const scan = tcSym("SCAN"), draw = tcSym("DRAW"), sdRead = m.sym("SDREAD");
  const end = tcSym("IMAGEEND");
  const t = { cycles: 0, own: 0, reads: 0 };
  let from = -1, at = 0;
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === scan) from = m.cycles;
    else if (m.pc === draw && from >= 0) [t.cycles, from] = [t.cycles + m.cycles - from, -1];
    if (from >= 0 && m.pc === sdRead) t.reads += 1;
    const inTc = from >= 0 && m.pc >= 0x100 && m.pc < end;
    at = m.cycles;
    const r = step();
    if (inTc) t.own += m.cycles - at;
    return r;
  };
  try {
    f();
  } finally {
    m.step = step;
  }
  return t;
}

test("the control row: ABCDEFGH.ASM in a 1+12+1+6 row, and a drive prefix would not fit", () => {
  assert.equal(row(">", "ABCDEFGH.ASM", 384).length, 20);
  assert.equal(`>A:ABCDEFGH.ASM ${"384".padStart(6)}`.length, 22, "a drive prefix makes 22 cells and fails");
});

test("TC opens on four full rows with the orientation row, which the next key repaints without being swallowed", () => {
  const m = tcMachine(twoVolumes());
  const scan = { cycles: 0 };
  const t = measure(m, () => Object.assign(scan, scanCost(m, () => launch(m))));
  cost("entry from Enter, A: cold (4 files, 7 entries)", t);
  cost("A: scan alone", scan);
  console.log(`TC cost stack: lowest SP ${t.sp.toString(16)}h, ${tcSym("STKTOP") - t.sp} of ${tcSym("STKTOP") - tcSym("STKBASE")} bytes`);
  assert.ok(t.sp >= tcSym("STKBASE"), "the stack stays in its own 64 bytes");
  assert.deepEqual(rows(m), [
    row(">", "ABCDEFGH.ASM", 384),
    row(" ", "README", 128),
    row(" ", "BIG.DAT", 40960),
    ">A:SYSTEM     B:WORK",
  ]);
  assert.deepEqual(panel(m, 0), { count: 4, cursor: 0, top: 0 }, "HIDDEN.SYS left out, BIG.DAT's three extents one row, TC.COM last");
  const step = measure(m, () => press(m, KEY.DOWN));
  cost("cached step", step);
  assert.equal(step.reads, 0);
  assert.deepEqual(step.bdos, { 6: step.bdos[6] }, "console polls only");
  assert.deepEqual(rows(m), [
    row(" ", "ABCDEFGH.ASM", 384),
    row(">", "README", 128),
    row(" ", "BIG.DAT", 40960),
    row(" ", "TC.COM", TC_SIZE),
  ], "the covered row repainted by the key, which also moved");
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("Space marks and advances, stops at the last file, and the marker cell combines mark and pointer with LIVE's shapes", () => {
  const m = tcMachine(twoVolumes());
  launch(m);
  const shapes = { 2: [0, 0, 24, 28, 24, 0, 0, 0], 4: [16, 24, 20, 18, 20, 24, 16, 0], 6: [16, 24, 28, 30, 28, 24, 16, 0] };
  for (const [slot, shape] of Object.entries(shapes)) assert.deepEqual(cgram(m).slice(slot * 8, slot * 8 + 8), shape, `slot ${slot}`);
  press(m, KEY.SPACE);
  assert.deepEqual(rows(m).map((r) => r[0]), ["+", ">", " ", " "]);
  repeat(m, KEY.SPACE, 3); // README, BIG.DAT, then TC.COM: marked, and the last stays current
  assert.deepEqual(rows(m).map((r) => r[0]), ["+", "+", "+", "*"]);
  press(m, KEY.SPACE); // the last again: unmarked
  assert.deepEqual(rows(m).map((r) => r[0]), ["+", "+", "+", ">"]);
  press(m, KEY.UP);
  assert.deepEqual(rows(m).map((r) => r[0]), ["+", "+", "*", " "]);
  quit(m);
});

test("each panel keeps its own cursor, top row and marks, and a cached Tab or step reads nothing", () => {
  const m = tcMachine(twoVolumes());
  launch(m);
  repeat(m, KEY.DOWN, 2);
  press(m, KEY.SPACE); // BIG.DAT marked, cursor on TC.COM
  const a = rows(m);
  const scan = { cycles: 0 };
  let waiting, shownAt = 0;
  const step = m.step.bind(m), sdRead = m.sym("SDREAD"), start = m.cycles;
  m.step = () => {
    if (m.pc === sdRead && !waiting) [waiting, shownAt] = [rows(m), m.cycles - start];
    return step();
  };
  const cold = measure(m, () => Object.assign(scan, scanCost(m, () => press(m, KEY.TAB))));
  m.step = step;
  cost("first Tab, B: cold (30 files on G8M)", cold);
  cost("B: scan alone", scan);
  console.log(`TC cost target shown before the first read: ${shownAt} cycles, ${(shownAt / 4000).toFixed(1)} ms`);
  assert.ok(cold.reads > 0, "a cold scan reads the card");
  assert.deepEqual(waiting, [" Reading" + " ".repeat(12), blank, blank, " A:SYSTEM    >B:WORK"], "the target is on the panel before the card is read");
  assert.deepEqual(rows(m), [work(0, ">"), work(1), work(2), " A:SYSTEM    >B:WORK"]);
  repeat(m, KEY.DOWN, 5);
  press(m, KEY.SPACE);
  press(m, KEY.SPACE);
  const b = rows(m);
  assert.deepEqual(b, [work(4), work(5, "+"), work(6, "+"), work(7, ">")]);
  assert.deepEqual(panel(m, 1), { count: 30, cursor: 7, top: 4 });
  const back = measure(m, () => press(m, KEY.TAB));
  cost("cached Tab", back);
  assert.equal(back.reads, 0);
  assert.deepEqual(Object.keys(back.bdos), ["6"], "no BDOS call but the console's: no 17, 18 or 35");
  assert.deepEqual(rows(m).slice(0, 3), a.slice(0, 3), "A: as it was left");
  press(m, KEY.UP);
  assert.deepEqual(rows(m), [row(" ", "ABCDEFGH.ASM", 384), row(" ", "README", 128), row("*", "BIG.DAT", 40960), row(" ", "TC.COM", TC_SIZE)]);
  const right = measure(m, () => press(m, KEY.RIGHT));
  assert.equal(right.reads, 0);
  assert.deepEqual(Object.keys(right.bdos), ["6"]);
  assert.deepEqual(rows(m).slice(0, 3), b.slice(0, 3), "Right picks B: as it was left");
  press(m, KEY.RIGHT); // the orientation again on demand, nothing else changed
  assert.equal(rows(m)[3], " A:SYSTEM    >B:WORK");
  press(m, KEY.LEFT);
  assert.equal(rows(m)[3], ">A:SYSTEM     B:WORK");
  assert.deepEqual(panel(m, 0), { count: 4, cursor: 2, top: 0 });
  assert.deepEqual(panel(m, 1), { count: 30, cursor: 7, top: 4 });
  quit(m);
});

test("Fn with the arrows pages and goes to the ends of a scrolling volume", () => {
  const m = tcMachine(twoVolumes());
  launch(m);
  press(m, KEY.TAB);
  const page = measure(m, () => press(m, KEY.DOWN, KEY.FN));
  cost("cached page", page);
  assert.equal(page.reads, 0);
  assert.deepEqual(Object.keys(page.bdos), ["6"]);
  assert.deepEqual(rows(m), [work(4, ">"), work(5), work(6), work(7)]);
  press(m, KEY.RIGHT, KEY.FN); // End
  assert.deepEqual(rows(m), [work(26), work(27), work(28), work(29, ">")]);
  press(m, KEY.DOWN);
  assert.deepEqual(panel(m, 1), { count: 30, cursor: 29, top: 26 }, "Down stops at the last");
  press(m, KEY.UP, KEY.FN);
  assert.deepEqual(panel(m, 1), { count: 30, cursor: 25, top: 22 });
  press(m, KEY.DOWN, KEY.FN);
  assert.deepEqual(panel(m, 1), { count: 30, cursor: 29, top: 26 }, "the last page stays full");
  press(m, KEY.LEFT, KEY.FN); // Home
  assert.deepEqual(rows(m), [work(0, ">"), work(1), work(2), work(3)]);
  press(m, KEY.UP);
  press(m, KEY.UP, KEY.FN);
  assert.deepEqual(panel(m, 1), { count: 30, cursor: 0, top: 0 });
  repeat(m, KEY.DOWN, 4);
  assert.deepEqual(rows(m), [work(1), work(2), work(3), work(4, ">")], "Down past the last row scrolls one");
  quit(m);
});

test("an empty volume says so, takes every key and keeps the other panel", () => {
  const m = tcMachine(twoVolumes({ geometry: "G1M", label: "EMPTY", mount: "B" }));
  launch(m);
  press(m, KEY.SPACE);
  press(m, KEY.TAB);
  assert.deepEqual(rows(m), [" No files" + " ".repeat(11), blank, blank, " A:SYSTEM   >B:EMPTY"]);
  for (const [k, mod] of [[KEY.DOWN], [KEY.UP], [KEY.SPACE], [KEY.DOWN, KEY.FN], [KEY.UP, KEY.FN], [KEY.RIGHT, KEY.FN], [KEY.LEFT, KEY.FN]]) press(m, k, mod);
  assert.deepEqual(rows(m), [" No files" + " ".repeat(11), blank, blank, blank]);
  assert.deepEqual(panel(m, 1), { count: 0, cursor: 0, top: 0 });
  press(m, KEY.TAB);
  assert.deepEqual(rows(m).slice(0, 2), [row("+", "ABCDEFGH.ASM", 384), row(">", "README", 128)]);
  quit(m);
});

test("multi-extent files: one row each at their highest end record, and a million bytes or more in K", () => {
  const files = {
    "ONE.DAT": bytes(16384), // one full extent, RC 80h
    "HALF.DAT": bytes(600 * 1024), // past 512K: S2 1
    "EDGE.DAT": bytes(7812 * 128), // 999,936 bytes
    "OVER.DAT": bytes(7813 * 128), // 1,000,064 bytes
    "HUGE.DAT": bytes(1536 * 1024),
    "ODD.DAT": bytes(1000),
  };
  const m = tcMachine(twoVolumes({ geometry: "G8M", label: "WORK", mount: "B", files }));
  launch(m);
  press(m, KEY.TAB);
  assert.deepEqual(rows(m).slice(0, 3), [row(">", "ONE.DAT", 16384), row(" ", "HALF.DAT", 614400), row(" ", "EDGE.DAT", 999936)]);
  press(m, KEY.RIGHT, KEY.FN);
  assert.deepEqual(rows(m), [row(" ", "EDGE.DAT", 999936), row(" ", "OVER.DAT", "977K"), row(" ", "HUGE.DAT", "1536K"), row(">", "ODD.DAT", 1024)]);
  assert.equal(panel(m, 1).count, 6);
  quit(m);
});

test("a full G8M directory: 512 files, every one reached, the cold scan timed", () => {
  const files = Object.fromEntries(Array.from({ length: 512 }, (_, i) => [`N${String(i).padStart(3, "0")}.TXT`, bytes(10)]));
  const m = tcMachine(twoVolumes({ geometry: "G8M", label: "FULL", mount: "B", files }));
  launch(m);
  const scan = { cycles: 0 };
  const cold = measure(m, () => Object.assign(scan, scanCost(m, () => press(m, KEY.TAB))));
  cost("first Tab, B: cold (512 files)", cold);
  cost("B: scan alone (512 files)", scan);
  assert.equal(panel(m, 1).count, 512);
  press(m, KEY.RIGHT, KEY.FN);
  assert.deepEqual(rows(m), [508, 509, 510, 511].map((i) => row(i === 511 ? ">" : " ", `N${i}.TXT`, 128)));
  const step = measure(m, () => press(m, KEY.UP));
  cost("cached step on 512", step);
  assert.equal(step.reads, 0);
  assert.deepEqual(Object.keys(step.bdos), ["6"]);
  const tab = measure(m, () => press(m, KEY.TAB));
  cost("cached Tab from 512", tab);
  assert.equal(tab.reads, 0);
  assert.deepEqual(Object.keys(tab.bdos), ["6"]);
  quit(m);
});

test("with one volume mounted both panels show it, each with its own place", () => {
  const image = tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: SYSTEM }, { geometry: "G1M", label: "SPARE" }]);
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.DOWN);
  press(m, KEY.TAB);
  assert.deepEqual(rows(m), [row(">", "ABCDEFGH.ASM", 384), row(" ", "README", 128), row(" ", "BIG.DAT", 40960), " A:SYSTEM  >A:SYSTEM"]);
  press(m, KEY.TAB);
  assert.equal(rows(m)[1], row(">", "README", 128));
  quit(m);
});

test("F10 gives back the screen, the prompt and every CGRAM byte the program before had set", () => {
  const m = tcMachine(twoVolumes());
  const lcd = m.tec1g.state.lcdCtrl;
  const guest = Array.from({ length: 64 }, (_, i) => (i * 13 + (i >> 3)) & 31);
  lcd.lcdCgram.set(guest);
  const before = rows(m);
  launch(m);
  assert.deepEqual(cgram(m).slice(0, 8), guest.slice(0, 8), "slot 0 left alone");
  press(m, KEY.SPACE);
  press(m, KEY.TAB);
  const lsav = tcSym("DONE");
  let shown;
  const exit = measure(m, () => {
    const step = m.step.bind(m);
    m.step = () => {
      if (m.pc === lsav && !shown) shown = rows(m);
      return step();
    };
    try {
      quit(m);
    } finally {
      m.step = step;
    }
  });
  cost("F10 to the next prompt", exit);
  assert.equal(exit.reads, 0);
  assert.deepEqual(cgram(m), guest, "all eight slots back");
  assert.deepEqual(shown, [before[1], before[2], before[3].replace("A:SYSTEM>  ", "A:SYSTEM>TC"), blank], "the console's text, TC's line included, as TC found it");
  assert.match(rows(m)[3], /^A:SYSTEM> *$/, "the next prompt");
  m.typeMatrix("DIR\r");
  m.runUntil(() => m.ready(), 400_000_000, "DIR after TC");
  assert.match(rows(m).join("\n"), /TC\.COM/, "the console works on");
  assert.deepEqual(m.violations, []);
});

// KE-479: TC checks the ABI and the room below (0006h) before it saves the
// caller's stack pointer or moves its own, so a refusal writes nothing in the
// TPA. The BDOS vector is lowered to a jump to the real BDOS with guard bytes
// around it: the refusal still prints through it.

const GUARD = 0xa5;
const image = () => TC.bytes;

/**
 * Enter TC on M with (0006h) lowered to CEILING, where a jump to the real
 * BDOS now sits, and every byte from TC's image end to 32 past its
 * workspace a guard but that jump. Returns the entry SP, the return
 * address, the trampoline's visits and the guarded bytes as set.
 */
function lowered(m, ceiling) {
  enter(m);
  const bdos = m.read(6) | (m.read(7) << 8);
  const end = tcSym("IMAGEEND"), top = Math.max(tcSym("WSEND"), ceiling + 3) + 32;
  for (let a = end; a < top; a += 1) m.write(a, GUARD);
  [0xc3, bdos & 0xff, bdos >> 8].forEach((b, i) => m.write(ceiling + i, b));
  m.write(6, ceiling & 0xff);
  m.write(7, ceiling >> 8);
  const sp = m.cpu.cpu.sp;
  const back = m.read(sp) | (m.read(sp + 1) << 8);
  const snap = () => Array.from({ length: top - 0x100 }, (_, i) => m.read(0x100 + i));
  return { sp, back, top, before: snap(), snap, via: visits(m, [ceiling]) };
}

/** Run M until TC returns to its caller, with the caller's SP back. */
const returned = (m, e) => m.runUntil(() => m.pc === e.back && m.cpu.cpu.sp === e.sp + 2, 5_000_000, "TC's return");

for (const [what, at] of [
  ["the earliest ceiling the CCP could load it under", () => 0x100 + Math.ceil(image().length / 128) * 128],
  ["one byte short of its workspace", () => tcSym("WSEND") - 1],
]) {
  test(`with (0006h) at ${what} TC refuses through the vector and writes nothing`, () => {
    const m = tcMachine(twoVolumes());
    const ceiling = at();
    const e = lowered(m, ceiling);
    returned(m, e);
    e.via.stop();
    console.log(`TC cost refusal at ${ceiling.toString(16)}h: workspace ends ${tcSym("WSEND").toString(16)}h, trampoline taken ${e.via.seen[ceiling]} times`);
    assert.ok(e.via.seen[ceiling] > 0, "the message went through the lowered vector");
    assert.deepEqual(e.snap(), e.before, "no byte from 0100h to past the workspace changed, guards and jump included");
    m.runUntil(() => m.ready(), 200_000_000, "the prompt after the refusal");
    assert.match(rows(m).join(""), /TC: not enough memory/);
    m.typeMatrix("DIR\r");
    m.runUntil(() => m.ready(), 400_000_000, "DIR after the refusal");
    assert.match(rows(m).join("\n"), /TC\.COM/);
    assert.deepEqual(m.violations, []);
  });
}

test("a different ABI signature is refused before TC writes anything", () => {
  const m = tcMachine(twoVolumes());
  const e = lowered(m, tcSym("WSEND"));
  m.write(tcSym("SIG") + 2, "B".charCodeAt(0)); // TNB: not Tecos's table
  const before = e.snap();
  returned(m, e);
  e.via.stop();
  assert.deepEqual(e.snap(), before);
  m.runUntil(() => m.ready(), 200_000_000, "the prompt after the refusal");
  assert.match(rows(m).join(""), /TC needs Tecos ABI 6\.6/);
  assert.deepEqual(m.violations, []);
});

test("with (0006h) exactly at its workspace's end TC runs, scans, marks and quits inside it", () => {
  const m = tcMachine(twoVolumes());
  const ceiling = tcSym("WSEND");
  const e = lowered(m, ceiling);
  const t = measure(m, () => {
    settle(m);
    press(m, KEY.SPACE);
    press(m, KEY.TAB);
    press(m, KEY.SPACE);
    press(m, KEY.TAB);
  });
  assert.deepEqual(rows(m)[0], row("+", "ABCDEFGH.ASM", 384));
  assert.equal(panel(m, 1).count, 30);
  quit(m);
  e.via.stop();
  console.log(`TC cost exact fit: lowest SP ${t.sp.toString(16)}h, stack base ${tcSym("STKBASE").toString(16)}h, BDOS calls through ${ceiling.toString(16)}h: ${e.via.seen[ceiling]}`);
  assert.ok(e.via.seen[ceiling] > 0);
  assert.ok(t.sp >= tcSym("STKBASE"), "the stack stays in its own 64 bytes");
  const after = e.snap(), from = ceiling - 0x100;
  assert.deepEqual(after.slice(from), e.before.slice(from), "the jump at the ceiling and the guards past it intact");
  assert.deepEqual(m.violations, []);
});

// KE-480: a card that rejects a block read during a cold scan. TC asks for
// returned errors (BDOS 45, E=FFh), keeps nothing of the failed scan, shows
// the error on the panel it was reading, keeps the other panel and its marks,
// reads again when that panel is picked again and, on F10, gives back the
// glyphs, the prompt and the default error mode.

const ERROR = [" Read error" + " ".repeat(9), blank, blank, " A:SYSTEM    >B:WORK"];
const FULL = Object.fromEntries(Array.from({ length: 512 }, (_, i) => [`M${String(i).padStart(3, "0")}.TXT`, bytes(10)]));

/** One scenario: SHELL is the transient shell or the CCP; WHEN picks the reads to reject. */
function faulted(what, { shell, files = WORK, when }) {
  test(`a read rejected ${what} during the cold Tab: the error shown, the good panel kept, a retry and F10 clean`, () => {
    const card = twoVolumes({ geometry: "G8M", label: "WORK", mount: "B", files });
    const m = tcMachine(shell ? withTransient(card) : card);
    if (shell) assert.ok(transient(m), "the transient shell holds the prompt");
    const guest = Array.from({ length: 64 }, (_, i) => (i * 13 + (i >> 3)) & 31);
    m.tec1g.state.lcdCtrl.lcdCgram.set(guest);
    launch(m);
    press(m, KEY.DOWN);
    press(m, KEY.SPACE); // README marked, cursor on BIG.DAT
    const good = rows(m).slice(0, 3);
    const errMode = m.sym("ERRMODE");
    let atFault = -1;
    const fault = failReads(m, (n) => {
      const hit = when(n, panel(m, 1).count);
      if (hit && atFault < 0) atFault = panel(m, 1).count;
      return hit;
    });
    const trace = visits(m, ["BDDEF", "CHDROP", "WBOOTR", 0x100]);
    const t = measure(m, () => press(m, KEY.TAB));
    cost(`Tab with a read rejected ${what}`, t);
    console.log(`TC cost fault ${what}: ${fault.failed} rejected of ${fault.reads} reads, ${atFault} files in the table when it came`);
    assert.ok(fault.failed > 0, "the card rejected a read");
    assert.ok(t.sp >= tcSym("STKBASE"), `the stack stays in its own 64 bytes: lowest ${t.sp.toString(16)}h`);
    assert.deepEqual(rows(m), ERROR);
    assert.deepEqual(panel(m, 1), { count: 0, cursor: 0, top: 0 }, "nothing of the failed scan kept");
    for (const [k, mod] of [[KEY.DOWN], [KEY.SPACE], [KEY.RIGHT, KEY.FN]]) press(m, k, mod);
    assert.deepEqual(rows(m), [ERROR[0], blank, blank, blank], "keys on the failed panel move nothing");
    const back = measure(m, () => press(m, KEY.TAB));
    assert.deepEqual([back.reads, Object.keys(back.bdos)], [0, ["6"]], "the good panel from its cache");
    assert.deepEqual(rows(m).slice(0, 3), good, "the good panel, its cursor and its mark");
    fault.heal();
    const retry = measure(m, () => press(m, KEY.TAB));
    cost(`retry after a read rejected ${what}`, retry);
    assert.ok(retry.reads > 0, "picked again, the panel is read again");
    const want = Object.keys(files).length;
    assert.equal(panel(m, 1).count, want, "every file on the retry");
    assert.equal(rows(m)[0][0], ">");
    press(m, KEY.TAB);
    assert.deepEqual(rows(m).slice(0, 3), good);
    trace.stop();
    assert.deepEqual(trace.seen, { BDDEF: 0, CHDROP: 0, WBOOTR: 0, 256: 0 }, "no abort, no warm boot and TC never entered again");
    assert.equal(m.read(errMode), 0xff, "returned errors asked for while TC runs");
    quit(m);
    assert.deepEqual(cgram(m), guest, "every CGRAM byte back");
    assert.equal(m.read(errMode), 0, "the default error mode back");
    assert.match(rows(m)[3], /^A:SYSTEM> *$/);
    if (shell) assert.ok(transient(m), "back at the transient shell");
    const first = Object.keys(files)[0], from = m.output.length;
    m.typeMatrix(`DIR B:${first}\r`); // one row, so no page to wait on
    m.runUntil(() => m.ready(), 400_000_000, "DIR after TC");
    assert.ok(m.text(from).includes(first), "B: read at the next command");
    assert.deepEqual(m.violations, []);
  });
}

faulted("first", { when: (n) => n === 1 });
faulted("first, under the transient shell", { shell: true, when: (n) => n === 1 });
faulted("mid-scan", { files: FULL, when: (n, count) => count >= 8 });
faulted("mid-scan, under the transient shell", { shell: true, files: FULL, when: (n, count) => count >= 8 });
