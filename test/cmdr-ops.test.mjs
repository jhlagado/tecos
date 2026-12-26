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
import { dirBlocks } from "./lib/coalesce.mjs";
import { volume } from "./lib/fixtures.mjs";
import { KEY, cardWrites, data, failReads, filesOf, hit, launch, marks, measure, names, noteRow, press, protect, quit, reboot, rows, tcCard, tcMachine, tcSym, type } from "./lib/cmdr.mjs";

const cost = (what, t) => console.log(`TC cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp })}`);

const SOURCE = {
  "BIG.DAT": data(257 * 128, 2), // three extents on G2M
  "BIN.DAT": data(384, 1),
  "EMPTY.DAT": new Uint8Array(0),
  "NOTE.TXT": data(128, 5),
};
const KEEP = data(256, 3);

/** SYSTEM on A: with SOURCE and EXTRA, WORK on B: with KEEP.DAT. */
function card(a = {}, b = {}) {
  return tcCard([
    { geometry: "G2M", label: "SYSTEM", mount: "A", ...a, files: { ...SOURCE, ...a.files } },
    { geometry: "G2M", label: "WORK", mount: "B", files: { "KEEP.DAT": KEEP }, ...b },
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

const f2 = (m) => press(m, KEY.RENAME);
const f8 = (m) => hit(m, KEY.DEL);

/** R, then TEXT typed and Enter, with Enter's costs. */
function rename(m, text) {
  f2(m);
  if (text) type(m, text);
  return measure(m, () => hit(m, KEY.ENTER));
}

/** F8 then Enter, with Enter’s costs. */
function del(m) {
  f8(m);
  return measure(m, () => hit(m, KEY.ENTER));
}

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
  const t = measure(m, () => hit(m, KEY.ENTER));
  rd.heal();
  assert.ok(rd.failed > 0, "the volume's descriptor read refused");
  assert.equal(rows(m)[3], noteRow("Changed"), "its identity unconfirmed");
  assert.equal(t.bdos[19], undefined);
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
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

