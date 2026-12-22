import { tecos } from "../tools/platform.mjs";
// KG-TC4A: Commander's verified single copy. CMDR.COM, built by TAS, on
// the ROM's LCD console with the matrix keyboard. C names the file or count
// and both volumes and copies at once: the marked files, or the current one.
// On one volume it asks for a name and refuses the source's own. It refuses
// a read-only destination, a changed source or volume and an existing
// scratch name with nothing written. A name already on
// the destination, hidden or not, asks Replace: Y replaces it, N keeps it and
// goes on, Escape stops. A copy goes to NAME.$$$, is closed, flushed, compared
// record by record with both ends of file and only then renamed, a replaced
// file deleted between the two. Rejected card writes at every stage of a small
// copy and at the extent, close and rename stages of a three-extent one, a
// full volume, a full directory and a failed source read leave the source and
// unrelated files intact and name any NAME.$$$ or split name that remains. The
// other panel keeps its marks and cursor by name. Cards are compared on the
// host and again after a reset. Emulator evidence: hardware remains separate.
// Each test prints its measured costs as a "TC cost" line.

import { test } from "node:test";
import assert from "node:assert/strict";
const { dirBlocks } = await tecos("test/lib/coalesce.mjs");
const { volume } = await tecos("test/lib/fixtures.mjs");
import { hit, KEY, bytes, cardWrites, enter, settle, failReads, launch, measure, noteRow, press, queueKey, quit, rows, tcCard, tcMachine, tcSym, waiting } from "./lib/tc.mjs";

const F5 = KEY.COPY;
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

/**
 * Queue the command key CH and run until TC waits again. A long copy reads no
 * keys, so the key goes up once Tecos has it and its release is not waited for.
 */
function op(m, ch) {
  queueKey(m, ch);
  m.runUntil(() => (m.pumpInput(), m.pending.length === 0 && waiting(m)), 1_000_000_000, `TC after ${JSON.stringify(ch)}`);
}

const f5 = (m) => op(m, F5);

/** C on M, with the copy's costs up to its note or its Replace question. */
const copy = (m) => measure(m, () => f5(m));

/** The LCD as TC starts on the first file of the operation F runs. */
function during(m, f) {
  const step = m.step.bind(m), at = tcSym("OPONE");
  let seen;
  m.step = () => {
    if (m.pc === at) seen ??= rows(m);
    return step();
  };
  try {
    f();
  } finally {
    m.step = step;
  }
  return seen;
}

/** The Replace question for NAME on B:. */
const replace = (name) => [`Replace ${name}`.padEnd(20), "on   B:WORK".padEnd(20), "".padEnd(20), "Y yes  N no".padEnd(20)];
const OLD = data(256, 9);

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

test("C shows the file or count and both volumes while it copies at once, the mark before the cursor", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  let t;
  let shown = during(m, () => (t = copy(m)));
  cost("C at once on EMPTY.DAT", t);
  assert.deepEqual(shown, ["Copy EMPTY.DAT".padEnd(20), "from A:SYSTEM".padEnd(20), "to   B:WORK".padEnd(20), "".padEnd(20)], "shown while it runs");
  assert.equal(rows(m)[3], note("Copied"), "no Enter asked for");
  assert.deepEqual(Object.keys(filesOf(image)).sort(), ["EMPTY.DAT", "KEEP.DAT"]);
  press(m, KEY.LEFT, KEY.CTRL);
  press(m, KEY.DOWN);
  press(m, KEY.SPACE); // NOTE marked, the cursor on BIN
  shown = during(m, () => f5(m));
  assert.equal(shown[0], "Copy NOTE.TXT".padEnd(20), "the mark, not the cursor");
  assert.equal(rows(m)[3], note("Copied"));
  assert.deepEqual(marks(m, 0), [], "the copied file unmarked");
  assert.deepEqual(Object.keys(filesOf(image)).sort(), ["EMPTY.DAT", "KEEP.DAT", "NOTE.TXT"]);
  press(m, KEY.SPACE);
  press(m, KEY.SPACE); // BIN and BIG marked
  assert.deepEqual(marks(m, 0), [2, 3]);
  shown = during(m, () => f5(m));
  assert.deepEqual(shown, ["Copy 2 files".padEnd(20), "from A:SYSTEM".padEnd(20), "to   B:WORK".padEnd(20), "".padEnd(20)], "a batch of two");
  assert.equal(rows(m)[3], noteRow("Copied", "2/2"));
  assert.deepEqual(marks(m, 0), [], "both unmarked");
  const b = filesOf(image);
  for (const [n, bytes] of Object.entries(SOURCE)) assert.ok(b[n].equals(Buffer.from(bytes)), `B:${n} on the card`);
  intact(image);
  quit(m);
});

