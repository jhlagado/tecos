import { tecos } from "../tools/platform.mjs";
// KG-TC4C: Commander's M move and its batches. CMDR.COM, built by TAS, on
// the ROM's LCD console with the matrix keyboard. M acts at once: it copies
// each file as C does and deletes the source only after the copy is verified,
// closed and flushed. It refuses the same volume and protection of either
// side with nothing written for that file, and asks before replacing a name
// already on the destination. Batches of C, M and Backspace show their count,
// stop on a failure, a failed read or a key and keep the rest marked. After every completed card write of a move at least one
// complete copy of each file is on the card, and a reset part way leaves it
// readable. Emulator evidence: hardware remains separate. Each test prints
// its measured costs as a "TC cost" line.

import { test } from "node:test";
import assert from "node:assert/strict";
const { dirBlocks } = await tecos("test/lib/coalesce.mjs");
const { volume } = await tecos("test/lib/fixtures.mjs");
import {
  queueKey, KEY, cardWrites, data, failReads, filesOf, hit, launch, marks, measure, names, noteRow, press, protect,
  quit, reboot, rows, state, tcCard, tcMachine, tcSym, waiting,
} from "./lib/tc.mjs";

const cost = (what, t) => console.log(`TC cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp })}`);

const SOURCE = {
  "BIG.DAT": data(257 * 128, 2), // three extents on G1M
  "BIN.DAT": data(384, 1),
  "EMPTY.DAT": new Uint8Array(0),
  "NOTE.TXT": data(128, 5),
};
const KEEP = data(256, 3);

function card(a = {}, b = {}) {
  return tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", ...a, files: { ...SOURCE, ...a.files } },
    { geometry: "G1M", label: "WORK", mount: "B", ...b, files: { "KEEP.DAT": KEEP, ...b.files } },
  ]);
}

/** Mark files NAMES of the active panel by name. */
function mark(m, list) {
  const n = names(m, 0);
  for (const x of list) {
    press(m, KEY.LEFT, KEY.CTRL);
    for (let k = 0; k < n.indexOf(x); k += 1) press(m, KEY.DOWN);
    press(m, KEY.SPACE);
  }
}

/** For every file of SOURCE a complete copy on A: or B: under its own name, and KEEP.DAT intact. */
function survives(image, list = Object.keys(SOURCE)) {
  const a = filesOf(image, "A"), b = filesOf(image, "B");
  assert.ok(b["KEEP.DAT"].equals(Buffer.from(KEEP)), "B:KEEP.DAT");
  for (const n of list) {
    const want = Buffer.from(SOURCE[n]);
    assert.ok(a[n]?.equals(want) || b[n]?.equals(want), `${n} complete on A: or B:`);
  }
}

/** A file's scratch name: NAME.$$$, or NAME.$$0 for a $$$ file. */
const scratchOf = (n) => `${n.split(".")[0]}.${n.endsWith(".$$$") ? "$$0" : "$$$"}`;

/**
 * The recovery rule for a name on both volumes after a move was cut short:
 * with its scratch name on B: only the source on A: is known whole. Without
 * it either may be, so a copy is read in full before the other is removed.
 */
function whole(image, list) {
  const a = filesOf(image, "A"), b = filesOf(image, "B");
  for (const n of list) {
    if (!(n in a) || !(n in b)) continue;
    const want = Buffer.from(SOURCE[n]);
    if (scratchOf(n) in b) assert.ok(a[n].equals(want), `${n}: the source is whole beside ${scratchOf(n)}`);
    else assert.ok(a[n].equals(want) || b[n].equals(want), `${n}: one copy is whole`);
  }
}

/** Host reads that tolerate a damaged directory: the files or null. */
const tryFiles = (image, d) => {
  try {
    return filesOf(image, d);
  } catch {
    return null;
  }
};

/**
 * Queue the command key CH and run until TC waits again. A long copy reads no
 * keys, so the key goes up once Tecos has it and its release is not waited for.
 */
function op(m, ch) {
  queueKey(m, ch);
  m.runUntil(() => (m.pumpInput(), m.pending.length === 0 && waiting(m)), 4_000_000_000, `TC after ${JSON.stringify(ch)}`);
}

const f6 = (m) => op(m, KEY.MOVE);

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

