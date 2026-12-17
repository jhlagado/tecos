// KG-TC4C: Tec Commander's F6 move and its batches. TC.COM, built by TAS, on
// the ROM's LCD console with the matrix keyboard. F6 copies each file as F5
// does and deletes the source only after the copy is verified, closed and
// flushed. It refuses the same volume, protection of either side and an
// existing name with nothing written for that file. Batches of F5, F6 and F8
// show their count, stop on a failure, a failed read or a key and keep the
// rest marked. After every completed card write of a move at least one
// complete copy of each file is on the card, and a reset part way leaves it
// readable. Emulator evidence: hardware remains separate. Each test prints
// its measured costs as a "TC cost" line.

import { test } from "node:test";
import assert from "node:assert/strict";
import { dirBlocks } from "./lib/coalesce.mjs";
import { volume } from "./lib/fixtures.mjs";
import {
  FKEY, KEY, cardWrites, data, failReads, filesOf, hit, launch, marks, measure, names, noteRow, press, protect,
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
    press(m, KEY.LEFT, KEY.FN);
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

const f6 = (m) => hit(m, FKEY.F6, KEY.FN);

test("F6 moves marked files to the other volume, each source deleted after its verified copy, and keeps both panels", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.SPACE); // B:KEEP.DAT marked
  press(m, KEY.TAB);
  mark(m, ["BIN.DAT", "EMPTY.DAT", "NOTE.TXT"]);
  press(m, KEY.LEFT, KEY.FN);
  f6(m);
  assert.deepEqual(rows(m), ["Move 3 files".padEnd(20), "from A:SYSTEM".padEnd(20), "to   B:WORK".padEnd(20), "Enter yes  Esc no".padEnd(20)]);
  const t = measure(m, () => hit(m, KEY.ENTER));
  cost("F6 move of three small files", t);
  assert.equal(rows(m)[3], noteRow("Moved", "3/3"));
  assert.equal(t.bdos[19], 3, "one delete a file");
  assert.deepEqual(names(m, 0), ["BIG.DAT", "TC.COM"]);
  assert.deepEqual(state(m, 0), { marks: [], cursor: "BIG.DAT" });
  assert.deepEqual(state(m, 1), { marks: ["KEEP.DAT"], cursor: "KEEP.DAT" }, "B: by name");
  const one = measure(m, () => (f6(m), hit(m, KEY.ENTER)));
  cost("F6 move of BIG.DAT, three extents", one);
  assert.equal(rows(m)[3], noteRow("Moved"));
  quit(m);
  reboot(m);
  assert.deepEqual(names(m, 0), ["TC.COM"]);
  const b = filesOf(image, "B");
  for (const [n, bytes] of Object.entries(SOURCE)) assert.ok(b[n].equals(Buffer.from(bytes)), `B:${n} after a reset`);
  for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), []);
});

test("F6 refuses the same volume, protection on either side and an existing name, and a batch stops there", () => {
  const one = tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: SOURCE }]);
  let m = tcMachine(one);
  launch(m);
  f6(m);
  hit(m, KEY.ENTER);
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
    f6(m);
    const t = measure(m, () => hit(m, KEY.ENTER));
    assert.equal(rows(m)[3], noteRow("Read-only"), what);
    assert.equal(t.bdos[22], undefined, `${what}: no make`);
    assert.equal(w.blocks.length, 0);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  }
  // NOTE.TXT already on B: BIN and EMPTY move, NOTE stays marked.
  const image = card({}, { files: { "NOTE.TXT": data(128, 7) } });
  m = tcMachine(image);
  launch(m);
  mark(m, ["BIN.DAT", "EMPTY.DAT", "NOTE.TXT"]);
  f6(m);
  hit(m, KEY.ENTER);
  assert.equal(rows(m)[3], noteRow("Exists", "2/3"));
  assert.deepEqual(state(m, 0).marks, ["NOTE.TXT"]);
  assert.ok(filesOf(image, "A")["NOTE.TXT"].equals(Buffer.from(SOURCE["NOTE.TXT"])));
  assert.ok(filesOf(image, "B")["NOTE.TXT"].equals(Buffer.from(data(128, 7))), "B:NOTE.TXT untouched");
  survives(image, ["BIN.DAT", "EMPTY.DAT", "BIG.DAT"]);
});

