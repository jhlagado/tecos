// KG-TC4B: Commander's quick save. Confirming a save hands the edited text to
// CMDR.COM, which writes NAME.$$$, closes and flushes it, reads every record and
// the end of file back against the text, renames NAME.EXT to NAME.BAK and
// NAME.$$$ to NAME.EXT, checks both names and the record count, deletes the
// NAME.BAK it made and returns to both panels, each read again with its
// cursor and marks found by name. The text keeps its line ends and its last
// record is padded with 1Ah. A refusal or failure shows its note, its stage
// and each name left by role (Old, New, Left, File or Check), then returns to
// the editor with the text kept. These tests check every role against the
// card after a reset, retry after the card heals, refuse read-only files and
// volumes and every existing scratch or backup name, fill the disk and the
// directory, refuse writes at every block of a small save and at every
// directory write of a two-extent one, and save at the exact text limit.
// Emulator evidence: hardware remains separate. Each test prints its measured
// costs as a "TC save cost" line.

import { test } from "node:test";
import assert from "node:assert/strict";
import { dirBlocks } from "./lib/coalesce.mjs";
import { volume } from "./lib/fixtures.mjs";
import { KEY, enter, settle, cardWrites, inEditor, launch, measure, edSym, press, quit, rows, tcCard, tcMachine, tcSym, textFile, type, waiting } from "./lib/cmdr.mjs";

const pad = (t) => t.padEnd(20);
const note = (t) => ` ${t}`.padEnd(20);
const KEPT = pad("Not saved: text kept");
const TEXT = tcSym("WSEND");
const word = (m, at) => m.read(at) | (m.read(at + 1) << 8);
const cost = (what, t) => console.log(`TC save cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp })}`);
const KEEP = Uint8Array.from({ length: 640 }, (_, i) => (i * 11 + 5) & 0xff);
const OTHER = textFile("other\n");

/** SYSTEM on A: with A_FILES, WORK on B: with KEEP.DAT, OTHER.TXT and B_FILES, VOL the rest of B's description. */
function card(b = {}, { a = {}, vol = {} } = {}) {
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: a },
    { geometry: "G1M", label: "WORK", mount: "B", files: { "KEEP.DAT": KEEP, "OTHER.TXT": OTHER, ...b }, ...vol },
  ]);
  return image;
}

/** The bytes a save writes for TEXT: a 1Ah and padding unless the old file had none and TEXT fills whole records. */
function saved(text, eof = true) {
  const b = Buffer.from(text, "latin1");
  const part = b.length % 128;
  const out = Buffer.alloc((Math.floor(b.length / 128) + (eof || part ? 1 : 0)) * 128, 0x1a);
  b.copy(out);
  return out;
}

/** Panel N's files: name, records and mark, in listed order, and the cursor's name. */
function panel(m, n) {
  const base = tcSym(n ? "PAN1" : "PAN0");
  const count = word(m, base + 4), tab = word(m, base + 10), mrk = word(m, base + 12);
  const files = Array.from({ length: count }, (_, i) => {
    const raw = String.fromCharCode(...Array.from({ length: 11 }, (_, k) => m.read(tab + 14 * i + k)));
    const ext = raw.slice(8).trim();
    const at = tab + 14 * i + 11;
    return { name: raw.slice(0, 8).trim() + (ext ? `.${ext}` : ""), records: m.read(at) | (m.read(at + 1) << 8) | (m.read(at + 2) << 16), marked: (m.read(mrk + (i >> 3)) >> (i & 7)) & 1 };
  });
  return { files, cursor: files[word(m, base + 6)]?.name };
}
const marked = (p) => p.files.filter((f) => f.marked).map((f) => f.name);
const size = (p, name) => p.files.find((f) => f.name === name)?.records;

/** Make NAME current in the active panel, from its first file. */
function pick(m, name) {
  const at = panel(m, m.read(tcSym("ACTIVE"))).files.findIndex((f) => f.name === name);
  assert.ok(at >= 0, `${name} listed`);
  press(m, KEY.LEFT, KEY.CTRL);
  for (let i = 0; i < at; i += 1) press(m, KEY.DOWN);
}

const f4 = (m) => measure(m, () => press(m, KEY.EDIT, undefined, waiting));
const key = (m, k, mod) => press(m, k, mod, waiting);

/** Confirm the exit prompt, with room for a long save. */
const exitSave = (m) => measure(m, () => {
  key(m, KEY.ESC);
  type(m, "y", 2_000_000_000);
});

/** B:'s files on the host, each name with its bytes. */
const filesOf = (image, drive = "B") => {
  const v = volume(image, drive);
  return Object.fromEntries(v.list().map((f) => [f.name, Buffer.from(v.read(f.name))]));
};