test("C copies empty, text, binary and three-extent files, verified on the host and after a reset", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.SPACE); // KEEP.DAT marked on B:, the cursor on it
  press(m, KEY.TAB);
  for (const [i, n] of Object.keys(SOURCE).entries()) {
    press(m, KEY.LEFT, KEY.CTRL); // Home
    for (let k = 0; k < i; k += 1) press(m, KEY.DOWN);
    if (n === "BIN.DAT") press(m, KEY.SPACE); // marked, the cursor on BIG.DAT
    const t = copy(m);
    cost(`C copy of ${n} (${sizes[n]} bytes)`, t);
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

test("C refuses the same volume, a scratch name, a read-only volume and a changed source with nothing written", () => {
  const cases = [
    ["Exists", { files: { "KEEP.DAT": KEEP, "EMPTY.$$$": bytes(1) } }],
    ["Read-only", { readOnly: true, files: { "KEEP.DAT": KEEP, "EMPTY.DAT": bytes(1) } }],
    ["Read-only", { readOnly: true }],
  ];
  for (const [want, b] of cases) {
    const image = card(b);
    const m = tcMachine(image);
    launch(m);
    const before = image.slice();
    const w = cardWrites(m);
    const t = copy(m);
    cost(`C refused: ${want}`, t);
    assert.equal(rows(m)[3], note(want), JSON.stringify(b));
    assert.equal(w.blocks.length, 0, `${want}: nothing written`);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  }
  const one = tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: SOURCE }]);
  const oneBefore = one.slice();
  let m = tcMachine(one);
  launch(m);
  const oneW = cardWrites(m);
  copy(m);
  assert.equal(rows(m)[0], "Copy EMPTY.DAT".padEnd(20), "one volume in both panels asks for a name");
  hit(m, KEY.ENTER);
  assert.equal(rows(m)[3], note("Same file"), "the source's own name on one volume");
  assert.equal(oneW.blocks.length, 0, "Same file: nothing written");
  assert.ok(Buffer.from(one).equals(Buffer.from(oneBefore)));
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
  // A name left asks before it is replaced, and N keeps it.
  const t = measure(m, () => {
    f5(m);
    if (!(name in b)) return;
    assert.deepEqual(rows(m), replace(name), "a name left asks first");
    hit(m, "n");
  });
  if (scratch in b || name in b) {
    assert.equal(rows(m)[3], note(name in b ? "Cancelled" : "Exists"), "no claim on what was left");
    assert.equal(t.writes, 0);
  } else {
    assert.equal(rows(m)[3], note(retry), "the retry");
    if (retry === "Copied") assert.ok(filesOf(image)[name].equals(Buffer.from(SOURCE[name])));
  }
  intact(image);
  return { left, check, split };
}

