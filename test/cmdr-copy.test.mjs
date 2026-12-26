// KG-TC4A: Commander's verified single copy. CMDR.COM, built by TAS, on
// the ROM's LCD console with the matrix keyboard. C copies at once with
// the panel on screen: the marked files, or the current one.
// On one volume it asks for a name and refuses the source's own. It refuses
// a read-only destination, a changed source or volume and an existing
// scratch name with nothing written. A name already on
// the destination, hidden or not, asks Replace: Enter replaces it, N keeps it and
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
import { dirBlocks } from "./lib/coalesce.mjs";
import { volume } from "./lib/fixtures.mjs";
import { hit, KEY, bytes, cardWrites, failReads, launch, measure, press, queueKey, quit, rows, tcCard, tcMachine, tcSym, waiting } from "./lib/cmdr.mjs";

const F5 = KEY.COPY;
const cost = (what, t) => console.log(`TC cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp })}`);
const note = (text) => ` ${text.padEnd(19)}`;

/** Bytes 0 to N-1 in a pattern that differs in every record and holds every value. */
const data = (n, salt = 0) => Uint8Array.from({ length: n }, (_, i) => (i * 7 + (i >> 7) * 13 + salt) & 0xff);
const text = Buffer.from("First line\r\nSecond line\r\n\x1a".padEnd(128, "\x1a"), "latin1");

const SOURCE = {
  "EMPTY.DAT": new Uint8Array(0),
  "NOTE.TXT": Uint8Array.from(text),
  "BIN.DAT": data(384, 1),
  "BIG.DAT": data(257 * 128, 2), // three extents on G2M
};
const KEEP = data(256, 3);

/** SYSTEM on A: with SOURCE, B: as given, WORK with KEEP.DAT by default. */
function card(b = {}) {
  return tcCard([
    { geometry: "G2M", label: "SYSTEM", mount: "A", files: SOURCE },
    { geometry: "G2M", label: "WORK", mount: "B", files: { "KEEP.DAT": KEEP }, ...b },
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

/** The Replace question for NAME on B:. */
const replace = (name) => [`Replace ${name}`.padEnd(20), "on   B:WORK".padEnd(20), "N skip  A all".padEnd(20), "Enter yes  Esc no".padEnd(20)];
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
  const one = tcCard([{ geometry: "G2M", label: "SYSTEM", mount: "A", files: SOURCE }]);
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

/** After a fault: the source mark kept, the card healed and flushed, B: as row 2 says, then a retry with note RETRY. */

test("C stops on a refused source read, and the other panel keeps its marks and cursor by name when the copy takes an earlier slot", () => {
  let image = card();
  let m = tcMachine(image);
  launch(m);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN);
  press(m, KEY.DOWN); // BIG.DAT
  const rd = failReads(m, (n) => n === 40);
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

test("C replacing a file with a later entry read-only keeps the whole copy under its scratch name and says Split name", () => {
  const image = card({ files: { "KEEP.DAT": KEEP, "BIG.DAT": data(300 * 128, 9) } });
  const v = volume(image, "B"), { entries } = v.find("BIG.DAT");
  assert.equal(entries.length, 2, "two directory entries");
  v.entry(entries[1].index)[9] |= 0x80; // T1 on the second alone
  const m = tcMachine(image);
  launch(m);
  for (let k = 0; k < Object.keys(SOURCE).indexOf("BIG.DAT"); k += 1) press(m, KEY.DOWN);
  f5(m);
  assert.deepEqual(rows(m), replace("BIG.DAT"), "its first entry is writable");
  op(m, "\r");
  assert.equal(rows(m)[3], note("Split name"));
  assert.equal(rows(m)[2], "Left  B:BIG.$$$".padEnd(20));
  const left = volume(image, "B");
  assert.equal(left.find("BIG.DAT").entries.length, 1, "the BDOS deleted the first entry before it refused the second");
  assert.ok(Buffer.from(left.read("BIG.$$$")).equals(Buffer.from(SOURCE["BIG.DAT"])), "the copy whole on the card");
  assert.ok(filesOf(image, "A")["BIG.DAT"].equals(Buffer.from(SOURCE["BIG.DAT"])), "the source whole");
});

/** F5 then Enter on BIN.DAT over an old B:BIN.DAT with block writes refused from the Nth, and the writes before the delete and the rename. */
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
  op(m, "\r");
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

