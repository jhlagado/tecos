import { tecos } from "../tools/platform.mjs";
// KG-TC4C: Commander's R rename and Backspace delete. CMDR.COM, built by TAS, on
// the ROM's LCD console with the matrix keyboard. R renames one file in place
// to a typed name and refuses a bad, wild, existing or hidden name, protection
// and more than one mark with nothing written. A rename refused part way names
// Old and New and the same R finishes it. Backspace names the volume and the file or
// count, checks each file and deletes it. Refused writes at every directory
// write keep the failed file marked and named, and Backspace again finishes. Cards
// are compared on the host and after a reset. Emulator evidence: hardware
// remains separate. Each test prints its measured costs as a "TC cost" line.

import { test } from "node:test";
import assert from "node:assert/strict";
const { dirBlocks } = await tecos("test/lib/coalesce.mjs");
const { volume } = await tecos("test/lib/fixtures.mjs");
import {
  queueKey, KEY, cardWrites, data, failReads, filesOf, hit, launch, marks, measure, names, noteRow, panel, plant,
  press, protect, lowered, waiting, inEditor, quit, reboot, rows, state, tcCard, tcMachine, tcSym, type,
} from "./lib/tc.mjs";

const cost = (what, t) => console.log(`TC cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp })}`);

const SOURCE = {
  "BIG.DAT": data(257 * 128, 2), // three extents on G1M
  "BIN.DAT": data(384, 1),
  "EMPTY.DAT": new Uint8Array(0),
  "NOTE.TXT": data(128, 5),
};
const KEEP = data(256, 3);
const ORDER = Object.keys(SOURCE);

/** SYSTEM on A: with SOURCE and EXTRA, WORK on B: with KEEP.DAT. */
function card(a = {}, b = {}) {
  return tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", ...a, files: { ...SOURCE, ...a.files } },
    { geometry: "G1M", label: "WORK", mount: "B", files: { "KEEP.DAT": KEEP }, ...b },
  ]);
}

/** Both volumes consistent, B:KEEP.DAT intact and each of A:'s files in WANT with its bytes. */
function intact(image, want) {
  for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), [], `${d}: consistent`);
  assert.ok(filesOf(image, "B")["KEEP.DAT"].equals(Buffer.from(KEEP)), "B:KEEP.DAT intact");
  const a = filesOf(image, "A");
  for (const [n, b] of Object.entries(want)) assert.ok(a[n]?.equals(Buffer.from(b)), `A:${n} intact`);
}

/** Move the cursor of the active panel to file I. */
function to(m, i) {
  press(m, KEY.LEFT, KEY.CTRL); // Home
  for (let k = 0; k < i; k += 1) press(m, KEY.DOWN);
}

/**
 * Queue the command key CH and run until TC waits again. A long copy reads no
 * keys, so the key goes up once Tecos has it and its release is not waited for.
 */
function op(m, ch) {
  queueKey(m, ch);
  m.runUntil(() => (m.pumpInput(), m.pending.length === 0 && waiting(m)), 4_000_000_000, `TC after ${JSON.stringify(ch)}`);
}

const f2 = (m) => press(m, KEY.RENAME);
const f8 = (m) => hit(m, KEY.DEL);

/** R, then TEXT typed and Enter, with Enter's costs. */
function rename(m, text) {
  f2(m);
  if (text) type(m, text);
  return measure(m, () => hit(m, KEY.ENTER));
}

/** Backspace then Y, with Y's costs. */
function del(m) {
  f8(m);
  return measure(m, () => hit(m, KEY.YES));
}