test("M moves marked files to the other volume, each source deleted after its verified copy, and keeps both panels", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.SPACE); // B:KEEP.DAT marked
  press(m, KEY.TAB);
  mark(m, ["BIN.DAT", "EMPTY.DAT", "NOTE.TXT"]);
  press(m, KEY.LEFT, KEY.CTRL);
  let t;
  const shown = during(m, () => (t = measure(m, () => f6(m))));
  assert.deepEqual(shown, ["Move 3 files".padEnd(20), "from A:SYSTEM".padEnd(20), "to   B:WORK".padEnd(20), "".padEnd(20)], "shown while it runs");
  cost("M move of three small files", t);
  assert.equal(rows(m)[3], noteRow("Moved", "3/3"));
  assert.equal(t.bdos[19], 3, "one delete a file");
  assert.deepEqual(names(m, 0), ["BIG.DAT", "CMDR.COM"]);
  assert.deepEqual(state(m, 0), { marks: [], cursor: "BIG.DAT" });
  assert.deepEqual(state(m, 1), { marks: ["KEEP.DAT"], cursor: "KEEP.DAT" }, "B: by name");
  const one = measure(m, () => f6(m));
  cost("M move of BIG.DAT, three extents", one);
  assert.equal(rows(m)[3], noteRow("Moved"));
  quit(m);
  reboot(m);
  assert.deepEqual(names(m, 0), ["CMDR.COM"]);
  const b = filesOf(image, "B");
  for (const [n, bytes] of Object.entries(SOURCE)) assert.ok(b[n].equals(Buffer.from(bytes)), `B:${n} after a reset`);
  for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), []);
});

test("M refuses the same volume and protection on either side, and asks before replacing a name in a batch", () => {
  const one = tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: SOURCE }]);
  let m = tcMachine(one);
  launch(m);
  f6(m);
  assert.equal(rows(m)[3], noteRow("Same file"));
  const cases = [
    ["source volume", { readOnly: true }, {}],
    ["source file", { files: { "BIG.DAT": { bytes: SOURCE["BIG.DAT"], readOnly: true } } }, {}],
    ["destination", {}, { readOnly: true }],
    ["BDOS 28 source", {}, {}, 0],
    ["BDOS 28 destination", {}, {}, 1],
  ];
  for (const [what, a, b, soft] of cases) {
    const image = card(a, b);
    const before = image.slice();
    m = tcMachine(image);
    if (soft === undefined) launch(m);
    else protect(m, soft);
    const w = cardWrites(m);
    const t = measure(m, () => f6(m));
    assert.equal(rows(m)[3], noteRow("Read-only"), what);
    assert.equal(t.bdos[22], undefined, `${what}: no make`);
    assert.equal(w.blocks.length, 0);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  }
  // NOTE.TXT already on B: BIN and EMPTY move, then N keeps both NOTE.TXT files and the mark.
  const image = card({}, { files: { "NOTE.TXT": data(128, 7) } });
  m = tcMachine(image);
  launch(m);
  mark(m, ["BIN.DAT", "EMPTY.DAT", "NOTE.TXT"]);
  f6(m);
  assert.deepEqual(rows(m), replace("NOTE.TXT"), "asked at the third file");
  const w = cardWrites(m);
  hit(m, "n");
  assert.equal(rows(m)[3], noteRow("Moved", "2/3"));
  assert.equal(w.blocks.length, 0, "nothing written after N");
  assert.deepEqual(state(m, 0).marks, ["NOTE.TXT"]);
  assert.ok(filesOf(image, "A")["NOTE.TXT"].equals(Buffer.from(SOURCE["NOTE.TXT"])));
  assert.ok(filesOf(image, "B")["NOTE.TXT"].equals(Buffer.from(data(128, 7))), "B:NOTE.TXT untouched");
  survives(image, ["BIN.DAT", "EMPTY.DAT", "BIG.DAT"]);
});