/** Both volumes consistent and the files no save touched intact. */
function intact(image) {
  for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), [], `${d}: consistent`);
  const b = filesOf(image);
  assert.ok(b["KEEP.DAT"].equals(Buffer.from(KEEP)), "KEEP.DAT intact");
  assert.ok(b["OTHER.TXT"].equals(Buffer.from(OTHER)), "OTHER.TXT intact");
}

test("Ctrl-S keeps the editor open and a second save uses the new record count", () => {
  const old = "a".repeat(127);
  const image = card({ "NOTE.TXT": textFile(old) });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  pick(m, "NOTE.TXT");
  f4(m);
  type(m, "x");
  const gap = word(m, tcSym("GAP"));
  type(m, "\x13", 2_000_000_000);
  assert.ok(inEditor(m));
  assert.equal(word(m, tcSym("GAP")), gap, "the cursor stays after x");
  assert.equal(rows(m)[3], pad("Saved"));
  assert.deepEqual(filesOf(image)["NOTE.TXT"], saved(`x${old}`));
  type(m, "\x13");
  assert.equal(rows(m)[3], pad("Unchanged"));
  type(m, "y\x13", 2_000_000_000);
  assert.deepEqual(filesOf(image)["NOTE.TXT"], saved(`xy${old}`));
  key(m, KEY.ESC);
  assert.ok(!inEditor(m), "Escape leaves without a second save prompt");
  assert.equal(size(panel(m, 1), "NOTE.TXT"), 2);
  intact(image);
  quit(m);
  reset(m);
  assert.deepEqual(filesOf(image)["NOTE.TXT"], saved(`xy${old}`));
});

for (const end of ["last", "first"]) {
  test(`a mismatch in the ${end} file record leaves the original intact`, () => {
    const old = textFile("0123456789".repeat(64));
    const image = card({ "NOTE.TXT": old });
    const m = tcMachine(image);
    launch(m);
    press(m, KEY.TAB);
    pick(m, "NOTE.TXT");
    f4(m);
    type(m, "x");

    const records = saved("x" + "0123456789".repeat(64)).length / 128;
    const target = end === "last" ? 1 : records;
    const step = m.step.bind(m), same = tcSym("SAME"), stage = tcSym("STAGE");
    let compared = 0;
    m.step = () => {
      if (m.pc === same && m.read(stage) === 4 && m.cpu.cpu.b === 128 && ++compared === target) {
        m.write(0x80, m.read(0x80) ^ 1);
      }
      return step();
    };
    try {
      type(m, "\x13", 2_000_000_000);
    } finally {
      m.step = step;
    }
    assert.equal(compared, target);
    assert.match(rows(m)[0], /verify/i);
    const files = filesOf(image, "B");
    assert.deepEqual(files["NOTE.TXT"], Buffer.from(old));
    assert.equal(files["NOTE.BAK"], undefined);
    assert.equal(files["NOTE.$$$"], undefined);
    intact(image);
  });
}

/** Reset M and run to the prompt. */
function reset(m) {
  m.reset();
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
}

/** The names a failure screen lists, by role, from rows 1 to 3. */
const roles = (r) => r.slice(1).flatMap((l) => {
  const x = l.match(/^(Old|New|Left|File|Check) +B:(\S+) *$/);
  return x ? [{ role: x[1], name: x[2] }] : l.trim() ? [{ role: "?", name: l }] : [];
});

/** A copy of IMAGE with every directory entry of B:FROM renamed TO: the manual recovery of a split name. */
function renamed(image, from, to) {
  const copy = image.slice();
  const v = volume(copy, "B");
  const key = (n) => { const [b, e = ""] = n.split("."); return Buffer.from(b.padEnd(8) + e.padEnd(3), "latin1"); };
  for (const e of v.scan()) if (e.name === from) v.entry(e.index).set(key(to), 1);
  return copy;
}

/**
 * The card as the failure screen LIST says: exactly the names listed of the
 * three, an Old name holding OLD's bytes and a New one NEW's. Two names with
 * one role hold one file split between them: renaming one to the other
 * gives it back whole.
 */