test("R shows the file, the name to edit and the volume, renames it in place and the cursor follows", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.SPACE); // B:KEEP.DAT marked
  press(m, KEY.TAB);
  to(m, 0);
  const w = cardWrites(m);
  f2(m);
  assert.deepEqual(rows(m), ["Rename BIG.DAT".padEnd(20), "to   BIG.DAT_".padEnd(20), "on   A:SYSTEM".padEnd(20), "Enter yes  Esc no".padEnd(20)]);
  type(m, "\b\b\bnew");
  assert.equal(rows(m)[1], "to   BIG.NEW_".padEnd(20));
  hit(m, KEY.ESC);
  assert.equal(rows(m)[3], noteRow("Cancelled"));
  assert.equal(w.blocks.length, 0, "Escape writes nothing");
  const t = rename(m, "\b\b\bnew");
  cost("R rename of a three-extent file", t);
  assert.equal(rows(m)[3], noteRow("Renamed"));
  assert.equal(t.bdos[23], 1, "one rename");
  assert.equal(names(m, 0)[panel(m, 0).cursor], "BIG.NEW", "the cursor follows");
  assert.deepEqual(state(m, 1), { marks: ["KEEP.DAT"], cursor: "KEEP.DAT" }, "the other panel kept");
  const a = filesOf(image, "A");
  assert.ok(a["BIG.NEW"].equals(Buffer.from(SOURCE["BIG.DAT"])));
  assert.equal(a["BIG.DAT"], undefined);
  quit(m);
  reboot(m);
  assert.ok(names(m, 0).includes("BIG.NEW") && !names(m, 0).includes("BIG.DAT"), "after a reset");
  const { "BIG.DAT": big, ...rest } = SOURCE;
  intact(image, { ...rest, "BIG.NEW": big });
});

test("R refuses a bad, wild, existing, hidden or same name, protection and many marks with nothing written", () => {
  const cases = [
    ["Bad name", "\b\b\b\b\b\b\b\b\b\b\b\bA?.DAT"],
    ["Bad name", "\b\b\b\b\b\b\b\b\b\b\b\b*.DAT"],
    ["Bad name", "\b\b\b\b\b\b\b\b\b\b\b\bA.B.C"],
    ["Bad name", "\b\b\b\b\b\b\b\b\b\b\b\b.TXT"],
    ["Bad name", "\b\b\b\b\b\b\b\b\b\b\b\bABCDEFGHI"],
    ["Bad name", "\b\b\b\b\b\b\b\b\b\b\b\bA.ABCD"],
    ["Bad name", "\b\b\b\b\b\b\b\b\b\b\b\bA=B"],
    ["Bad name", "\b\b\b\b\b\b\b\b\b\b\b\b\b"],
    ["Unchanged", ""],
    ["Exists", "\b\b\b\b\b\b\bBIN.DAT"],
    ["Exists", "\b\b\b\b\b\b\bHID.SYS"],
  ];
  const image = card({ files: { "HID.SYS": { bytes: data(128), system: true } } });
  const before = image.slice();
  const m = tcMachine(image);
  launch(m);
  const w = cardWrites(m);
  for (const [want, text] of cases) {
    rename(m, text);
    assert.equal(rows(m)[3], noteRow(want), JSON.stringify(text));
  }
  // Twelve characters at most: the thirteenth is ignored.
  f2(m);
  type(m, "\b\b\b\b\b\b\bABCDEFGH.ABCZ");
  assert.equal(rows(m)[1], "to   ABCDEFGH.ABC_".padEnd(20));
  hit(m, KEY.ESC);
  press(m, KEY.SPACE);
  press(m, KEY.SPACE);
  f2(m);
  assert.equal(rows(m)[3], noteRow("Many marks"));
  assert.deepEqual(marks(m, 0), [0, 1]);
  assert.equal(w.blocks.length, 0, "nothing written");
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  quit(m);

  for (const [what, a, soft] of [["volume", { readOnly: true }], ["file", { files: { "BIG.DAT": { bytes: SOURCE["BIG.DAT"], readOnly: true } } }], ["BDOS 28", {}, true]]) {
    const image = card(a);
    const before = image.slice();
    const m = tcMachine(image);
    if (soft) protect(m, 0);
    else launch(m);
    const w = cardWrites(m);
    const t = rename(m, "\bX");
    assert.equal(rows(m)[3], noteRow("Read-only"), what);
    assert.equal(t.bdos[23], undefined);
    assert.equal(w.blocks.length, 0);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  }
});