test("M with Y replaces the destination file and removes the source, Escape keeps both and a read-only file stays", () => {
  const old = data(256, 7);
  const image = card({}, { files: { "NOTE.TXT": old } });
  let m = tcMachine(image);
  launch(m);
  mark(m, ["NOTE.TXT"]);
  press(m, KEY.LEFT, KEY.CTRL);
  press(m, KEY.SPACE); // BIG.DAT marked after it
  f6(m);
  assert.deepEqual(rows(m), replace("NOTE.TXT"), "BIG.DAT moved, then the question");
  const w = cardWrites(m);
  hit(m, KEY.ESC);
  assert.equal(rows(m)[3], noteRow("Cancelled", "1/2"), "Escape");
  assert.equal(w.blocks.length, 0, "nothing written after Escape");
  assert.deepEqual(state(m, 0).marks, ["NOTE.TXT"]);
  assert.ok(filesOf(image, "A")["NOTE.TXT"].equals(Buffer.from(SOURCE["NOTE.TXT"])), "the source kept");
  assert.ok(filesOf(image, "B")["NOTE.TXT"].equals(Buffer.from(old)), "B:NOTE.TXT kept");
  assert.ok(filesOf(image, "B")["BIG.DAT"].equals(Buffer.from(SOURCE["BIG.DAT"])), "BIG.DAT moved before the question");
  // M again on the file left marked, then Y.
  f6(m);
  assert.deepEqual(rows(m), replace("NOTE.TXT"));
  const t = measure(m, () => op(m, KEY.YES));
  cost("M replacing NOTE.TXT", t);
  assert.equal(rows(m)[3], noteRow("Moved"));
  assert.equal(t.bdos[19], 2, "the old file deleted, then the source");
  assert.ok(!names(m, 0).includes("NOTE.TXT"), "the source gone from the panel");
  quit(m);
  reboot(m);
  assert.equal(filesOf(image, "A")["NOTE.TXT"], undefined, "the source removed");
  assert.ok(filesOf(image, "B")["NOTE.TXT"].equals(Buffer.from(SOURCE["NOTE.TXT"])), "B:NOTE.TXT replaced");
  assert.equal(filesOf(image, "B")["NOTE.$$$"], undefined, "no scratch left");
  survives(image);
  for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), []);
  quit(m);

  // A read-only B:NOTE.TXT is refused, and the source stays.
  const locked = card({}, { files: { "NOTE.TXT": { bytes: old, readOnly: true } } });
  m = tcMachine(locked);
  launch(m);
  mark(m, ["NOTE.TXT"]);
  const u = measure(m, () => f6(m));
  assert.equal(rows(m)[3], noteRow("Read-only"), "refused without a question");
  assert.equal(u.bdos[23], undefined, "no rename");
  assert.deepEqual(state(m, 0).marks, ["NOTE.TXT"], "the mark kept");
  quit(m);
  reboot(m);
  assert.ok(filesOf(locked, "A")["NOTE.TXT"].equals(Buffer.from(SOURCE["NOTE.TXT"])), "the source intact");
  assert.ok(filesOf(locked, "B")["NOTE.TXT"].equals(Buffer.from(old)), "the old file intact");
  assert.equal(filesOf(locked, "B")["NOTE.$$$"], undefined, "no scratch left");
  survives(locked);
  for (const d of ["A", "B"]) assert.deepEqual(volume(locked, d).verify(), []);
});

test("M keeps a complete copy of each file after every completed card write, and a reset part way leaves both readable", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  mark(m, ["BIG.DAT", "BIN.DAT"]);
  const sd = m.sd;
  const commit = sd.commitWrite.bind(sd);
  let writes = 0;
  sd.commitWrite = () => {
    commit();
    writes += 1;
    const a = tryFiles(image, "A") ?? {}, b = tryFiles(image, "B") ?? {};
    for (const n of ["BIG.DAT", "BIN.DAT"]) {
      const want = Buffer.from(SOURCE[n]);
      assert.ok(a[n]?.equals(want) || b[n]?.equals(want), `${n} complete after write ${writes}`);
    }
  };
  f6(m);
  sd.commitWrite = commit;
  assert.equal(rows(m)[3], noteRow("Moved", "2/2"));
  console.log(`TC cost M of BIG.DAT and BIN.DAT: ${writes} card writes, each checked`);
  quit(m);

  // Reset after the first delete's directory write, and in the second copy.
  for (const at of ["delete", "copy"]) {
    const image = card();
    const m = tcMachine(image);
    launch(m);
    mark(m, ["BIG.DAT", "BIN.DAT"]);
    let deletes = 0, after = 0, stop = false;
    const commit = m.sd.commitWrite.bind(m.sd);
    const bdos = m.read(6) | (m.read(7) << 8);
    m.sd.commitWrite = () => {
      commit();
      if (deletes) after += 1;
      if ((at === "delete" && after === 1) || (at === "copy" && after === 3)) stop = true;
    };
    queueKey(m, KEY.MOVE);
    m.runUntil(() => {
      m.pumpInput();
      if (m.pc === bdos && m.cpu.cpu.c === 19) deletes += 1;
      return stop;
    }, 4_000_000_000, `the ${at} write`);
    m.pending.length = 0;
    reboot(m);
    survives(image, ["BIG.DAT", "BIN.DAT"]);
    whole(image, ["BIG.DAT", "BIN.DAT"]);
    console.log(`TC cost M reset at ${at}: A ${names(m, 0).join(" ")}`);
    quit(m);
  }
});

