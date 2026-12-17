// KG-TC4A: Tec Commander's verified single copy. TC.COM, built by TAS, on
// the ROM's LCD console with the matrix keyboard. F5 names the file and both
// volumes and waits for Enter or Escape. It copies the one marked file, or the
// current one, declines more than one mark and refuses the same volume, a
// read-only destination, a changed source or volume and any existing name or
// scratch name, hidden ones too, with nothing written. A copy goes to
// NAME.$$$, is closed, flushed, compared record by record with both ends of
// file and only then renamed. Rejected card writes at every stage of a small
// copy and at the extent, close and rename stages of a three-extent one, a
// full volume, a full directory and a failed source read leave the source and
// unrelated files intact and name any NAME.$$$ or split name that remains. The
// other panel keeps its marks and cursor by name. Cards are compared on the
// host and again after a reset. Emulator evidence: hardware remains separate.
// Each test prints its measured costs as a "TC cost" line.

import { test } from "node:test";
import assert from "node:assert/strict";
import { dirBlocks } from "./lib/coalesce.mjs";
import { volume } from "./lib/fixtures.mjs";
import { KEY, bytes, enter, settle, failReads, launch, measure, press, quit, rows, tcCard, tcMachine, tcSym, waiting } from "./lib/tc.mjs";

const F5 = 0x18; // Fn with 5
const row = (mark, name, size) => `${mark}${name.padEnd(12)} ${String(size).padStart(6)}`;
const cost = (what, t) => console.log(`TC cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp })}`);
const note = (text) => ` ${text.padEnd(19)}`;

/** Bytes 0 to N-1 in a pattern that differs in every record and holds every value. */
const data = (n, salt = 0) => Uint8Array.from({ length: n }, (_, i) => (i * 7 + (i >> 7) * 13 + salt) & 0xff);
const text = Buffer.from("First line\r\nSecond line\r\n\x1a".padEnd(128, "\x1a"), "latin1");

const SOURCE = {
  "EMPTY.DAT": new Uint8Array(0),
  "NOTE.TXT": Uint8Array.from(text),
  "BIN.DAT": data(384, 1),
  "BIG.DAT": data(257 * 128, 2), // three extents on G1M
};
const sizes = { "EMPTY.DAT": 0, "NOTE.TXT": 128, "BIN.DAT": 384, "BIG.DAT": 32896 };
const KEEP = data(256, 3);

/** SYSTEM on A: with SOURCE, B: as given, WORK with KEEP.DAT by default. */
function card(b = {}) {
  return tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: SOURCE },
    { geometry: "G1M", label: "WORK", mount: "B", files: { "KEEP.DAT": KEEP }, ...b },
  ]);
}

/** Like press, with room for a long copy. */
function hit(m, key, mod) {
  const kblast = m.sym("KBLAST");
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, true);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
  m.runUntil(() => m.read(kblast) === key, 50_000_000, `key ${key}`);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, false);
  m.runUntil(() => waiting(m), 1_000_000_000, `TC after key ${key}`);
}

const f5 = (m) => hit(m, F5, KEY.FN);

/** F5 then Enter on M, with the copy's costs. */
function copy(m) {
  f5(m);
  return measure(m, () => hit(m, KEY.ENTER));
}

/** Panel N's marked files, from its 64-byte map. */
function marks(m, n) {
  const at = tcSym(n ? "MRK1" : "MRK0"), out = [];
  for (let i = 0; i < 512; i += 1) if (m.read(at + (i >> 3)) & (1 << (i & 7))) out.push(i);
  return out;
}

/** Panel N's cursor and top row. */
function panel(m, n) {
  const base = tcSym(n ? "PAN1" : "PAN0");
  const w = (o) => m.read(base + o) | (m.read(base + o + 1) << 8);
  return { cursor: w(tcSym("PCUR")), top: w(tcSym("PTOP")) };
}

/** Panel N's file names in listed order. */
function names(m, n) {
  const base = tcSym(n ? "PAN1" : "PAN0");
  const count = m.read(base + tcSym("PCNT")) | (m.read(base + tcSym("PCNT") + 1) << 8);
  const tab = m.read(base + tcSym("PTAB")) | (m.read(base + tcSym("PTAB") + 1) << 8);
  return Array.from({ length: count }, (_, i) => {
    const raw = String.fromCharCode(...Array.from({ length: 11 }, (_, k) => m.read(tab + 14 * i + k)));
    const ext = raw.slice(8).trim();
    return raw.slice(0, 8).trim() + (ext ? `.${ext}` : "");
  });
}