function judge(image, list, old, next) {
  const b = filesOf(image);
  for (const n of ["NOTE.TXT", "NOTE.BAK", "NOTE.$$$"]) {
    if (!list.some((s) => s.name === n && s.role === "Check")) assert.equal(n in b, list.some((s) => s.name === n), `${n} as the LCD lists it`);
  }
  for (const [role, want] of [["Old", old], ["New", next]]) {
    const names = list.filter((s) => s.role === role).map((s) => s.name);
    if (names.length === 1) assert.ok(b[names[0]].equals(want), `${role} ${names[0]} holds its bytes`);
    if (names.length === 2) {
      const [x, y] = names;
      assert.ok(filesOf(renamed(image, y, x))[x].equals(want), `${role} split as ${x} and ${y}, renamed whole`);
    }
  }
  assert.ok(!list.some((s) => s.role === "?"), "every row a name");
}

for (const [eol, label] of [["\r\n", "CR LF"], ["\n", "LF"]]) {
  test(`Save on exit with ${label} line ends saves, returns to both panels with the size, cursor and marks, and survives a reset`, () => {
    const old = `alpha${eol}beta${eol}`.padEnd(127, "-");
    const image = card({ "NOTE.TXT": textFile(old, { eol: "\n" }) });
    const m = tcMachine(image);
    launch(m);
    press(m, KEY.SPACE); // A:'s first file marked
    press(m, KEY.TAB);
    pick(m, "KEEP.DAT");
    press(m, KEY.SPACE);
    pick(m, "OTHER.TXT");
    press(m, KEY.SPACE);
    pick(m, "NOTE.TXT");
    const before = panel(m, 1), a = panel(m, 0);
    assert.equal(size(before, "NOTE.TXT"), 1);
    const open = f4(m);
    cost("E on NOTE.TXT", open);
    key(m, KEY.DOWN);
    type(m, "!");
    const text = old.replace(`${eol}beta`, `${eol}!beta`);
    const t = exitSave(m);
    cost("Save on exit, one record to two", t);
    assert.ok(!inEditor(m), "back in TC");
    const after = panel(m, 1);
    assert.equal(rows(m)[3], note("Saved"));
    assert.equal(size(after, "NOTE.TXT"), 2, "the new size listed");
    assert.equal(after.cursor, "NOTE.TXT", "the cursor on the saved file");
    assert.deepEqual(marked(after), marked(before), "the marks by name");
    assert.ok(rows(m).some((r) => r === `>${"NOTE.TXT".padEnd(12)} ${"256".padStart(6)}`), "the size shown");
    assert.deepEqual(panel(m, 0), a, "the other panel untouched");
    assert.ok(t.sp >= tcSym("STKBASE"), "the stack in its own bytes");
    assert.equal(t.bdos[23], 2, "two renames");
    assert.equal(t.bdos[19], 1, "one delete, of NOTE.BAK");
    const b = filesOf(image);
    assert.ok(b["NOTE.TXT"].equals(saved(text)), "the text, a 1Ah and padding");
    assert.deepEqual(Object.keys(b).sort(), ["KEEP.DAT", "NOTE.TXT", "OTHER.TXT"]);
    intact(image);
    quit(m);
    reset(m);
    assert.ok(filesOf(image)["NOTE.TXT"].equals(saved(text)), "the same after a reset");
    launch(m);
    press(m, KEY.TAB);
    pick(m, "NOTE.TXT");
    press(m, KEY.VIEW, undefined, waiting);
    assert.equal(word(m, tcSym("LEN")), text.length);
    assert.equal(String.fromCharCode(...Array.from({ length: text.length }, (_, i) => m.read(TEXT + i))), text, "reopened with V");
    key(m, KEY.ESC);
    quit(m);
    assert.deepEqual(m.violations, []);
  });
}

