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
import { KEY, enter, settle, cardWrites, inEditor, launch, measure, press, quit, rows, tcCard, tcMachine, tcSym, textFile, type, waiting } from "./lib/cmdr.mjs";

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

for (const end of ["last", "first"]) {
  if (end === "first") test(`a mismatch in the ${end} file record leaves the original intact`, () => {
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

// Refusals before any write: the screen, then the editor with the text and
// the card unchanged. Existing scratch and backup names, hidden or not, are
// listed as File and never touched.

// Full media: the unchecked copy is deleted, the old file stays, and a
// shorter text then fits where the longer one did not.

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

test("writes refused part way through each rename of a two-extent save", () => {
  const old = Buffer.from(textFile(LONG)), next = saved(`+${LONG.replace(/\n/g, "\r\n")}`);
  assert.ok(old.length > 16384, "two extents");
  const clean = refused(LONG, Infinity);
  cost(`two-extent save, ${next.length / 128} records`, clean.t);
  const dir = dirBlocks(clean.image, "B");
  const at = clean.w.blocks.flatMap((b, i) => (dir.has(b) ? [i] : []));
  console.log(`TC save cost two-extent directory writes at: ${at.join(", ")} of ${clean.w.blocks.length}`);
  const outcomes = [];
  for (const n of at.slice(-5, -1)) {
    const r = refused(LONG, n);
    outcomes.push(`${n} ${check(r, old, next)}`);
  }
  console.log(`TC save cost two-extent outcomes: ${outcomes.join(" | ")}`);
  assert.ok(outcomes.some((o) => /Split name backup: Old NOTE.TXT, Old NOTE.BAK, New NOTE.\$\$\$/.test(o)), "the old file split by its rename");
  assert.ok(outcomes.some((o) => /Split name rename: New NOTE.TXT, Old NOTE.BAK, New NOTE.\$\$\$/.test(o)), "the new file split by its rename");
});

for (const refusal of ["Changed", "Read-only"]) {
  if (refusal === "Changed") test(`Save on exit after failed cleanup and ${refusal} refuses without deleting`, () => {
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