/**
 * The card's block writes from here on, refused from the Nth (0 first) as
 * the card refuses them: each logged by its 512-byte block, with heal().
 */
function cardWrites(m, from = Infinity) {
  const sd = m.sd;
  const commit = sd.commitWrite.bind(sd);
  const t = { blocks: [], refused: 0, heal: () => (sd.commitWrite = commit) };
  sd.commitWrite = () => {
    const n = t.blocks.push(sd.writeState.start / 512) - 1;
    if (n < from) return commit();
    t.refused += 1;
    sd.writeState = null;
    sd.pendingResponse = [0x0d, 0xff];
    sd.delayBytes = 1;
  };
  return t;
}

/** B:'s files on the host, each name with its bytes. */
const filesOf = (image, drive = "B") => {
  const v = volume(image, drive);
  return Object.fromEntries(v.list().map((f) => [f.name, Buffer.from(v.read(f.name))]));
};

/** A's and B's checks on the host: consistent, SOURCE and KEEP.DAT intact. */
function intact(image) {
  for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), [], `${d}: consistent`);
  const a = filesOf(image, "A");
  for (const [n, b] of Object.entries(SOURCE)) assert.ok(a[n].equals(Buffer.from(b)), `A:${n} intact`);
  assert.ok(filesOf(image)["KEEP.DAT"].equals(Buffer.from(KEEP)), "B:KEEP.DAT intact");
}

/** Reset M, run to the prompt and start TC again. */
function reboot(m) {
  m.reset();
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
  launch(m);
}

test("F5 names the file and both volumes, Escape writes nothing and more than one mark is declined", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  const w = cardWrites(m);
  const before = image.slice();
  const ask = measure(m, () => f5(m));
  cost("F5 to its question", ask);
  assert.equal(ask.reads, 0, "no card read before Enter");
  assert.deepEqual(rows(m), ["Copy EMPTY.DAT".padEnd(20), "from A:SYSTEM".padEnd(20), "to   B:WORK".padEnd(20), "Enter yes  Esc no".padEnd(20)]);
  hit(m, KEY.ESC);
  assert.equal(rows(m)[3], note("Cancelled"));
  press(m, KEY.SPACE);
  press(m, KEY.SPACE); // EMPTY and NOTE marked
  f5(m);
  assert.equal(rows(m)[3], note("Many marks"), "batches wait for KG-TC4C");
  assert.deepEqual(marks(m, 0), [0, 1], "both marks kept");
  press(m, KEY.UP);
  press(m, KEY.SPACE); // NOTE unmarked: one mark, the cursor on BIN
  f5(m);
  assert.equal(rows(m)[0], "Copy EMPTY.DAT".padEnd(20), "the mark, not the cursor");
  hit(m, KEY.ESC);
  assert.equal(w.blocks.length, 0, "nothing written");
  assert.ok(Buffer.from(image).equals(Buffer.from(before)), "the card unchanged");
  quit(m);
});

test("F5 copies empty, text, binary and three-extent files, verified on the host and after a reset", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.SPACE); // KEEP.DAT marked on B:, the cursor on it
  press(m, KEY.TAB);
  for (const [i, n] of Object.keys(SOURCE).entries()) {
    press(m, KEY.LEFT, KEY.FN); // Home
    for (let k = 0; k < i; k += 1) press(m, KEY.DOWN);
    if (n === "BIN.DAT") press(m, KEY.SPACE); // marked, the cursor on BIG.DAT
    const t = copy(m);
    cost(`F5 copy of ${n} (${sizes[n]} bytes)`, t);
    assert.equal(rows(m)[3], note("Copied"), n);
    assert.equal(t.bdos[21] ?? 0, sizes[n] / 128, "one write a record");
    assert.ok(tcSym("STKTOP") - t.sp <= 64, "within TC's stack");
    assert.ok(filesOf(image)[n].equals(Buffer.from(SOURCE[n])), `B:${n} on the card`);
    assert.equal(filesOf(image)[n.split(".")[0] + ".$$$"], undefined, "no scratch left");
  }
  assert.deepEqual(marks(m, 0), [], "copied files unmarked");
  assert.deepEqual(marks(m, 1).map((i) => names(m, 1)[i]), ["KEEP.DAT"], "B:'s mark kept by name");
  assert.equal(names(m, 1)[panel(m, 1).cursor], "KEEP.DAT", "B:'s cursor kept by name");
  intact(image);
  quit(m);
  reboot(m);
  press(m, KEY.TAB);
  assert.deepEqual(new Set(names(m, 1)), new Set(["KEEP.DAT", ...Object.keys(SOURCE)]), "B: after a reset");
  const b = filesOf(image);
  for (const [n, bytes] of Object.entries(SOURCE)) assert.ok(b[n].equals(Buffer.from(bytes)), `B:${n} after a reset`);
  intact(image);
});