test("repeated saves on two panels showing one volume: both read again, sizes, cursors and marks kept, down to an empty text", () => {
  const image = tcCard([{ geometry: "G1M", label: "SYSTEM", mount: "A", files: { "KEEP.DAT": KEEP, "NOTE.TXT": textFile("one\n"), "OTHER.TXT": OTHER } }]);
  const m = tcMachine(image);
  launch(m);
  pick(m, "OTHER.TXT");
  press(m, KEY.SPACE);
  press(m, KEY.TAB);
  pick(m, "KEEP.DAT");
  press(m, KEY.SPACE);
  pick(m, "NOTE.TXT");
  press(m, KEY.TAB); // panel 0, OTHER.TXT marked
  pick(m, "NOTE.TXT");
  const marks = [marked(panel(m, 0)), marked(panel(m, 1))];
  let text = "one\r\n";
  const steps = [
    [() => type(m, "two\r"), (t) => `two\r\n${t}`],
    [() => type(m, "x".repeat(130)), (t) => `${"x".repeat(130)}${t}`],
    [() => { (key(m, KEY.RIGHT, KEY.CTRL), key(m, KEY.RIGHT, KEY.CTRL)); type(m, "\b".repeat(140)); }, () => ""],
  ];
  for (const [i, [keys, next]] of steps.entries()) {
    f4(m);
    keys();
    text = next(text);
    const t = exitSave(m);
    cost(`save ${i + 1}, ${text.length} bytes`, t);
    assert.equal(rows(m)[3], note("Saved"), `save ${i + 1}`);
    const want = saved(text);
    assert.ok(filesOf(image, "A")["NOTE.TXT"].equals(want), `save ${i + 1}: the bytes`);
    for (const n of [0, 1]) {
      const p = panel(m, n);
      assert.equal(size(p, "NOTE.TXT"), want.length / 128, `save ${i + 1}: panel ${n}'s size`);
      assert.equal(p.cursor, "NOTE.TXT", `save ${i + 1}: panel ${n}'s cursor`);
      assert.deepEqual(marked(p), marks[n], `save ${i + 1}: panel ${n}'s marks`);
    }
    assert.deepEqual(Object.keys(filesOf(image, "A")).sort(), ["CMDR.COM", "KEEP.DAT", "NOTE.TXT", "OTHER.TXT"]);
  }
  assert.equal(filesOf(image, "A")["NOTE.TXT"].length, 128, "an empty text keeps its 1Ah record");
  quit(m);
  reset(m);
  assert.deepEqual(volume(image, "A").verify(), []);
  assert.ok(filesOf(image, "A")["KEEP.DAT"].equals(Buffer.from(KEEP)));
  assert.deepEqual(m.violations, []);
});

test("record forms: whole records with and without a 1Ah, an empty file and one byte past a record", () => {
  const files = {
    "FULL.TXT": textFile("A".repeat(128), { eof: false }),
    "EXACT.TXT": textFile("B".repeat(128), { pad: 0x1a }),
    "EMPTY.TXT": new Uint8Array(0),
    "HI.TXT": new Uint8Array(0),
    "PAST.TXT": textFile("C".repeat(128), { eof: false }),
  };
  const image = card(files);
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  for (const [name, keys, text, eof] of [
    ["FULL.TXT", ">\bZ", `Z${"A".repeat(127)}`, false],
    ["EXACT.TXT", ">\bZ", `Z${"B".repeat(127)}`, true],
    ["EMPTY.TXT", "a\b", "", false],
    ["HI.TXT", "hi\r", "hi\r\n", false],
    ["PAST.TXT", "D", `D${"C".repeat(128)}`, false],
  ]) {
    pick(m, name);
    f4(m);
    if (keys[0] === ">") key(m, KEY.RIGHT); // then Backspace takes the first character
    type(m, keys.replace(">", ""));
    exitSave(m);
    assert.equal(rows(m)[3], note("Saved"), name);
    const b = filesOf(image)[name];
    assert.ok(b.equals(saved(text, eof)), `${name}: ${b.length} bytes`);
  }
  assert.equal(filesOf(image)["FULL.TXT"].length, 128, "no 1Ah where the old file had none");
  assert.equal(filesOf(image)["EXACT.TXT"].length, 256, "a 1Ah record where it had one");
  assert.equal(filesOf(image)["EMPTY.TXT"].length, 0, "still empty");
  intact(image);
  quit(m);
  assert.deepEqual(m.violations, []);
});

// (0006h) lowered so the text's capacity is CAP bytes: a text filling it
// exactly saves, and the room TC needs to restore marks by name after a
// save is checked before anything is written.

/** TC on a card with T.TXT of N text bytes, (0006h) at TEXT + CAP. */
function limited(n, cap) {
  const image = card({ "T.TXT": textFile("Z".repeat(n)) });
  const m = tcMachine(image);
  enter(m);
  const ceiling = TEXT + cap, bdos = word(m, 6);
  [0xc3, bdos & 0xff, bdos >> 8].forEach((b, i) => m.write(ceiling + i, b));
  m.write(6, ceiling & 0xff);
  m.write(7, ceiling >> 8);
  settle(m);
  press(m, KEY.TAB);
  pick(m, "T.TXT");
  return { image, m, ceiling, bdos };
}

test("Replace refuses growth at capacity and accepts an empty replacement", () => {
  const { image, m } = limited(4, 4);
  const before = filesOf(image)["T.TXT"];
  f4(m);
  type(m, "\x12ZZ\rXYZ\r");
  key(m, KEY.ENTER);
  assert.deepEqual(rows(m).slice(0, 1), [pad("ZZZZ")]);
  assert.equal(rows(m)[3], pad("Text full"));
  type(m, "\x12\r\b\b\b\r");
  key(m, KEY.ENTER);
  key(m, KEY.ESC);
  assert.equal(rows(m)[0], pad("ZZ"));
  key(m, KEY.ESC);
  type(m, "n");
  assert.deepEqual(filesOf(image)["T.TXT"], before, "replacing only changes the buffer");
  quit(m);
});