test("M with writes refused at each directory write of a three-extent move leaves a complete copy, names it and recovers", () => {
  const run = (n) => {
    const image = card();
    const m = tcMachine(image);
    launch(m);
    mark(m, ["BIG.DAT"]);
    const w = cardWrites(m, n);
    const t = measure(m, () => f6(m));
    return { image, m, w, t, r: rows(m) };
  };
  const clean = run(Infinity);
  cost("M move of BIG.DAT, marked", clean.t);
  const dirB = dirBlocks(clean.image, "B"), dirA = dirBlocks(clean.image, "A");
  const at = clean.w.blocks.flatMap((blk, i) => (dirB.has(blk) || dirA.has(blk) ? [i] : []));
  console.log(`TC cost M directory writes at: ${at.join(", ")} of ${clean.w.blocks.length}`);
  const outcomes = [];
  for (const n of at) {
    const { image, m, w, r } = run(n);
    w.heal();
    outcomes.push(`${n}:${r[3].trim()}|${r[2].trim()}`);
    assert.notEqual(r[3], noteRow("Moved"), `refused from ${n}`);
    assert.notEqual(r[3], noteRow("Copied"), `a failed delete or flush is no plain copy, from ${n}`);
    if (r[2].startsWith("Kept")) assert.equal(r[3], noteRow("Write fail"), `the source kept from ${n}`);
    assert.deepEqual(state(m, 0).marks.filter((x) => x === "BIG.DAT"), names(m, 0).includes("BIG.DAT") ? ["BIG.DAT"] : []);
    quit(m);
    reboot(m);
    survives(image, ["BIG.DAT"]);
    whole(image, ["BIG.DAT"]);
    // The documented recovery: both volumes checked and B:'s copy read in
    // full. Whole and without its scratch name, Backspace removes any source left.
    // Otherwise Backspace removes B:'s names, then M again.
    const b = filesOf(image, "B");
    if (!(scratchOf("BIG.DAT") in b) && b["BIG.DAT"]?.equals(Buffer.from(SOURCE["BIG.DAT"]))) {
      if (names(m, 0).includes("BIG.DAT")) {
        mark(m, ["BIG.DAT"]);
        hit(m, KEY.DEL);
        hit(m, KEY.YES);
        assert.equal(rows(m)[3], noteRow("Deleted"));
      }
    } else {
      press(m, KEY.TAB);
      for (const x of [scratchOf("BIG.DAT"), "BIG.DAT"]) {
        const i = names(m, 1).indexOf(x);
        if (i < 0) continue;
        press(m, KEY.LEFT, KEY.CTRL);
        for (let k = 0; k < i; k += 1) press(m, KEY.DOWN);
        hit(m, KEY.DEL);
        hit(m, KEY.YES);
        assert.equal(rows(m)[3], noteRow("Deleted"), `B:${x}`);
      }
      press(m, KEY.TAB);
      mark(m, ["BIG.DAT"]);
      f6(m);
      assert.equal(rows(m)[3], noteRow("Moved"), `recovery after ${n}`);
    }
    quit(m);
    reboot(m);
    assert.ok(!names(m, 0).includes("BIG.DAT"));
    assert.ok(filesOf(image, "B")["BIG.DAT"].equals(Buffer.from(SOURCE["BIG.DAT"])), `B:BIG.DAT after ${n}`);
    for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), []);
  }
  console.log(`TC cost M refusal outcomes: ${outcomes.join(", ")}`);
});