test("C with block writes refused from each write of a small copy leaves the source, names what is left and retries", () => {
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

test("C on three extents with writes refused at each directory write, the extents, the close and each rename, names what is left", () => {
  const clean = refused("BIG.DAT", Infinity);
  cost("C copy of BIG.DAT, marked", clean.t);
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

test("C onto a full volume or a full directory leaves the source and names what is left", () => {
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

test("C stops on a refused source read, and the other panel keeps its marks and cursor by name when the copy takes an earlier slot", () => {
  let image = card();
  let m = tcMachine(image);
  launch(m);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN); // BIG.DAT
  const rd = failReads(m, (n) => n === 20);
  f5(m);
  rd.heal();
  assert.ok(rd.failed > 0, "a read refused");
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
  cost("C copy of EMPTY.DAT with B: read again", t);
  assert.equal(rows(m)[3], note("Copied"));
  assert.equal(names(m, 1)[2], "EMPTY.DAT", "the copy in A2's slot");
  assert.deepEqual(marks(m, 1).map((i) => names(m, 1)[i]), before.marks);
  assert.equal(names(m, 1)[panel(m, 1).cursor], before.cursor);
  intact(image);
});

const fullDirectory = () => Object.fromEntries(Array.from({ length: 512 }, (_, i) => [i + ".DAT", new Uint8Array(0)]));

test("C review: software protection survives a refusal and retry", () => {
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

test("C review: the mark count cannot wrap at 256, 257 or 512, and the screen and the note show it", () => {
  // A: is read-only, so each batch stops at its first file with the count shown and nothing copied.
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", readOnly: true, files: SOURCE },
    { geometry: "G8M", label: "WORK", mount: "B", files: fullDirectory() },
  ]);
  const m = tcMachine(image);
  launch(m);
  const w = cardWrites(m);
  press(m, KEY.TAB);
  assert.equal(names(m, 1).length, 512);
  for (const count of [256, 257, 512]) {
    // Isolate the counter from the cost of hundreds of matrix inputs.
    for (let i = 0; i < 64; i++) m.write(tcSym("MRK1") + i, (1 << Math.max(0, Math.min(8, count - i * 8))) - 1);
    const shown = during(m, () => f5(m));
    assert.equal(shown[0], `Copy ${count} files`.padEnd(20));
    assert.equal(rows(m)[3], noteRow("Read-only", `0/${count}`));
    assert.equal(marks(m, 1).length, count);
  }
  assert.equal(w.blocks.length, 0, "nothing written");
  quit(m);
});

test("C review: an existing dollar extension is distinct from the scratch file", () => {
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

test("C rejects a mismatched final byte before publishing a copy", () => {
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

test("C asks before replacing an existing or hidden name, and N or Escape writes nothing", () => {
  for (const old of [OLD, { bytes: OLD, system: true }]) {
    const image = card({ files: { "KEEP.DAT": KEEP, "NOTE.TXT": old } });
    const m = tcMachine(image);
    launch(m);
    press(m, KEY.DOWN); // NOTE.TXT
    const before = image.slice();
    const w = cardWrites(m);
    const t = copy(m);
    cost("C to its Replace question", t);
    assert.deepEqual(rows(m), replace("NOTE.TXT"));
    assert.equal(t.bdos[22], undefined, "no make before the answer");
    hit(m, KEY.ESC);
    assert.equal(rows(m)[3], note("Cancelled"), "Escape");
    f5(m);
    assert.deepEqual(rows(m), replace("NOTE.TXT"), "asked again");
    hit(m, "n");
    assert.equal(rows(m)[3], note("Cancelled"), "N");
    assert.equal(w.blocks.length, 0, "nothing written");
    assert.ok(Buffer.from(image).equals(Buffer.from(before)), "the card unchanged");
    quit(m);
  }
});

test("C with Y replaces a file once its copy is verified: the new bytes, no scratch left, on the host and after a reset", () => {
  const image = card({ files: { "KEEP.DAT": KEEP, "NOTE.TXT": OLD, "BIN.DAT": { bytes: OLD, system: true }, "BIG.DAT": data(200 * 128, 9) } });
  const m = tcMachine(image);
  launch(m);
  const bdos = m.read(6) | (m.read(7) << 8);
  for (const n of ["NOTE.TXT", "BIN.DAT", "BIG.DAT"]) {
    const scratch = n.split(".")[0] + ".$$$";
    press(m, KEY.LEFT, KEY.CTRL);
    for (let k = 0; k < Object.keys(SOURCE).indexOf(n); k += 1) press(m, KEY.DOWN);
    f5(m);
    assert.deepEqual(rows(m), replace(n));
    // At the delete of the old file the scratch copy is whole on the card.
    const step = m.step.bind(m);
    let deletes = 0;
    m.step = () => {
      if (m.pc === bdos && m.cpu.cpu.c === 19) {
        deletes += 1;
        const b = filesOf(image);
        assert.ok(b[scratch]?.equals(Buffer.from(SOURCE[n])), `${scratch} whole before the delete`);
        assert.ok(n in b, `${n} still there before the delete`);
      }
      return step();
    };
    const t = measure(m, () => op(m, KEY.YES));
    m.step = step;
    cost(`C replacing ${n} (${sizes[n]} bytes)`, t);
    assert.equal(rows(m)[3], note("Copied"), n);
    assert.equal(deletes, 1, "one delete, of the old file");
    assert.equal(t.bdos[23], 1, "one rename");
    assert.ok(tcSym("STKTOP") - t.sp <= 64, "within TC's stack");
    assert.ok(filesOf(image)[n].equals(Buffer.from(SOURCE[n])), `B:${n} replaced on the card`);
    assert.equal(filesOf(image)[scratch], undefined, "no scratch left");
  }
  intact(image);
  quit(m);
  reboot(m);
  press(m, KEY.TAB);
  assert.deepEqual(new Set(names(m, 1)), new Set(["KEEP.DAT", "NOTE.TXT", "BIN.DAT", "BIG.DAT"]), "B: after a reset");
  const b = filesOf(image);
  for (const n of ["NOTE.TXT", "BIN.DAT", "BIG.DAT"]) assert.ok(b[n].equals(Buffer.from(SOURCE[n])), `B:${n} after a reset`);
  intact(image);
});

test("C on a batch of three whose middle name exists: N goes on, Y replaces and Escape stops with the rest marked", () => {
  const start = () => {
    const image = card({ files: { "KEEP.DAT": KEEP, "NOTE.TXT": OLD } });
    const m = tcMachine(image);
    launch(m);
    press(m, KEY.SPACE);
    press(m, KEY.SPACE);
    press(m, KEY.SPACE); // EMPTY, NOTE and BIN marked
    const shown = during(m, () => f5(m));
    assert.equal(shown[0], "Copy 3 files".padEnd(20));
    assert.deepEqual(rows(m), replace("NOTE.TXT"), "asked at the second file");
    assert.deepEqual(Object.keys(filesOf(image)).sort(), ["EMPTY.DAT", "KEEP.DAT", "NOTE.TXT"], "the first copied");
    return { image, m };
  };
  const old = Buffer.from(OLD), fresh = Buffer.from(SOURCE["NOTE.TXT"]);

  let { image, m } = start();
  hit(m, "n");
  assert.equal(rows(m)[3], noteRow("Copied", "2/3"), "N: the kept file not counted");
  assert.deepEqual(marks(m, 0), [1], "NOTE.TXT still marked");
  assert.ok(filesOf(image)["NOTE.TXT"].equals(old), "B:NOTE.TXT kept");
  assert.ok(filesOf(image)["BIN.DAT"].equals(Buffer.from(SOURCE["BIN.DAT"])), "the third copied");
  intact(image);
  quit(m);

  ({ image, m } = start());
  op(m, KEY.YES);
  assert.equal(rows(m)[3], noteRow("Copied", "3/3"), "Y");
  assert.deepEqual(marks(m, 0), []);
  assert.ok(filesOf(image)["NOTE.TXT"].equals(fresh), "B:NOTE.TXT replaced");
  assert.deepEqual(Object.keys(filesOf(image)).sort(), ["BIN.DAT", "EMPTY.DAT", "KEEP.DAT", "NOTE.TXT"], "no scratch left");
  intact(image);
  quit(m);

  ({ image, m } = start());
  const w = cardWrites(m);
  hit(m, KEY.ESC);
  assert.equal(rows(m)[3], noteRow("Cancelled", "1/3"), "Escape");
  assert.deepEqual(marks(m, 0), [1, 2], "NOTE.TXT and BIN.DAT still marked");
  assert.equal(w.blocks.length, 0, "nothing written after Escape");
  assert.ok(filesOf(image)["NOTE.TXT"].equals(old), "B:NOTE.TXT kept");
  assert.deepEqual(Object.keys(filesOf(image)).sort(), ["EMPTY.DAT", "KEEP.DAT", "NOTE.TXT"]);
  intact(image);
  quit(m);
});

test("C with N for every file of a batch says Cancelled with none counted and writes nothing", () => {
  const image = card({ files: { "KEEP.DAT": KEEP, "EMPTY.DAT": OLD, "NOTE.TXT": OLD } });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.SPACE);
  press(m, KEY.SPACE); // EMPTY and NOTE marked
  const before = image.slice();
  const w = cardWrites(m);
  f5(m);
  assert.deepEqual(rows(m), replace("EMPTY.DAT"));
  hit(m, "n");
  assert.deepEqual(rows(m), replace("NOTE.TXT"));
  hit(m, "n");
  assert.equal(rows(m)[3], noteRow("Cancelled", "0/2"));
  assert.deepEqual(marks(m, 0), [0, 1], "both marks kept");
  assert.equal(w.blocks.length, 0);
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  quit(m);
});

test("C with N on the one marked file says Cancelled, keeps its mark and writes nothing", () => {
  const image = card({ files: { "KEEP.DAT": KEEP, "NOTE.TXT": OLD } });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.DOWN);
  press(m, KEY.SPACE); // NOTE marked, the cursor on BIN
  const before = image.slice();
  const w = cardWrites(m);
  f5(m);
  assert.deepEqual(rows(m), replace("NOTE.TXT"));
  hit(m, "n");
  assert.equal(rows(m)[3], note("Cancelled"), "nothing was copied");
  assert.deepEqual(marks(m, 0), [1], "the mark kept");
  assert.equal(w.blocks.length, 0);
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  quit(m);
});

test("C onto a read-only file says Read-only without a question and leaves it, the source and no scratch", () => {
  const image = card({ files: { "KEEP.DAT": KEEP, "NOTE.TXT": { bytes: OLD, readOnly: true } } });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.DOWN);
  const w = cardWrites(m);
  const t = measure(m, () => f5(m));
  cost("C refused by a read-only file", t);
  assert.equal(rows(m)[3], note("Read-only"));
  assert.equal(w.blocks.length, 0, "nothing written and no question");
  assert.notEqual(rows(m)[2].slice(0, 5), "Left ", "no scratch named");
  assert.equal(t.bdos[23], undefined, "no rename");
  const check = () => {
    assert.deepEqual(Object.keys(filesOf(image)).sort(), ["KEEP.DAT", "NOTE.TXT"], "no scratch left");
    assert.ok(filesOf(image)["NOTE.TXT"].equals(Buffer.from(OLD)), "the old file intact");
    assert.ok(volume(image, "B").list().find((f) => f.name === "NOTE.TXT").readOnly, "still read-only");
    intact(image);
  };
  check();
  quit(m);
  reboot(m);
  check();
});

test("C replacing a file with a later entry read-only keeps the whole copy under its scratch name and says Split name", () => {
  const image = card({ files: { "KEEP.DAT": KEEP, "BIG.DAT": data(200 * 128, 9) } });
  const v = volume(image, "B"), { entries } = v.find("BIG.DAT");
  assert.equal(entries.length, 2, "two directory entries");
  v.entry(entries[1].index)[9] |= 0x80; // T1 on the second alone
  const m = tcMachine(image);
  launch(m);
  for (let k = 0; k < Object.keys(SOURCE).indexOf("BIG.DAT"); k += 1) press(m, KEY.DOWN);
  f5(m);
  assert.deepEqual(rows(m), replace("BIG.DAT"), "its first entry is writable");
  op(m, KEY.YES);
  assert.equal(rows(m)[3], note("Split name"));
  assert.equal(rows(m)[2], "Left  B:BIG.$$$".padEnd(20));
  const left = volume(image, "B");
  assert.equal(left.find("BIG.DAT").entries.length, 1, "the BDOS deleted the first entry before it refused the second");
  assert.ok(Buffer.from(left.read("BIG.$$$")).equals(Buffer.from(SOURCE["BIG.DAT"])), "the copy whole on the card");
  assert.ok(filesOf(image, "A")["BIG.DAT"].equals(Buffer.from(SOURCE["BIG.DAT"])), "the source whole");
});

/** C then Y on BIN.DAT over an old B:BIN.DAT with block writes refused from the Nth, and the writes before the delete and the rename. */
function replaced(n) {
  const image = card({ files: { "KEEP.DAT": KEEP, "BIN.DAT": OLD } });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN); // BIN.DAT
  f5(m);
  assert.deepEqual(rows(m), replace("BIN.DAT"));
  const bdos = m.read(6) | (m.read(7) << 8);
  const w = cardWrites(m, n);
  const step = m.step.bind(m);
  const stage = {};
  m.step = () => {
    if (m.pc === bdos && (m.cpu.cpu.c === 19 || m.cpu.cpu.c === 23)) stage[m.cpu.cpu.c] ??= w.blocks.length;
    return step();
  };
  op(m, KEY.YES);
  m.step = step;
  return { image, m, w, stage, r: rows(m) };
}

test("C replacing a file with block writes refused from each write leaves the old file or a whole copy, never neither", () => {
  const name = "BIN.DAT", scratch = "BIN.$$$", fresh = Buffer.from(SOURCE[name]), old = Buffer.from(OLD);
  /** What B: holds for NAME: the old file, the new one under its name or the whole scratch copy. */
  const has = (image) => {
    let b;
    try {
      b = filesOf(image);
    } catch {
      return [];
    }
    return [b[name]?.equals(old) && "old", b[name]?.equals(fresh) && "new", b[scratch]?.equals(fresh) && "scratch"].filter(Boolean);
  };
  const clean = replaced(Infinity);
  assert.equal(clean.r[3], note("Copied"));
  const dir = dirBlocks(clean.image, "B");
  console.log(`TC cost replace of BIN.DAT block writes: ${clean.w.blocks.map((blk) => (dir.has(blk) ? "D" : "d")).join("")}, the delete from ${clean.stage[19]}, the rename from ${clean.stage[23]}`);
  assert.ok(clean.stage[19] < clean.stage[23] && clean.stage[23] < clean.w.blocks.length, "the delete and the rename each write");
  const outcomes = [];
  for (let n = 0; n < clean.w.blocks.length; n += 1) {
    const { image, m, w, r } = replaced(n);
    assert.notEqual(r[3], note("Copied"), `refused from write ${n}`);
    const at = has(image);
    assert.ok(at.length > 0, `refused from ${n}: the old file or a whole copy on the card`);
    if (n <= clean.stage[19]) assert.ok(at.includes("old"), `refused from ${n}: the old file until its delete is written`);
    w.heal();
    quit(m); // the warm boot retries what the card refused
    m.reset();
    m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
    const after = has(image);
    assert.ok(after.length > 0, `refused from ${n}: the old file or a whole copy after a reset`);
    intact(image);
    outcomes.push(`${n}:${r[3].trim()}|${r[2].trim()}|${at.join("+")}>${after.join("+")}`);
  }
  console.log(`TC cost replace of BIN.DAT refusal outcomes: ${outcomes.join(", ")}`);
  assert.ok(outcomes.some((o) => !o.split("|")[2].split(">")[1].includes("old")), "a refusal after the old file went");
});

test("C replacing a file with a write refused before the rename says Write fail, not Split name, of the old file", () => {
  const clean = replaced(Infinity);
  // The make of BIN.$$$, then its close: the old file is whole and no rename has begun.
  for (const n of [0, clean.stage[19] - 1]) {
    const { image, r } = replaced(n);
    assert.ok(filesOf(image)["BIN.DAT"].equals(Buffer.from(OLD)), "the old file whole");
    assert.equal(r[3], note("Write fail"), `refused from write ${n}`);
  }
});
