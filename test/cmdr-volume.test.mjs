// KG-TC3B: Commander's range marks and volume picker. CMDR.COM, built by
// TAS, on the ROM's LCD console with the matrix keyboard and cards of four
// drives and more volumes than drives. F7 lists every volume with its drive,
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
import { createContainer } from "../tools/lib/container.mjs";
import { boot, volume } from "./lib/fixtures.mjs";
import { dialogue, hit, screen, tcCard, KEY, TC, bytes, inEditor, launch, measure, press, quit, repeat, rows, tcMachine, tcSym, waiting } from "./lib/cmdr.mjs";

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

const SYSTEM = { geometry: "G2M", label: "SYSTEM", mount: "A", files: { "ABC.TXT": bytes(128), "DEF.TXT": bytes(256) } };
const WORK = { geometry: "G2M", label: "WORK", mount: "B", files: files(30) };
const GAMES = { geometry: "G2M", label: "GAMES", mount: "C", files: { "SNAKE.COM": bytes(384) } };
const LONG = { geometry: "G2M", label: "ABCDEFGHIJK", files: { "LONG.TXT": bytes(512) } };
const EMPTY = { geometry: "G2M", label: "EMPTY" };
const RO = { geometry: "G2M", label: "LOCKED", readOnly: true, files: { "KEEP.TXT": bytes(128) } };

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
  assert.deepEqual(rows(m).slice(0, 2), [pick(" ", "C", "GAMES"), pick("→", "D", "ABCDEFGHIJK", "Right")]);
  esc(m);
  press(m, KEY.TAB);
  assert.deepEqual(rows(m), [row(">", "ABC.TXT", 128), row(" ", "DEF.TXT", 256), "→A:SYSTEM" + " ".repeat(11), "       D:ABCDEFGHIJK"]);
  quit(m);
  assert.equal(w.n, 0, "a mount onto a free drive writes nothing");
});

const NEW = { geometry: "G2M", label: "NEWVOL", files: { "NEW.TXT": bytes(256) } };

const sUp = (m, n = 1) => repeat(m, KEY.UP, n, KEY.SHIFT);
const sDown = (m, n = 1) => repeat(m, KEY.DOWN, n, KEY.SHIFT);

test("the first and last of 512 entries in a range, and Shift and Escape on an empty volume", () => {
  // The volume has 508 blocks for files, so the last entries are empty files.
  const all = files(512);
  for (let i = 500; i < 512; i += 1) all[name(i)] = new Uint8Array(0);
  const m = tcMachine(card([SYSTEM, { ...WORK, files: all }]));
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

test("KE-482 on TC's own drive: after the probe finds C: taken the next read from B:, the editor's, reads B:'s volume", () => {
  const extra = Array.from({ length: 12 }, (_, i) => ({ geometry: "G2M", label: `V${i}` }));
  const late = { geometry: "G2M", label: "LATE", mount: "C", files: { "L.TXT": bytes(128) } };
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


for (const [height, opts] of [[8, { display: "glcd" }], [24, { tms: true, width: 40 }]]) {
  test("F7 uses all " + height + " rows and restores the panels", () => {
    const labels = ["SYSTEM", "WORK", "ASM", "BASIC", "CMDR", "TED", "TAS"];
    while (labels.length < height + 3) labels.push("VOL" + labels.length);
    const image = tcCard(labels.map((label, i) => ({ label, geometry: "G2M", mount: ["A", "B"][i] })));
    const m = boot(image, { matrix: true, ...opts });
    launch(m);
    const before = screen(m);
    const check = (top, cursor) => {
      const want = labels.slice(top, top + height).map((label, r) => {
        const i = r + top;
        return pick(i === cursor ? ">" : " ", ["A", "B"][i], label, ["Left", "Right"][i]).trimEnd();
      });
      assert.deepEqual(dialogue(m, true), want);
    };
    hit(m, F7);
    check(0, 0);
    hit(m, KEY.DOWN, KEY.CTRL);
    check(3, height);
    hit(m, KEY.RIGHT, KEY.CTRL);
    check(3, height + 2);
    hit(m, KEY.LEFT, KEY.CTRL);
    check(0, 0);
    hit(m, KEY.ESC);
    assert.deepEqual(screen(m), before);
    hit(m, F7);
    hit(m, KEY.DOWN);
    hit(m, KEY.ENTER);
    hit(m, F7);
    assert.match(dialogue(m, true)[0], /^>B:WORK +Both$/);
    hit(m, F7);
    assert.equal(m.read(tcSym("PAGE")), height - 2);
  });
}