test("F2, F5, F6 and F8 refuse a listed name holding ?, which the BDOS would match with other files", () => {
  const image = card({ files: { "AXB.DAT": data(128, 9), "AAB.DAT": data(128, 8) } });
  plant(image, "A", "AXB.DAT", "A?B     DAT");
  const before = image.slice();
  const m = tcMachine(image);
  launch(m);
  const i = names(m, 0).indexOf("A?B.DAT");
  assert.ok(i >= 0, "listed");
  const w = cardWrites(m);
  to(m, i);
  rename(m, "\b\b\b\b\b\b\bC.DAT");
  assert.equal(rows(m)[3], noteRow("Bad name"), "R");
  for (const key of [KEY.COPY, KEY.MOVE, KEY.DEL]) {
    press(m, KEY.LEFT);
    assert.notEqual(rows(m)[3], noteRow("Bad name"), "the previous refusal was cleared");
    hit(m, key); // C and M act at once
    if (key === KEY.DEL) hit(m, KEY.YES);
    assert.equal(rows(m)[3], noteRow("Bad name"), `key ${JSON.stringify(key)}`);
  }
  assert.equal(w.blocks.length, 0);
  assert.ok(Buffer.from(image).equals(Buffer.from(before)), "A:AAB.DAT and every other byte kept");
});

test("R with writes refused at each write of a three-extent rename names Old and New, and R again finishes", () => {
  const clean = card();
  let m = tcMachine(clean);
  launch(m);
  const all = cardWrites(m);
  rename(m, "\b\b\bNEW");
  const dir = dirBlocks(clean, "A");
  console.log(`TC cost R block writes: ${all.blocks.map((b) => (dir.has(b) ? "D" : "d")).join("")}`);
  const outcomes = [];
  for (let n = 0; n < all.blocks.length; n += 1) {
    const image = card();
    m = tcMachine(image);
    launch(m);
    const w = cardWrites(m, n);
    rename(m, "\b\b\bNEW");
    const r = rows(m);
    w.heal();
    const split = r[3] === noteRow("Split name");
    outcomes.push(`${n}:${r[3].trim()}`);
    assert.notEqual(r[3], noteRow("Renamed"), `refused from write ${n}`);
    if (split) {
      assert.equal(r[2], "Old   A:BIG.DAT".padEnd(20));
      assert.equal(r[1], "New   A:BIG.NEW".padEnd(20));
    }
    // The documented recovery: R on the old name with the same new name.
    to(m, names(m, 0).indexOf("BIG.DAT"));
    const t = rename(m, "\b\b\bNEW");
    cost(`R again after refusal from ${n}`, t);
    assert.equal(rows(m)[3], noteRow("Renamed"), `retry after ${n}`);
    quit(m);
    reboot(m);
    const { "BIG.DAT": big, ...rest } = SOURCE;
    intact(image, { ...rest, "BIG.NEW": big });
    assert.equal(filesOf(image, "A")["BIG.DAT"], undefined);
  }
  console.log(`TC cost R refusal outcomes: ${outcomes.join(", ")}`);
  assert.ok(outcomes.some((o) => o.includes("Split name")), "a rename stopped part way");
});

test("R after a reset never joins a split rename: without a first extent the old name is refused", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  const w = cardWrites(m, 1); // the first extent renamed, the second refused
  rename(m, "\b\b\bNEW");
  assert.equal(rows(m)[3], noteRow("Split name"));
  w.heal();
  quit(m);
  reboot(m);
  to(m, names(m, 0).indexOf("BIG.DAT"));
  const t = rename(m, "\b\b\bNEW");
  assert.equal(rows(m)[3], noteRow("Changed"));
  assert.equal(t.writes, 0);
  assert.equal(t.bdos[23], undefined);
  quit(m);
  // Within a session, V between the split and R also ends the chance to finish.
  const again = card();
  const n = tcMachine(again);
  launch(n);
  const v = cardWrites(n, 1);
  rename(n, "\b\b\bNEW");
  assert.equal(rows(n)[3], noteRow("Split name"));
  v.heal();
  hit(n, KEY.VIEW);
  hit(n, KEY.ESC);
  to(n, names(n, 0).indexOf("BIG.DAT"));
  const u = rename(n, "\b\b\bNEW");
  assert.equal(rows(n)[3], noteRow("Changed"), "no finish after V");
  assert.equal(u.bdos[23], undefined);
  quit(n);
  // On a copy of the card, the host can reunite the extents.
  const copy = image.slice();
  plant(copy, "A", "BIG.DAT", "BIG     NEW");
  assert.ok(filesOf(copy, "A")["BIG.NEW"].equals(Buffer.from(SOURCE["BIG.DAT"])), "the extents reunite");
});