test("A key stops a batch after the file in hand, and a failed read stops one, with the count and marks kept", () => {
  const image = card();
  let m = tcMachine(image);
  launch(m);
  mark(m, ["BIN.DAT", "EMPTY.DAT", "NOTE.TXT"]);
  // C starts the batch at once. Escape goes down as the first copy is counted.
  const kblast = m.sym("KBLAST"), did = tcSym("DID"), first = tcSym("OPONE");
  queueKey(m, KEY.COPY);
  m.runUntil(() => (m.pumpInput(), m.pc === first), 100_000_000, "the batch's start");
  m.runUntil(() => m.read(did) === 1, 2_000_000_000, "the first copy");
  m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, true);
  m.runUntil(() => m.read(kblast) === KEY.ESC, 2_000_000_000, "Escape");
  m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, false);
  m.runUntil(() => (m.pumpInput(), waiting(m)), 2_000_000_000, "TC");
  assert.equal(rows(m)[3], noteRow("Cancelled", "1/3"));
  assert.deepEqual(state(m, 0).marks, ["EMPTY.DAT", "NOTE.TXT"]);
  assert.deepEqual(Object.keys(filesOf(image, "B")).sort(), ["BIN.DAT", "KEEP.DAT"]);

  // A refused read in BIG.DAT's data, the first file of a move.
  const image2 = card();
  m = tcMachine(image2);
  launch(m);
  mark(m, ["BIG.DAT", "NOTE.TXT"]);
  press(m, KEY.LEFT, KEY.CTRL);
  const rd = failReads(m, (n) => n === 20); // within BIG.DAT's data
  f6(m);
  rd.heal();
  assert.ok(rd.failed > 0);
  assert.equal(rows(m)[3], noteRow("Read error", "0/2"));
  assert.deepEqual(state(m, 0).marks, ["BIG.DAT", "NOTE.TXT"], "the failed file and the rest kept marked");
  quit(m);
  reboot(m);
  survives(image2, ["BIG.DAT", "NOTE.TXT"]);
});

test("Batches count 256, 257 and 512 marks without wrapping, and Backspace deletes 64 of 512 entries at a measured cost", () => {
  const files = Object.fromEntries(Array.from({ length: 512 }, (_, i) => [`${i}.DAT`, new Uint8Array(0)]));
  // A: is read-only, so a copy or move stops at its first file with the count shown and nothing written.
  const image = tcCard([
    { geometry: "G8M", label: "SYSTEM", mount: "A", readOnly: true },
    { geometry: "G8M", label: "WORK", mount: "B", files },
  ]);
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  assert.equal(names(m, 1).length, 512);
  const w = cardWrites(m);
  for (const count of [256, 257, 512]) {
    for (let i = 0; i < 64; i++) m.write(tcSym("MRK1") + i, (1 << Math.max(0, Math.min(8, count - i * 8))) - 1);
    for (const [key, verb] of [[KEY.COPY, "Copy"], [KEY.MOVE, "Move"]]) {
      const shown = during(m, () => op(m, key));
      assert.equal(shown[0], `${verb} ${count} files`.padEnd(20));
      assert.equal(rows(m)[3], noteRow("Read-only", `0/${count}`));
      assert.equal(marks(m, 1).length, count);
    }
    hit(m, KEY.DEL);
    assert.equal(rows(m)[0], `Delete ${count} files`.padEnd(20));
    hit(m, KEY.ESC);
    assert.equal(marks(m, 1).length, count);
  }
  assert.equal(w.blocks.length, 0, "nothing written by the refused batches");
  w.heal();
  for (let i = 0; i < 64; i++) m.write(tcSym("MRK1") + i, 0);
  for (let i = 0; i < 8; i++) m.write(tcSym("MRK1") + 32 + i, 0xff); // files 256 to 319
  const before = names(m, 1).slice(256, 320);
  hit(m, KEY.DEL);
  const t = measure(m, () => hit(m, KEY.YES));
  cost("Backspace delete of 64 empty files from 512", t);
  assert.equal(rows(m)[3], noteRow("Deleted", "64/64"));
  assert.equal(names(m, 1).length, 448);
  assert.ok(before.every((x) => !names(m, 1).includes(x)));
  quit(m);
  assert.equal(volume(image, "B").list().length, 448);
  assert.deepEqual(volume(image, "B").verify(), []);
});