test("F5 refuses the same volume, an existing or hidden name, a scratch name, a read-only volume and a changed source with nothing written", () => {
  const cases = [
    ["Exists", { files: { "KEEP.DAT": KEEP, "EMPTY.DAT": bytes(1) } }],
    ["Exists", { files: { "KEEP.DAT": KEEP, "EMPTY.DAT": { bytes: bytes(1), system: true } } }],
    ["Exists", { files: { "KEEP.DAT": KEEP, "EMPTY.$$$": bytes(1) } }],
    ["Read-only", { readOnly: true }],
  ];
  for (const [want, b] of cases) {
    const image = card(b);
    const m = tcMachine(image);
    launch(m);
    const before = image.slice();
    const w = cardWrites(m);
    const t = copy(m);
    cost(`F5 refused: ${want}`, t);
    assert.equal(rows(m)[3], note(want), JSON.stringify(b));
    assert.equal(w.blocks.length, 0, `${want}: nothing written`);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  }
  const one = tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: SOURCE }]);
  let m = tcMachine(one);
  launch(m);
  copy(m);
  assert.equal(rows(m)[3], note("Same file"), "one volume in both panels");
  // The listed size, then the other panel's volume id, no longer the card's.
  for (const at of [tcSym("TAB0") + 13, tcSym("PAN1") + tcSym("PID")]) {
    const image = card();
    m = tcMachine(image);
    launch(m);
    const before = image.slice();
    m.write(at, m.read(at) ^ 1);
    const w = cardWrites(m);
    copy(m);
    assert.equal(rows(m)[3], note("Changed"));
    assert.equal(w.blocks.length, 0);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  }
});

/** Copy NAME from a fresh card with block writes refused from the Nth: the note, row 2, the blocks and the machine. */
function refused(name, n, b) {
  const image = card(b);
  const m = tcMachine(image);
  launch(m);
  const at = Object.keys(SOURCE).indexOf(name);
  for (let i = 0; i < at; i += 1) press(m, KEY.DOWN);
  press(m, KEY.SPACE);
  press(m, KEY.UP);
  press(m, KEY.UP); // NAME marked, the cursor on NOTE.TXT
  const w = cardWrites(m, n);
  const t = copy(m);
  return { image, m, w, t, rows: rows(m) };
}

/** After a fault: the source mark kept, the card healed and flushed, B: as row 2 says, then a retry with note RETRY. */
function settled(r, name, retry = "Copied") {
  const { image, m, w } = r;
  const scratch = name.split(".")[0] + ".$$$";
  const left = r.rows[2] === `Left  B:${scratch}`.padEnd(20);
  const check = r.rows[2] === `Check B:${scratch}`.padEnd(20);
  const split = r.rows[3] === note("Split name");
  const where = Object.keys(SOURCE).indexOf(name);
  assert.deepEqual(marks(m, 0), [where], "the failed selection kept");
  w.heal();
  quit(m); // the warm boot retries what the card refused
  m.reset();
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
  intact(image);
  const b = filesOf(image);
  if (!check) assert.equal(scratch in b, left, `${scratch} on the card as row 2 says`);
  if (split) assert.ok(name in b, `${name} for a split rename`);
  else if (!check) assert.ok(!(name in b), `${name} only for a split rename`);
  launch(m);
  for (let i = 0; i < where; i += 1) press(m, KEY.DOWN);
  const t = copy(m);
  if (scratch in b || name in b) {
    assert.equal(rows(m)[3], note("Exists"), "no claim on what was left");
    assert.equal(t.writes, 0);
  } else {
    assert.equal(rows(m)[3], note(retry), "the retry");
    if (retry === "Copied") assert.ok(filesOf(image)[name].equals(Buffer.from(SOURCE[name])));
  }
  intact(image);
  return { left, check, split };
}