// The capacity is also the room a save needs for a panel's names: 5,760 bytes.
for (const cap of [5800, 5888]) {
  test(`a text that fills a ${cap}-byte capacity exactly saves, and one more byte is refused`, () => {
    const { image, m, ceiling, bdos } = limited(cap - 1, cap);
    f4(m);
    type(m, "y");
    assert.equal(rows(m)[3], pad(""), "the last byte fits");
    type(m, "y");
    assert.equal(rows(m)[3], pad("Text full"), "one beyond is refused");
    const t = exitSave(m);
    cost(`Save on exit at the ${cap}-byte limit`, t);
    assert.equal(rows(m)[3], note("Saved"));
    assert.ok(filesOf(image)["T.TXT"].equals(saved(`y${"Z".repeat(cap - 1)}`)));
    assert.deepEqual([m.read(ceiling), word(m, ceiling + 1)], [0xc3, bdos], "the jump at the ceiling intact");
    intact(image);
    quit(m);
    assert.deepEqual(m.violations, []);
  });
}

test("too little room above WsEnd to restore a panel's names refuses before a write, a record more saves", () => {
  const need = 45 * 128 - (TEXT - tcSym("WSEND"));
  for (const [cap, want] of [[need - 1, "No room"], [need, "Saved"]]) {
    const { image, m } = limited(10, cap);
    const before = image.slice();
    f4(m);
    type(m, "y");
    const w = cardWrites(m);
    exitSave(m);
    if (want === "Saved") {
      assert.equal(rows(m)[3], note("Saved"));
      assert.ok(filesOf(image)["T.TXT"].equals(saved(`y${"Z".repeat(10)}`)));
    } else {
      assert.deepEqual(rows(m), ["No room    check", "Old   B:T.TXT", "", ""].map(pad));
      assert.equal(w.blocks.length, 0, "nothing written");
      key(m, KEY.SPACE);
      assert.ok(inEditor(m));
      assert.equal(rows(m)[3], KEPT);
      key(m, KEY.ESC);
      type(m, "n");
      assert.equal(rows(m)[3], note("Cancelled"));
      assert.ok(Buffer.from(image).equals(Buffer.from(before)));
    }
    quit(m);
  }
});

// Refusals before any write: the screen, then the editor with the text and
// the card unchanged. Existing scratch and backup names, hidden or not, are
// listed as File and never touched.

const REFUSALS = [
  ["a read-only file", { "NOTE.TXT": { bytes: textFile("note\n"), readOnly: true } }, {}, ["Read-only  check", "Old   B:NOTE.TXT"]],
  ["a read-only volume", {}, { vol: { readOnly: true } }, ["Read-only  check", "Old   B:NOTE.TXT"]],
  ["NOTE.$$$ there", { "NOTE.$$$": KEEP }, {}, ["Exists     check", "Old   B:NOTE.TXT", "File  B:NOTE.$$$"]],
  ["NOTE.$$$ there, hidden", { "NOTE.$$$": { bytes: KEEP, system: true } }, {}, ["Exists     check", "Old   B:NOTE.TXT", "File  B:NOTE.$$$"]],
  ["NOTE.BAK there", { "NOTE.BAK": KEEP }, {}, ["Exists     check", "Old   B:NOTE.TXT", "File  B:NOTE.BAK"]],
  ["NOTE.BAK there, hidden", { "NOTE.BAK": { bytes: KEEP, system: true } }, {}, ["Exists     check", "Old   B:NOTE.TXT", "File  B:NOTE.BAK"]],
  ["both there", { "NOTE.BAK": KEEP, "NOTE.$$$": KEEP }, {}, ["Exists     check", "Old   B:NOTE.TXT", "File  B:NOTE.BAK", "File  B:NOTE.$$$"]],
];