test("F6 keeps a complete copy of each file after every completed card write, and a reset part way leaves both readable", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  mark(m, ["BIG.DAT", "BIN.DAT"]);
  f6(m);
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
  hit(m, KEY.ENTER);
  sd.commitWrite = commit;
  assert.equal(rows(m)[3], noteRow("Moved", "2/2"));
  console.log(`TC cost F6 of BIG.DAT and BIN.DAT: ${writes} card writes, each checked`);
  quit(m);

  // Reset after the first delete's directory write, and in the second copy.
  for (const at of ["delete", "copy"]) {
    const image = card();
    const m = tcMachine(image);
    launch(m);
    mark(m, ["BIG.DAT", "BIN.DAT"]);
    f6(m);
    let deletes = 0, after = 0, stop = false;
    const commit = m.sd.commitWrite.bind(m.sd);
    const bdos = m.read(6) | (m.read(7) << 8);
    m.sd.commitWrite = () => {
      commit();
      if (deletes) after += 1;
      if ((at === "delete" && after === 1) || (at === "copy" && after === 3)) stop = true;
    };
    const kblast = m.sym("KBLAST");
    m.tec1g.applyMatrixKey(KEY.ENTER >> 3, KEY.ENTER & 7, true);
    m.runUntil(() => m.read(kblast) === KEY.ENTER, 50_000_000, "Enter");
    m.tec1g.applyMatrixKey(KEY.ENTER >> 3, KEY.ENTER & 7, false);
    m.runUntil(() => {
      if (m.pc === bdos && m.cpu.cpu.c === 19) deletes += 1;
      return stop;
    }, 4_000_000_000, `the ${at} write`);
    reboot(m);
    survives(image, ["BIG.DAT", "BIN.DAT"]);
    whole(image, ["BIG.DAT", "BIN.DAT"]);
    console.log(`TC cost F6 reset at ${at}: A ${names(m, 0).join(" ")}`);
    quit(m);
  }
});

test("F6 with writes refused at each directory write of a three-extent move leaves a complete copy, names it and recovers", () => {
  const run = (n) => {
    const image = card();
    const m = tcMachine(image);
    launch(m);
    mark(m, ["BIG.DAT"]);
    const w = cardWrites(m, n);
    f6(m);
    const t = measure(m, () => hit(m, KEY.ENTER));
    return { image, m, w, t, r: rows(m) };
  };
  const clean = run(Infinity);
  cost("F6 move of BIG.DAT, marked", clean.t);
  const dirB = dirBlocks(clean.image, "B"), dirA = dirBlocks(clean.image, "A");
  const at = clean.w.blocks.flatMap((blk, i) => (dirB.has(blk) || dirA.has(blk) ? [i] : []));
  console.log(`TC cost F6 directory writes at: ${at.join(", ")} of ${clean.w.blocks.length}`);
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
    // full. Whole and without its scratch name, F8 removes any source left.
    // Otherwise F8 removes B:'s names, then F6 again.
    const b = filesOf(image, "B");
    if (!(scratchOf("BIG.DAT") in b) && b["BIG.DAT"]?.equals(Buffer.from(SOURCE["BIG.DAT"]))) {
      if (names(m, 0).includes("BIG.DAT")) {
        mark(m, ["BIG.DAT"]);
        hit(m, FKEY.F8, KEY.FN);
        hit(m, KEY.ENTER);
        assert.equal(rows(m)[3], noteRow("Deleted"));
      }
    } else {
      press(m, KEY.TAB);
      for (const x of [scratchOf("BIG.DAT"), "BIG.DAT"]) {
        const i = names(m, 1).indexOf(x);
        if (i < 0) continue;
        press(m, KEY.LEFT, KEY.FN);
        for (let k = 0; k < i; k += 1) press(m, KEY.DOWN);
        hit(m, FKEY.F8, KEY.FN);
        hit(m, KEY.ENTER);
        assert.equal(rows(m)[3], noteRow("Deleted"), `B:${x}`);
      }
      press(m, KEY.TAB);
      mark(m, ["BIG.DAT"]);
      f6(m);
      hit(m, KEY.ENTER);
      assert.equal(rows(m)[3], noteRow("Moved"), `recovery after ${n}`);
    }
    quit(m);
    reboot(m);
    assert.ok(!names(m, 0).includes("BIG.DAT"));
    assert.ok(filesOf(image, "B")["BIG.DAT"].equals(Buffer.from(SOURCE["BIG.DAT"])), `B:BIG.DAT after ${n}`);
    for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), []);
  }
  console.log(`TC cost F6 refusal outcomes: ${outcomes.join(", ")}`);
});