test("F5 with block writes refused from each write of a small copy leaves the source, names what is left and retries", () => {
  const clean = refused("BIN.DAT", Infinity);
  assert.equal(clean.rows[3], note("Copied"));
  const dir = dirBlocks(clean.image, "B");
  const kinds = clean.w.blocks.map((blk) => (dir.has(blk) ? "D" : "d")).join("");
  console.log(`TC cost BIN.DAT block writes: ${kinds}`);
  const seen = new Set();
  for (let n = 0; n < clean.w.blocks.length; n += 1) {
    const r = refused("BIN.DAT", n);
    assert.notEqual(r.rows[3], note("Copied"), `refused from write ${n}`);
    const s = settled(r, "BIN.DAT");
    seen.add(`${r.rows[3].trim()}${s.left ? " +left" : ""}${s.check ? " +check" : ""}`);
  }
  console.log(`TC cost BIN.DAT refusal outcomes: ${[...seen].join(", ")}`);
});

test("F5 on three extents with writes refused at each directory write, the extents, the close and each rename, names what is left", () => {
  const clean = refused("BIG.DAT", Infinity);
  cost("F5 copy of BIG.DAT, marked", clean.t);
  const dir = dirBlocks(clean.image, "B");
  const at = clean.w.blocks.flatMap((blk, i) => (dir.has(blk) ? [i] : []));
  console.log(`TC cost BIG.DAT directory writes at: ${at.join(", ")} of ${clean.w.blocks.length}`);
  // Make, two extent changes, the close, then three rename writes.
  assert.ok(at.length >= 7, "every directory stage seen");
  const outcomes = [];
  for (const n of at) {
    const r = refused("BIG.DAT", n);
    console.log(`TC cost BIG.DAT refused from ${n}: ${r.rows[3].trim()} / ${r.rows[2].trim()}`);
    assert.notEqual(r.rows[3], note("Copied"), `refused from write ${n}`);
    const s = settled(r, "BIG.DAT");
    outcomes.push(`${n}:${r.rows[3].trim()}${s.left ? "+left" : ""}${s.check ? "+check" : ""}`);
  }
  console.log(`TC cost BIG.DAT refusal outcomes: ${outcomes.join(", ")}`);
  assert.ok(outcomes.some((o) => o.includes("Split name")), "a rename stopped part way");
});

test("F5 onto a full volume or a full directory leaves the source and names what is left", () => {
  // A volume with less room than BIG.DAT's 32,896 bytes.
  const fill = volume(card(), "B").freeBytes() - 16384 - 256;
  const full = refused("BIG.DAT", Infinity, { files: { "KEEP.DAT": KEEP, "FILL.DAT": bytes(fill) } });
  assert.equal(full.rows[3], note("Disk full"));
  assert.equal(full.rows[2], "Left  B:BIG.$$$".padEnd(20));
  settled(full, "BIG.DAT");
  // No entry for the make, then one entry and none for BIG.DAT's second extent.
  for (const [count, want, left] of [[255, "Dir full", false], [254, "Dir full", true]]) {
    const files = Object.fromEntries(Array.from({ length: count }, (_, i) => [`F${i}.DAT`, bytes(1)]));
    const r = refused("BIG.DAT", Infinity, { files: { "KEEP.DAT": KEEP, ...files } });
    assert.equal(r.rows[3], note(want));
    assert.equal(r.rows[2].startsWith("Left  B:BIG.$$$"), left);
    settled(r, "BIG.DAT", "Dir full");
  }
});

test("F5 stops on a refused source read, and the other panel keeps its marks and cursor by name when the copy takes an earlier slot", () => {
  let image = card();
  let m = tcMachine(image);
  launch(m);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN); // BIG.DAT
  f5(m);
  const rd = failReads(m, (n) => n === 20);
  hit(m, KEY.ENTER);
  rd.heal();
  assert.equal(rows(m)[3], note("Read error"));
  assert.equal(rows(m)[2], "Left  B:BIG.$$$".padEnd(20));
  intact(image);

  // B: with A1 to A6, A2 erased, so a new entry takes its slot.
  const six = Object.fromEntries(["A1", "A2", "A3", "A4", "A5", "A6"].map((n) => [`${n}.DAT`, bytes(128)]));
  image = card({ files: { "KEEP.DAT": KEEP, ...six } });
  volume(image, "B").erase("A2.DAT");
  m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN);
  press(m, KEY.SPACE); // A3
  press(m, KEY.DOWN);
  press(m, KEY.SPACE);
  press(m, KEY.SPACE); // A5 and A6, the cursor on A6
  press(m, KEY.UP); // A5
  press(m, KEY.TAB);
  const before = { marks: marks(m, 1).map((i) => names(m, 1)[i]), cursor: names(m, 1)[panel(m, 1).cursor] };
  const t = copy(m);
  cost("F5 copy of EMPTY.DAT with B: read again", t);
  assert.equal(rows(m)[3], note("Copied"));
  assert.equal(names(m, 1)[2], "EMPTY.DAT", "the copy in A2's slot");
  assert.deepEqual(marks(m, 1).map((i) => names(m, 1)[i]), before.marks);
  assert.equal(names(m, 1)[panel(m, 1).cursor], before.cursor);
  intact(image);
});