for (const [what, files, opts, screen] of REFUSALS) {
  test(`Save on exit with ${what}: ${screen[0].trim()}, nothing written, the text kept`, () => {
    const image = card({ "NOTE.TXT": textFile("note\n"), ...files }, opts);
    const m = tcMachine(image);
    launch(m);
    const before = image.slice();
    press(m, KEY.TAB);
    pick(m, "NOTE.TXT");
    f4(m);
    type(m, "Q");
    const w = cardWrites(m);
    const t = exitSave(m);
    cost(`refused, ${what}`, t);
    assert.deepEqual(rows(m), [...screen, "", "", ""].slice(0, 4).map(pad));
    assert.equal(w.blocks.length, 0, "nothing written");
    key(m, KEY.SPACE);
    assert.ok(inEditor(m), "the editor again");
    assert.deepEqual(rows(m), [pad("Qnote"), pad(""), pad(""), KEPT], "the text kept");
    key(m, KEY.ESC);
    type(m, "n");
    assert.equal(rows(m)[3], note("Cancelled"));
    assert.ok(Buffer.from(image).equals(Buffer.from(before)), "the card unchanged");
    quit(m);
    assert.deepEqual(m.violations, []);
  });
}

test("software protection, a changed size and a changed volume refuse before a write", () => {
  for (const [what, poke, want] of [
    ["protected by function 28", (m) => m.write(tcSym("INITRO"), 2), ["Read-only  check", "Old   B:NOTE.TXT"]],
    ["its size changed", (m) => { const p = panel(m, 1), i = p.files.findIndex((f) => f.name === "NOTE.TXT"); m.write(word(m, tcSym("PAN1") + 10) + 14 * i + 11, 2); }, ["Changed    check", "Old   B:NOTE.TXT"]],
    ["the volume changed", (m) => m.write(tcSym("PAN1") + tcSym("PID"), m.read(tcSym("PAN1") + tcSym("PID")) ^ 1), ["Changed    check"]],
  ]) {
    const image = card({ "NOTE.TXT": textFile("note\n") });
    const m = tcMachine(image);
    launch(m);
    const before = image.slice();
    press(m, KEY.TAB);
    pick(m, "NOTE.TXT");
    f4(m);
    type(m, "Q");
    poke(m);
    const w = cardWrites(m);
    exitSave(m);
    assert.deepEqual(rows(m), [...want, "", "", ""].slice(0, 4).map(pad), what);
    assert.equal(w.blocks.length, 0, `${what}: nothing written`);
    key(m, KEY.SPACE);
    assert.deepEqual(rows(m)[3], KEPT);
    key(m, KEY.ESC);
    type(m, "n");
    assert.ok(Buffer.from(image).equals(Buffer.from(before)), `${what}: the card unchanged`);
    quit(m);
  }
});

test("$$$, $$0 and BAK types open to view only, so E never saves over a scratch or backup file", () => {
  const image = card({ "X.$$$": textFile("dollar\n"), "Y.BAK": textFile("backup\n"), "Z.$$0": textFile("zero\n"), "Z.$$$": textFile("zed\n") });
  const before = filesOf(image);
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  for (const name of ["X.$$$", "Y.BAK", "Z.$$0", "Z.$$$"]) {
    pick(m, name);
    f4(m);
    type(m, "+");
    type(m, "\x13");
    assert.equal(rows(m)[3], pad("View only"), name);
    key(m, KEY.ESC);
    assert.ok(!inEditor(m), name);
  }
  assert.deepEqual(filesOf(image), before);
  intact(image);
  quit(m);
});

// Full media: the unchecked copy is deleted, the old file stays, and a
// shorter text then fits where the longer one did not.

test("a full disk: Disk full while writing, NOTE.$$$ deleted, then a shorter text saves", () => {
  const block = volume(card(), "B").blockBytes;
  const old = Array.from({ length: Math.ceil(block / 20) + 4 }, (_, i) => `line ${String(i).padStart(3, "0")} of the text`).join("\n") + "\n";
  const free = volume(card({ "NOTE.TXT": textFile(old) }), "B").freeBytes();
  const image = card({ "NOTE.TXT": textFile(old), "FILL.DAT": new Uint8Array(free - block).fill(7) });
  assert.equal(volume(image, "B").freeBytes(), block, "one block free");
  assert.ok(textFile(old).length > block, "the old file takes two");
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  pick(m, "NOTE.TXT");
  f4(m);
  key(m, KEY.RIGHT);
  type(m, "\b");
  const t = exitSave(m);
  cost("Disk full", t);
  assert.deepEqual(rows(m), ["Disk full  write", "Old   B:NOTE.TXT", "", ""].map(pad));
  assert.ok(filesOf(image)["NOTE.TXT"].equals(Buffer.from(textFile(old))), "the old file");
  assert.ok(!("NOTE.$$$" in filesOf(image)), "the unchecked copy deleted");
  key(m, KEY.SPACE);
  assert.equal(rows(m)[3], KEPT);
  (key(m, KEY.RIGHT, KEY.CTRL), key(m, KEY.RIGHT, KEY.CTRL));
  const length = () => word(m, edSym("GAP")) - TEXT;
  while (length() >= block) type(m, "\b".repeat(Math.min(48, length() - block + 1)));
  const text = length();
  assert.ok(text < block, `${text} bytes left`);
  exitSave(m);
  assert.equal(rows(m)[3], note("Saved"), "the space came back");
  assert.equal(filesOf(image)["NOTE.TXT"].length, Math.ceil((text + 1) / 128) * 128);
  intact(image);
  quit(m);
  reset(m);
  intact(image);
  assert.deepEqual(m.violations, []);
});