test("Backspace names the first file, count and the volume, deletes current, marked and ranged files and keeps the other panel", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.SPACE); // B:KEEP.DAT marked
  press(m, KEY.TAB);
  to(m, 3);
  const w = cardWrites(m);
  f8(m);
  assert.deepEqual(rows(m), ["Delete NOTE.TXT".padEnd(20), "on   A:SYSTEM".padEnd(20), "1 file".padEnd(20), "Y yes  N no".padEnd(20)]);
  hit(m, "n");
  assert.equal(rows(m)[3], noteRow("Cancelled"));
  f8(m);
  hit(m, KEY.ESC);
  assert.equal(rows(m)[3], noteRow("Cancelled"));
  assert.equal(w.blocks.length, 0);
  let t = del(m);
  cost("Backspace delete of one record", t);
  assert.equal(rows(m)[3], noteRow("Deleted"));
  assert.equal(names(m, 0)[panel(m, 0).cursor], "CMDR.COM", "the cursor keeps its place");
  assert.equal(filesOf(image, "A")["NOTE.TXT"], undefined);
  to(m, 0);
  press(m, KEY.DOWN, KEY.SHIFT);
  press(m, KEY.DOWN, KEY.SHIFT); // BIG, BIN and EMPTY marked
  f8(m);
  assert.equal(rows(m)[0], "Delete 3 files".padEnd(20));
  assert.equal(rows(m)[2], "First BIG.DAT".padEnd(20));
  t = measure(m, () => hit(m, "Y"));
  cost("Backspace delete of three ranged files", t);
  assert.equal(rows(m)[3], noteRow("Deleted", "3/3"));
  assert.deepEqual(names(m, 0), ["CMDR.COM"]);
  assert.deepEqual(marks(m, 0), []);
  assert.deepEqual(state(m, 1), { marks: ["KEEP.DAT"], cursor: "KEEP.DAT" }, "the other panel kept");
  quit(m);
  reboot(m);
  assert.deepEqual(names(m, 0), ["CMDR.COM"]);
  intact(image, {});
});

test("Backspace refuses protection and a failed descriptor read with nothing written", () => {
  for (const [want, a, soft] of [["Read-only", { readOnly: true }], ["Read-only", { files: { "BIN.DAT": { bytes: SOURCE["BIN.DAT"], readOnly: true } } }], ["Read-only", {}, true]]) {
    const image = card(a);
    const before = image.slice();
    const m = tcMachine(image);
    if (soft) protect(m, 0);
    else launch(m);
    to(m, 1);
    const w = cardWrites(m);
    const t = del(m);
    assert.equal(rows(m)[3], noteRow(want));
    assert.equal(t.writes, 0);
    assert.equal(w.blocks.length, 0);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  }
  const image = card();
  const before = image.slice();
  const m = tcMachine(image);
  launch(m);
  to(m, 1);
  f8(m);
  const rd = failReads(m, () => true);
  const t = measure(m, () => hit(m, KEY.YES));
  rd.heal();
  assert.ok(rd.failed > 0, "the volume's descriptor read refused");
  assert.equal(rows(m)[3], noteRow("Changed"), "its identity unconfirmed");
  assert.equal(t.bdos[19], undefined);
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
});