const fullDirectory = () => Object.fromEntries(Array.from({ length: 512 }, (_, i) => [i + ".DAT", new Uint8Array(0)]));

test("F5 review: software protection survives a refusal and retry", () => {
  const image = card({ geometry: "G8M", files: fullDirectory() }), original = image.slice();
  const m = tcMachine(image);
  enter(m);
  // Select B, protect it with BDOS 28 and reselect A before entering TC.
  const code = [0x1e, 1, 0x0e, 14, 0xcd, 5, 0, 0x0e, 28, 0xcd, 5, 0,
    0x1e, 0, 0x0e, 14, 0xcd, 5, 0, 0xc3, 0, 1];
  code.forEach((v, i) => m.write(0x80 + i, v));
  m.cpu.cpu.pc = 0x80;
  settle(m);
  assert.equal(m.read(m.sym("ROVEC")) & 2, 2);
  for (let i = 0; i < 2; i++) {
    const t = copy(m);
    assert.equal(rows(m)[3], note("Read-only"));
    assert.equal(t.writes, 0);
    assert.equal(t.bdos[22], undefined);
    assert.equal(m.read(m.sym("ROVEC")) & 2, 2);
  }
  const fault = failReads(m, () => true);
  press(m, KEY.TAB);
  fault.heal();
  assert.ok(fault.failed > 0);
  assert.equal(m.read(m.sym("ROVEC")) & 2, 0, "the failed scan reset B");
  press(m, KEY.TAB);
  const retry = copy(m);
  assert.equal(rows(m)[3], note("Read-only"), "entry protection survives BDOS 37");
  assert.equal(retry.writes, 0);
  assert.deepEqual(image, original);
  quit(m);
});

test("F5 review: the mark count cannot wrap at 256, 257 or 512", () => {
  const files = fullDirectory();
  const m = tcMachine(card({ geometry: "G8M", files }));
  launch(m);
  press(m, KEY.TAB);
  assert.equal(names(m, 1).length, 512);
  for (const count of [256, 257, 512]) {
    // Isolate the counter from the cost of hundreds of matrix inputs.
    for (let i = 0; i < 64; i++) m.write(tcSym("MRK1") + i, (1 << Math.max(0, Math.min(8, count - i * 8))) - 1);
    f5(m);
    assert.equal(rows(m)[3], note("Many marks"));
    assert.equal(marks(m, 1).length, count);
  }
  quit(m);
});

test("F5 review: an existing dollar extension is distinct from the scratch file", () => {
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "TEMP.$$$": KEEP } },
    { geometry: "G1M", label: "WORK", mount: "B" },
  ]);
  const m = tcMachine(image);
  launch(m);
  copy(m);
  assert.equal(rows(m)[3], note("Copied"));
  quit(m);
  assert.deepEqual(volume(image, "B").read("TEMP.$$$"), KEEP);
  assert.equal(volume(image, "B").list().length, 1);
});

test("F5 rejects a mismatched final byte before publishing a copy", () => {
  const image = card(), m = tcMachine(image);
  launch(m);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN);
  press(m, KEY.SPACE); // BIN.DAT marked, cursor elsewhere
  const step = m.step.bind(m), same = tcSym("SAME");
  let records = 0;
  // Fault in the comparison input, after BDOS has returned the data.
  m.step = () => {
    const cpu = m.cpu.cpu;
    if (m.pc === same && cpu.b === 128 && cpu.d === 0 && cpu.e === 128 && ++records === 3)
      m.write(0xff, m.read(0xff) ^ 1);
    return step();
  };
  const t = copy(m);
  m.step = step;
  assert.equal(records, 3);
  assert.equal(t.bdos[23], undefined);
  assert.equal(rows(m)[3], note("Bad copy"));
  assert.equal(rows(m)[2], "Left  B:BIN.$$$".padEnd(20));
  assert.deepEqual(marks(m, 0), [2]);
  quit(m);
  reboot(m);
  intact(image);
  assert.equal(filesOf(image)["BIN.DAT"], undefined);
  assert.ok(filesOf(image)["BIN.$$$"].equals(Buffer.from(SOURCE["BIN.DAT"])));
  quit(m);
});