test("A key stops a batch after the file in hand, and a failed read stops one, with the count and marks kept", () => {
  const image = card();
  let m = tcMachine(image);
  launch(m);
  mark(m, ["BIN.DAT", "EMPTY.DAT", "NOTE.TXT"]);
  hit(m, FKEY.F5, KEY.FN);
  const kblast = m.sym("KBLAST"), did = tcSym("DID");
  m.tec1g.applyMatrixKey(KEY.ENTER >> 3, KEY.ENTER & 7, true);
  m.runUntil(() => m.read(kblast) === KEY.ENTER, 50_000_000, "Enter");
  m.tec1g.applyMatrixKey(KEY.ENTER >> 3, KEY.ENTER & 7, false);
  m.runUntil(() => m.read(did) === 1, 2_000_000_000, "the first copy");
  m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, true);
  m.runUntil(() => m.read(kblast) === KEY.ESC, 2_000_000_000, "Escape");
  m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, false);
  m.runUntil(() => waiting(m), 2_000_000_000, "TC");
  assert.equal(rows(m)[3], noteRow("Cancelled", "1/3"));
  assert.deepEqual(state(m, 0).marks, ["EMPTY.DAT", "NOTE.TXT"]);
  assert.deepEqual(Object.keys(filesOf(image, "B")).sort(), ["BIN.DAT", "KEEP.DAT"]);

  // A refused read in BIG.DAT's data, the first file of a move.
  const image2 = card();
  m = tcMachine(image2);
  launch(m);
  mark(m, ["BIG.DAT", "NOTE.TXT"]);
  press(m, KEY.LEFT, KEY.FN);
  hit(m, FKEY.F6, KEY.FN);
  const rd = failReads(m, (n) => n === 20); // within BIG.DAT's data
  hit(m, KEY.ENTER);
  rd.heal();
  assert.ok(rd.failed > 0);
  assert.equal(rows(m)[3], noteRow("Read error", "0/2"));
  assert.deepEqual(state(m, 0).marks, ["BIG.DAT", "NOTE.TXT"], "the failed file and the rest kept marked");
  quit(m);
  reboot(m);
  survives(image2, ["BIG.DAT", "NOTE.TXT"]);
});

test("Batches count 256, 257 and 512 marks without wrapping, and F8 deletes 64 of 512 entries at a measured cost", () => {
  const files = Object.fromEntries(Array.from({ length: 512 }, (_, i) => [`${i}.DAT`, new Uint8Array(0)]));
  const image = tcCard([
    { geometry: "G8M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B", files },
  ]);
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  assert.equal(names(m, 1).length, 512);
  for (const count of [256, 257, 512]) {
    for (let i = 0; i < 64; i++) m.write(tcSym("MRK1") + i, (1 << Math.max(0, Math.min(8, count - i * 8))) - 1);
    for (const [key, verb] of [[FKEY.F5, "Copy"], [FKEY.F6, "Move"], [FKEY.F8, "Delete"]]) {
      hit(m, key, KEY.FN);
      assert.equal(rows(m)[0], `${verb} ${count} files`.padEnd(20));
      hit(m, KEY.ESC);
      assert.equal(marks(m, 1).length, count);
    }
  }
  for (let i = 0; i < 64; i++) m.write(tcSym("MRK1") + i, 0);
  for (let i = 0; i < 8; i++) m.write(tcSym("MRK1") + 32 + i, 0xff); // files 256 to 319
  const before = names(m, 1).slice(256, 320);
  hit(m, FKEY.F8, KEY.FN);
  const t = measure(m, () => hit(m, KEY.ENTER));
  cost("F8 delete of 64 empty files from 512", t);
  assert.equal(rows(m)[3], noteRow("Deleted", "64/64"));
  assert.equal(names(m, 1).length, 448);
  assert.ok(before.every((x) => !names(m, 1).includes(x)));
  quit(m);
  assert.equal(volume(image, "B").list().length, 448);
  assert.deepEqual(volume(image, "B").verify(), []);
});