test("Backspace on a batch with writes refused at each write keeps the failed file marked and named, and Backspace again finishes", () => {
  // BIG.DAT, three extents, then NOTE.TXT: the count shows the first done.
  const run = (n) => {
    const image = card();
    const m = tcMachine(image);
    launch(m);
    to(m, 0);
    press(m, KEY.SPACE);
    to(m, 3);
    press(m, KEY.SPACE);
    const w = cardWrites(m, n);
    const t = del(m);
    return { image, m, w, t, r: rows(m) };
  };
  const clean = run(Infinity);
  cost("Backspace delete of BIG.DAT and NOTE.TXT", clean.t);
  assert.equal(clean.r[3], noteRow("Deleted", "2/2"));
  const outcomes = [];
  for (let n = 0; n < clean.w.blocks.length; n += 1) {
    const { image, m, w, r } = run(n);
    w.heal();
    const done = Number(r[3].trim().split(" ").at(-1).split("/")[0]);
    outcomes.push(`${n}:${r[3].trim()}|${r[2].trim()}`);
    assert.notEqual(r[3], noteRow("Deleted", "2/2"), `refused from ${n}`);
    assert.equal(r[3].slice(0, 11), noteRow("Write fail").slice(0, 11));
    const failed = done === 0 ? "BIG.DAT" : "NOTE.TXT";
    assert.ok(r[2] === "" .padEnd(20) || r[2] === `Kept  A:${failed}`.padEnd(20), r[2]);
    assert.deepEqual(state(m, 0).marks, done === 0 ? ["BIG.DAT", "NOTE.TXT"].filter((x) => names(m, 0).includes(x)) : ["NOTE.TXT"]);
    // Backspace again on what is left marked or listed.
    for (const x of ["BIG.DAT", "NOTE.TXT"]) {
      const i = names(m, 0).indexOf(x);
      if (i >= 0 && !marks(m, 0).includes(i)) {
        to(m, i);
        press(m, KEY.SPACE);
      }
    }
    if (marks(m, 0).length) {
      del(m);
      assert.equal(rows(m)[3].slice(0, 11), noteRow("Deleted").slice(0, 11));
    }
    quit(m);
    reboot(m);
    const { "BIG.DAT": a, "NOTE.TXT": b, ...rest } = SOURCE;
    intact(image, rest);
    assert.ok(!("BIG.DAT" in filesOf(image, "A")) && !("NOTE.TXT" in filesOf(image, "A")));
  }
  console.log(`TC cost Backspace refusal outcomes: ${outcomes.join(", ")}`);
});

test("D selecting a volume invalidates the pending split rename", () => {
  const m = tcMachine(card());
  launch(m);
  const w = cardWrites(m, 1);
  rename(m, "\b\b\bNEW");
  assert.equal(rows(m)[3], noteRow("Split name"));
  w.heal();
  for (const key of [KEY.DOWN, KEY.UP]) {
    hit(m, KEY.DRIVE);
    hit(m, key);
    hit(m, KEY.ENTER);
    if (key === KEY.DOWN) assert.deepEqual(names(m, 0), ["KEEP.DAT"]);
  }
  to(m, names(m, 0).indexOf("BIG.DAT"));
  const t = rename(m, "\b\b\bNEW");
  assert.equal(t.bdos[23], undefined);
  assert.equal(t.writes, 0);
  assert.equal(rows(m)[3], noteRow("Changed"));
  quit(m);
});

for (const operation of ["R", "Backspace"]) {
  test(`${operation} reserves space for restoring marks before changing the directory`, () => {
    const image = card();
    const m = tcMachine(image);
    const top = tcSym("WSEND");
    const guard = lowered(m, top);
    m.runUntil(() => waiting(m), 100_000_000, "browser");
    to(m, 3);
    const before = image.slice();
    const t = operation === "R" ? rename(m, "\b\b\bNEW") : del(m);
    assert.equal(rows(m)[3], noteRow("No room"));
    assert.equal(t.writes, 0);
    assert.deepEqual(image, before);
    assert.deepEqual(guard.snap().slice(top - 256), guard.before.slice(top - 256));
    quit(m);
  });
}

