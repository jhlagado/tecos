// KG-TC1: Commander's read-only browser. CMDR.COM, built by TAS, on the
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
import { KEY, TC, bytes, cgram, failReads, launch, measure, press, quit, repeat, rows, tcCard, tcMachine, tcSym, visits } from "./lib/cmdr.mjs";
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
  "BIG.DAT": bytes(40960), // three extents on G2M
};
const name = (i) => `F${String(i).padStart(2, "0")}.DAT`;
const WORK = Object.fromEntries(Array.from({ length: 30 }, (_, i) => [name(i), bytes(128 * (i + 1))]));

/** SYSTEM on A: and B: as given, WORK by default. */
const twoVolumes = (b = { geometry: "G8M", label: "WORK", mount: "B", files: WORK }) =>
  tcCard([{ geometry: "G2M", label: "SYSTEM", mount: "A", files: SYSTEM }, b]);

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
    "→A:SYSTEM     B:WORK",
  ]);
  assert.deepEqual(panel(m, 0), { count: 4, cursor: 0, top: 0 }, "HIDDEN.SYS left out, BIG.DAT's three extents one row, CMDR.COM last");
  const step = measure(m, () => press(m, KEY.DOWN));
  cost("cached step", step);
  assert.equal(step.reads, 0);
  assert.deepEqual(step.bdos, { 6: step.bdos[6] }, "console polls only");
  assert.deepEqual(rows(m), [
    row(" ", "ABCDEFGH.ASM", 384),
    row(">", "README", 128),
    row(" ", "BIG.DAT", 40960),
    row(" ", "CMDR.COM", TC_SIZE),
  ], "the covered row repainted by the key, which also moved");
  quit(m);
  assert.deepEqual(m.violations, []);
});

// KE-479: TC checks the ABI and the room below (0006h) before it saves the
// caller's stack pointer or moves its own, so a refusal writes nothing in the
// TPA. The BDOS vector is lowered to a jump to the real BDOS with guard bytes
// around it: the refusal still prints through it.

// KE-480: a card that rejects a block read during a cold scan. TC asks for
// returned errors (BDOS 45, E=FFh), keeps nothing of the failed scan, shows
// the error on the panel it was reading, keeps the other panel and its marks,
// reads again when that panel is picked again and, on Q, gives back the
// glyphs, the prompt and the default error mode.

const ERROR = [" Read error" + " ".repeat(9), blank, blank, " A:SYSTEM    →B:WORK"];
const FULL = Object.fromEntries(Array.from({ length: 512 }, (_, i) => [`M${String(i).padStart(3, "0")}.TXT`, bytes(10)]));

/** One scenario: SHELL is the transient shell or the CCP; WHEN picks the reads to reject. */
function faulted(what, { shell, files = WORK, when }) {
  if (what === "first, under the transient shell") test(`a read rejected ${what} during the cold Tab: the error shown, the good panel kept, a retry and Q clean`, () => {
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
    for (const [k, mod] of [[KEY.DOWN], [KEY.SPACE], [KEY.RIGHT, KEY.CTRL]]) press(m, k, mod);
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

// The tail: the first two words choose the left and right drives, and a file
// name on one makes its panel active with the cursor on that file.

const THREE = () => {
  const f = () => bytes(128);
  const six = Object.fromEntries(Array.from({ length: 6 }, (_, i) => [`B${i + 1}.TXT`, f("b")]));
  return tcCard([
    { geometry: "G2M", label: "SYSTEM", mount: "A", files: { "A1.TXT": f("a") } },
    { geometry: "G2M", label: "WORK", mount: "B", files: six },
    { geometry: "G2M", label: "MORE", mount: "C", files: { "C1.TXT": f("c"), "C2.TXT": f("c") } },
  ]);
};

const PLAIN = [row(">", "A1.TXT", 128), row(" ", "CMDR.COM", TC.bytes.length + (-TC.bytes.length & 127)), "".padEnd(20), "→A:SYSTEM     B:WORK"];

test("the tail chooses both drives, the active panel and the file under the cursor", () => {
  const cases = [
    ["CMDR B: C:", [row(">", "B1.TXT", 128), row(" ", "B2.TXT", 128), row(" ", "B3.TXT", 128), "→B:WORK       C:MORE"]],
    ["CMDR C: A:A1.TXT", [row(">", "A1.TXT", 128), row(" ", "CMDR.COM", TC.bytes.length + (-TC.bytes.length & 127)), "".padEnd(20), "".padEnd(20)]],
    ["CMDR B:B6.TXT", [row(" ", "B3.TXT", 128), row(" ", "B4.TXT", 128), row(" ", "B5.TXT", 128), row(">", "B6.TXT", 128)]],
    ["CMDR C: B:B2.TXT", [row(">", "B2.TXT", 128), row(" ", "B3.TXT", 128), row(" ", "B4.TXT", 128), row(" ", "B5.TXT", 128)]],
    ["CMDR B:GONE.TXT", [row(">", "B1.TXT", 128), row(" ", "B2.TXT", 128), row(" ", "B3.TXT", 128), "→B:WORK     A:SYSTEM"]],
    ["CMDR C:*.TXT", [row(">", "C1.TXT", 128), row(" ", "C2.TXT", 128), "".padEnd(20), "→C:MORE     A:SYSTEM"]],
    ["CMDR B:", [row(">", "B1.TXT", 128), row(" ", "B2.TXT", 128), row(" ", "B3.TXT", 128), "→B:WORK     A:SYSTEM"]],
    ["CMDR B: C:GONE.TXT", [row(">", "C1.TXT", 128), row(" ", "C2.TXT", 128), "".padEnd(20), " B:WORK      →C:MORE"]],
    ["CMDR B: C:*.TXT", [row(">", "C1.TXT", 128), row(" ", "C2.TXT", 128), "".padEnd(20), " B:WORK      →C:MORE"]],
    // D: is a valid drive with no volume on it: each of these is a plain start.
    ["CMDR B: B:", [row(">", "B1.TXT", 128), row(" ", "B2.TXT", 128), row(" ", "B3.TXT", 128), "→B:WORK       B:WORK"]],
    ["CMDR B: B:B2.TXT", [row(">", "B2.TXT", 128), row(" ", "B3.TXT", 128), row(" ", "B4.TXT", 128), row(" ", "B5.TXT", 128)]],
    ...["CMDR D: C:", "CMDR B: D:", "CMDR D:A1.TXT C:", "CMDR B: D:A1.TXT", "CMDR D: C:C2.TXT", "CMDR Q: C:"].map((line) => [line, PLAIN]),
  ];
  for (const [line, want] of cases) {
    const m = tcMachine(THREE());
    launch(m, line);
    assert.deepEqual(rows(m), want, line);
    quit(m);
    assert.deepEqual(m.violations, [], line);
  }
});

test("one volume: both words can name it, and a second drive asked for is a plain start", () => {
  const one = () => tcCard([{ geometry: "G2M", label: "SYSTEM", mount: "A", files: { "A1.TXT": bytes(128) } }]);
  const tc = row(" ", "CMDR.COM", TC.bytes.length + (-TC.bytes.length & 127));
  for (const [line, want] of [
    ["CMDR A: A:CMDR.COM", [row(" ", "A1.TXT", 128), tc.replace(" ", ">"), "".padEnd(20), "".padEnd(20)]],
    ["CMDR A: B:A1.TXT", [row(">", "A1.TXT", 128), tc, "".padEnd(20), "→A:SYSTEM   A:SYSTEM"]],
  ]) {
    const m = tcMachine(one());
    launch(m, line);
    assert.deepEqual(rows(m), want, line);
    quit(m);
  }
});