/** A two-extent text: 140 records of numbered lines. */
const LONG = Array.from({ length: 280 }, (_, i) => `${String(i).padStart(4, "0")} ${"abcdefghijklmnopqrstuvwxyz".repeat(2)}`.slice(0, 62)).join("\n") + "\n";

for (const [names, files, want, left] of [
  ["NOTE.TXT and 253 more", 253, "Dir full   make", []],
  ["a two-extent NOTE.TXT and 251 more", 251, "Dir full   write", []],
]) {
  test(`a full directory with ${names}: ${want.trim()}, NOTE.$$$ gone and the old file whole`, () => {
    const big = files === 251;
    const fill = Object.fromEntries(Array.from({ length: files }, (_, i) => [`F${i}.DAT`, new Uint8Array(1)]));
    const old = big ? LONG : "note\n";
    const image = card({ "NOTE.TXT": textFile(old), ...fill });
    const m = tcMachine(image);
    launch(m);
    press(m, KEY.TAB);
    pick(m, "NOTE.TXT");
    const free = volume(image, "B").freeBytes();
    f4(m);
    type(m, "+");
    const t = exitSave(m);
    cost(want.trim(), t);
    assert.deepEqual(rows(m), [want, "Old   B:NOTE.TXT", ...left, "", ""].slice(0, 4).map(pad));
    key(m, KEY.SPACE);
    key(m, KEY.ESC);
    type(m, "n");
    assert.equal(rows(m)[3], note("Cancelled"));
    quit(m);
    reset(m);
    intact(image);
    assert.ok(filesOf(image)["NOTE.TXT"].equals(Buffer.from(textFile(old))));
    assert.ok(!("NOTE.$$$" in filesOf(image)));
    assert.equal(volume(image, "B").freeBytes(), free, "every block back");
  });
}

// Refused writes: every block write of a small save, then every directory
// write of a two-extent one. The screen must say what the card holds after
// a reset. After the card heals, a retry saves when the old file was not
// yet renamed, and is refused when it was, naming what is there.

/** Save NOTE.TXT holding OLD with "+" typed, card writes refused from the Nth: the screen and the retry's. */
function refused(old, n) {
  const image = card({ "NOTE.TXT": textFile(old) });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  pick(m, "OTHER.TXT");
  press(m, KEY.SPACE);
  pick(m, "NOTE.TXT");
  f4(m);
  type(m, "+");
  const w = cardWrites(m, n);
  const t = exitSave(m);
  const screen = rows(m);
  w.heal();
  const out = { image, m, w, t, screen, list: roles(screen) };
  if (screen[3] === note("Saved")) return out;
  key(m, KEY.SPACE);
  assert.ok(inEditor(m), "the editor again");
  assert.equal(rows(m)[3], KEPT, "the text kept");
  out.retry = exitSave(m);
  out.again = rows(m);
  if (out.again[3] !== note("Saved")) {
    key(m, KEY.SPACE);
    key(m, KEY.ESC);
    type(m, "n");
    assert.equal(rows(m)[3], note("Cancelled"));
  }
  const p = panel(m, 1);
  assert.equal(p.cursor, size(p, "NOTE.TXT") === undefined ? "KEEP.DAT" : "NOTE.TXT", "the cursor by name, or the first file when its name is gone");
  assert.deepEqual(marked(p), ["OTHER.TXT"], "the marks by name");
  assert.deepEqual(p.files.map((f) => f.name).sort(), Object.keys(filesOf(image)).sort(), "the panel read again after the writes");
  quit(m);
  reset(m);
  return out;
}