test("Backspace on a volume not logged in resets it after a refused read, so its next use reads the whole directory", () => {
  // Forty more files spread A:'s directory over several card blocks, and a
  // copy of BIG.DAT takes them out of the cache. A refused V read then resets
  // A: and leaves its panel listed, so Backspace's delete logs it in.
  const more = Object.fromEntries(Array.from({ length: 40 }, (_, i) => [`F${i}.DAT`, data(128, i)]));
  const run = (at) => {
    const image = card({ files: more });
    const m = tcMachine(image);
    launch(m);
    const listed = names(m, 0);
    op(m, KEY.COPY);
    assert.equal(rows(m)[3], noteRow("Copied"), "BIG.DAT to B:");
    to(m, 1);
    let rd;
    for (let skip = 0; rows(m)[3] !== noteRow("Read error"); skip += 1) {
      assert.ok(skip < 8, "V refused with Read error");
      rd = failReads(m, (n) => n > skip);
      hit(m, KEY.VIEW);
      rd.heal();
      if (inEditor(m)) hit(m, KEY.ESC);
    }
    assert.deepEqual(names(m, 0), listed, "the panel still listed");
    f8(m);
    rd = failReads(m, (n) => n === at);
    const t = measure(m, () => hit(m, KEY.YES));
    rd.heal();
    return { image, m, rd, t, listed, r: rows(m) };
  };
  const clean = run(0);
  assert.equal(clean.r[3], noteRow("Deleted"));
  const outcomes = [];
  // The descriptor's read, then the first of the login's, where the files' entries are.
  assert.ok(clean.rd.reads >= 6, "the delete logs A: in with reads");
  for (let at = 1; at <= Math.min(clean.rd.reads, 6); at += 1) {
    const { image, m, r, listed } = run(at);
    outcomes.push(`${at}:${r[3].trim()}`);
    assert.equal(r[3], noteRow(at === 1 ? "Changed" : "Write fail"), `read ${at} refused`);
    // Both panels shown again, then B:KEEP.DAT copied to A: beside every file left.
    press(m, KEY.TAB);
    press(m, KEY.TAB);
    const left = listed.filter((x) => x in filesOf(image, "A"));
    assert.ok(left.length >= listed.length - 1 && left.includes("BIG.DAT"));
    assert.deepEqual(names(m, 0), left, `A: listed whole after read ${at} refused`);
    press(m, KEY.TAB);
    press(m, KEY.LEFT, KEY.CTRL);
    for (let k = names(m, 1).indexOf("KEEP.DAT"); k > 0; k -= 1) press(m, KEY.DOWN);
    op(m, KEY.COPY);
    assert.equal(rows(m)[3], noteRow("Copied"), `a copy to A: after ${at}`);
    quit(m);
    reboot(m);
    const all = { ...SOURCE, ...more, "KEEP.DAT": KEEP };
    intact(image, Object.fromEntries(left.filter((x) => x in all).map((x) => [x, all[x]])));
    assert.ok(filesOf(image, "A")["KEEP.DAT"].equals(Buffer.from(KEEP)), "A:KEEP.DAT whole");
  }
  console.log(`TC cost Backspace read refusal outcomes: ${outcomes.join(", ")}`);
});

test("R on another file ends the chance to finish a split rename", () => {
  const image = card();
  const m = tcMachine(image);
  launch(m);
  const w = cardWrites(m, 1);
  rename(m, "\b\b\bNEW");
  assert.equal(rows(m)[3], noteRow("Split name"));
  w.heal();
  to(m, names(m, 0).indexOf("NOTE.TXT"));
  rename(m, "\b\b\b\b\b\b\b\bBIN.DAT");
  assert.equal(rows(m)[3], noteRow("Exists"), "NOTE.TXT refused");
  to(m, names(m, 0).indexOf("BIG.DAT"));
  const t = rename(m, "\b\b\bNEW");
  assert.equal(rows(m)[3], noteRow("Changed"));
  assert.equal(t.bdos[23], undefined);
  assert.equal(t.writes, 0);
  quit(m);
});

test("R, C and M refuse a file of 65,536 records or more as Too big with nothing written", () => {
  // A second entry of NOTE.TXT as extent 512: 65,537 records by the BDOS's count.
  const image = card({ files: { "HIGH.TXT": data(128, 6) } });
  const v = volume(image, "A");
  const e = v.entry(v.find("HIGH.TXT").entries[0].index);
  e.set(Buffer.from("NOTE    TXT", "latin1"), 1);
  e[12] = 0;
  e[14] = 16;
  const before = image.slice();
  const m = tcMachine(image);
  launch(m);
  to(m, names(m, 0).indexOf("NOTE.TXT"));
  const w = cardWrites(m);
  let t = rename(m, "\b\b\bNEW");
  assert.equal(rows(m)[3], noteRow("Too big"), "R");
  assert.equal(t.bdos[23], undefined);
  for (const key of [KEY.COPY, KEY.MOVE]) {
    t = measure(m, () => op(m, key));
    assert.equal(rows(m)[3], noteRow("Too big"), `key ${key}`);
    assert.equal(t.bdos[22], undefined, "no make");
    assert.equal(t.bdos[19], undefined, "no delete");
  }
  assert.equal(w.blocks.length, 0);
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  quit(m);
});
