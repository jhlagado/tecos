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
import { dirBlocks } from "./lib/coalesce.mjs";
import { volume } from "./lib/fixtures.mjs";
import { queueKey, KEY, cardWrites, data, filesOf, hit, launch, marks, measure, names, noteRow, press, quit, reboot, rows, state, tcCard, tcMachine, tcSym, waiting } from "./lib/cmdr.mjs";

const cost = (what, t) => console.log(`TC cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp })}`);

const SOURCE = {
  "BIG.DAT": data(257 * 128, 2), // three extents on G2M
  "BIN.DAT": data(384, 1),
  "EMPTY.DAT": new Uint8Array(0),
  "NOTE.TXT": data(128, 5),
};
const KEEP = data(256, 3);

function card(a = {}, b = {}) {
  return tcCard([
    { geometry: "G2M", label: "SYSTEM", mount: "A", ...a, files: { ...SOURCE, ...a.files } },
    { geometry: "G2M", label: "WORK", mount: "B", ...b, files: { "KEEP.DAT": KEEP, ...b.files } },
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

/**
 * Queue the command key CH and run until TC waits again. A long copy reads no
 * keys, so the key goes up once Tecos has it and its release is not waited for.
 */
function op(m, ch) {
  queueKey(m, ch);
  m.runUntil(() => (m.pumpInput(), m.pending.length === 0 && waiting(m)), 4_000_000_000, `TC after ${JSON.stringify(ch)}`);
}

const f6 = (m) => op(m, KEY.MOVE);

/** The Replace question for NAME on B:. */

test("M with writes refused through the last directory writes of a three-extent move leaves a complete copy, names it and recovers", () => {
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
  // The scratch rename, the source's delete and the last flush: one refusal each.
  for (const n of [at.at(-5), at.at(-3), at.at(-1)]) {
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
        hit(m, KEY.ENTER);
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
        hit(m, KEY.ENTER);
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