/** The checks on a refused save R of OLD becoming NEXT. */
function check(r, old, next) {
  const { screen, list, again, image } = r;
  const stage = screen[0].slice(11).trim();
  assert.notEqual(screen[3], note("Saved"), "not saved");
  assert.match(screen[0], /^(Write fail|Dir full  |Disk full |Bad copy  |Split name) (make|write|close|verify|backup|rename|delete)/);
  if (["make", "write", "close", "verify"].includes(stage)) {
    assert.ok(list.every((s) => ["Old", "Left", "Check"].includes(s.role)), "only Old, Left or Check before a rename");
    assert.equal(again[3], note("Saved"), "the retry saves");
    assert.ok(filesOf(image)["NOTE.TXT"].equals(next), "the retry's bytes after a reset");
    assert.ok(!("NOTE.$$$" in filesOf(image)) && !("NOTE.BAK" in filesOf(image)), "nothing left");
  } else {
    assert.match(again[0], /^(Exists |Changed) +check/, "no claim on what is left");
    if (!list.some((s) => s.role === "Check")) assert.deepEqual(roles(again).map((s) => s.name), list.map((s) => s.name), "the retry names the same files");
    assert.equal(r.retry.writes, 0, "the refused retry wrote nothing");
    judge(image, list, old, next);
    const retryList = roles(again);
    for (const { name, role } of list) {
      if (role !== "Check") assert.equal(retryList.find(s => s.name === name)?.role, role, name);
    }
    judge(image, retryList, old, next);
  }
  intact(image);
  return `${screen[0].trim()}: ${list.map((s) => `${s.role} ${s.name}`).join(", ")}`;
}

test("writes refused from each block write of a one-record save: the screen matches the card, and the retry", () => {
  const old = "note\n", next = saved("+note\r\n");
  const clean = refused(old, Infinity);
  assert.equal(clean.screen[3], note("Saved"));
  cost("one-record save", clean.t);
  const dir = dirBlocks(clean.image, "B");
  console.log(`TC save cost one-record block writes: ${clean.w.blocks.map((b) => (dir.has(b) ? "D" : "d")).join("")}`);
  const seen = new Set();
  for (let n = 0; n < clean.w.blocks.length; n += 1) {
    const r = refused(old, n);
    seen.add(check(r, Buffer.from(textFile(old)), next));
  }
  console.log(`TC save cost one-record outcomes: ${[...seen].join(" | ")}`);
  for (const stage of ["make", "close", "backup", "rename", "delete"]) assert.ok([...seen].some((o) => o.includes(` ${stage}:`)), `a refusal at ${stage}`);
});

test("writes refused from each directory write of a two-extent save, including part way through each rename", () => {
  const old = Buffer.from(textFile(LONG)), next = saved(`+${LONG.replace(/\n/g, "\r\n")}`);
  assert.ok(old.length > 16384, "two extents");
  const clean = refused(LONG, Infinity);
  cost(`two-extent save, ${next.length / 128} records`, clean.t);
  const dir = dirBlocks(clean.image, "B");
  const at = clean.w.blocks.flatMap((b, i) => (dir.has(b) ? [i] : []));
  console.log(`TC save cost two-extent directory writes at: ${at.join(", ")} of ${clean.w.blocks.length}`);
  const outcomes = [];
  for (const n of [...at, 1, Math.floor(clean.w.blocks.length / 2)]) {
    const r = refused(LONG, n);
    outcomes.push(`${n} ${check(r, old, next)}`);
  }
  console.log(`TC save cost two-extent outcomes: ${outcomes.join(" | ")}`);
  assert.ok(outcomes.some((o) => /Split name backup: Old NOTE.TXT, Old NOTE.BAK, New NOTE.\$\$\$/.test(o)), "the old file split by its rename");
  assert.ok(outcomes.some((o) => /Split name rename: New NOTE.TXT, Old NOTE.BAK, New NOTE.\$\$\$/.test(o)), "the new file split by its rename");
});

for (const refusal of ["Changed", "Read-only"]) {
  test(`Save on exit after failed cleanup and ${refusal} refuses without deleting`, () => {
    const image = card({ "NOTE.TXT": textFile("old\n") });
    const m = tcMachine(image);
    launch(m);
    press(m, KEY.TAB);
    pick(m, "NOTE.TXT");
    f4(m);
    type(m, "z");
    const w = cardWrites(m, 1);
    exitSave(m);
    assert.equal(rows(m)[0], pad("Write fail close"));
    assert.equal(m.read(tcSym("OWN")), 1);
    w.heal();
    key(m, KEY.SPACE);
    const id = tcSym("PAN1") + tcSym("PID");
    if (refusal === "Changed") m.write(id, m.read(id) ^ 1);
    else m.write(tcSym("INITRO"), 2);
    const before = image.slice();
    const retry = exitSave(m);
    assert.equal(rows(m)[0], pad(refusal.padEnd(11) + "check"));
    assert.equal(retry.bdos[19], undefined);
    assert.equal(retry.writes, 0);
    assert.deepEqual(image, before);
    key(m, KEY.SPACE);
    assert.ok(inEditor(m));
    assert.equal(rows(m)[3], KEPT);
  });
}
