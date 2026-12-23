import { tecos } from "../tools/platform.mjs";
// KG-TC8: the editor's line selection and its clipboard. Shift with Up or
// Down selects whole lines, shown by a * in each row's last cell. Ctrl-C
// copies them to TC.CLP on the edited file's drive in LIVE's form (lines
// ending CR LF, then 1Ah), Ctrl-X copies and deletes, Ctrl-V pastes above
// the cursor's line with the text's own line ends, Backspace deletes a
// selection without the clipboard, Ctrl-Y deletes the line and Escape drops
// a selection. Emulator evidence on the LCD with the matrix keyboard.

import { test } from "node:test";
import assert from "node:assert/strict";
const { volume } = await tecos("test/lib/fixtures.mjs");
import { KEY, enter, settle, body, cardWrites, ctrl, inEditor, launch, measure, names, press, quit, reboot, rows, tcCard, tcMachine, tcSym, textFile, type, waiting } from "./lib/tc.mjs";

const pad = (t) => t.padEnd(20);
const note = (t) => ` ${t}`.padEnd(20);
const star = (t) => `${t.padEnd(19)}*`;
const cost = (what, t) => console.log(`TC clip cost ${what}: ${JSON.stringify({ ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes })}`);
const key = (m, k, mod) => press(m, k, mod, waiting);
const FOUR = "one\ntwo\nthree\nfour\n";

/** The bytes Commander writes to TC.CLP for TEXT's lines. */
function clip(text) {
  const b = Buffer.from(`${text.replace(/\n/g, "\r\n")}\x1a`, "latin1");
  const out = Buffer.alloc(Math.ceil(b.length / 128) * 128, 0x1a);
  b.copy(out);
  return out;
}

function card(b, vol = {}) {
  return tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G8M", label: "WORK", mount: "B", files: b, ...vol },
  ]);
}

/** Commander on IMAGE with B:NAME open by KEY, E unless given. */
function open(image, name = "A.TXT", by = KEY.EDIT) {
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  press(m, KEY.LEFT, KEY.CTRL);
  for (let i = 0; i < 40 && !rows(m).some((r) => r.startsWith(`>${name}`)); i += 1) press(m, KEY.DOWN);
  assert.ok(rows(m).some((r) => r.startsWith(`>${name}`)), `${name} under the cursor`);
  press(m, by, undefined, waiting);
  assert.ok(inEditor(m));
  return m;
}

const fileOf = (image, name) => volume(image, "B").list().some((f) => f.name === name) ? Buffer.from(volume(image, "B").read(name)) : undefined;

test("Shift with Down selects lines with a * on each, Ctrl-C writes them to TC.CLP and leaves the text unchanged", () => {
  const image = card({ "A.TXT": textFile(FOUR) });
  const m = open(image);
  key(m, KEY.DOWN);
  key(m, KEY.DOWN, KEY.SHIFT);
  assert.deepEqual(rows(m), [pad("one"), star("two"), star("three"), pad("four")]);
  key(m, KEY.UP, KEY.SHIFT);
  assert.deepEqual(rows(m), [pad("one"), star("two"), pad("three"), pad("four")], "it shrinks to the line it began on");
  key(m, KEY.DOWN, KEY.SHIFT);
  const t = measure(m, () => ctrl(m, "c"));
  cost("Ctrl-C of two lines", t);
  assert.deepEqual(rows(m), [pad("one"), pad("two"), pad("three"), pad("Copied to TC.CLP")], "said, and the selection dropped");
  assert.ok(fileOf(image, "TC.CLP").equals(clip("two\nthree\n")), "TC.CLP holds the lines");
  key(m, KEY.ESC);
  assert.ok(!inEditor(m), "unchanged text leaves without a question");
  assert.ok(names(m, 1).includes("TC.CLP"), "the panel lists the clipboard");
  assert.ok(fileOf(image, "A.TXT").equals(Buffer.from(textFile(FOUR))), "the file as it was");
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("Ctrl-X of lines selected upward, then Ctrl-V above another line: the text saved and read back after a reset", () => {
  const image = card({ "A.TXT": textFile(FOUR) });
  const m = open(image);
  key(m, KEY.DOWN);
  key(m, KEY.DOWN);
  key(m, KEY.UP, KEY.SHIFT); // three, then two
  assert.deepEqual(rows(m), [pad("one"), star("two"), star("three"), pad("four")]);
  ctrl(m, "x");
  assert.deepEqual(rows(m).slice(0, 2), [pad("one"), pad("four")], "the lines cut");
  assert.ok(fileOf(image, "TC.CLP").equals(clip("two\nthree\n")));
  key(m, KEY.UP);
  const t = measure(m, () => ctrl(m, "v"));
  cost("Ctrl-V of two lines", t);
  assert.deepEqual(rows(m), [pad("two"), pad("three"), pad("one"), pad("four")], "pasted above the cursor's line");
  ctrl(m, "v");
  assert.deepEqual(rows(m), [pad("three"), pad("two"), pad("three"), pad("one")], "and again, from the same clipboard, the cursor's line in view");
  key(m, KEY.ESC);
  type(m, "y");
  assert.ok(!inEditor(m));
  assert.equal(rows(m)[3], note("Saved"));
  const want = "two\r\nthree\r\ntwo\r\nthree\r\none\r\nfour\r\n";
  assert.equal(body(fileOf(image, "A.TXT")), want);
  quit(m);
  reboot(m);
  assert.equal(body(fileOf(image, "A.TXT")), want, "after a reset");
  assert.ok(fileOf(image, "TC.CLP").equals(clip("two\nthree\n")), "the clipboard outlives the session");
  assert.deepEqual(volume(image, "B").verify(), []);
});

test("a text with LF line ends copies as CR LF and pastes a CR LF clipboard as LF, and a last line with no end gets one", () => {
  const image = card({ "A.TXT": textFile("x\ny\nlast", { eol: "\n" }), "TC.CLP": clip("from\nlive") });
  const m = open(image);
  ctrl(m, "v");
  assert.deepEqual(rows(m), [pad("from"), pad("live"), pad("x"), pad("y")]);
  key(m, KEY.RIGHT, KEY.CTRL);
  key(m, KEY.RIGHT, KEY.CTRL); // the text's end, on "last"
  key(m, KEY.UP, KEY.SHIFT);
  ctrl(m, "c");
  assert.ok(fileOf(image, "TC.CLP").equals(clip("y\nlast\n")), "CR LF in the file, and an end for the last line");
  key(m, KEY.ESC);
  type(m, "y");
  assert.equal(rows(m)[3], note("Saved"));
  assert.equal(body(fileOf(image, "A.TXT")), "from\nlive\nx\ny\nlast");
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("Backspace deletes a selection without the clipboard, Ctrl-Y deletes the line, and Escape or a plain move drops a selection", () => {
  const image = card({ "A.TXT": textFile("a\nb\nc\nd\ne\nf\ng\n") });
  const m = open(image);
  key(m, KEY.DOWN, KEY.SHIFT);
  key(m, KEY.ESC);
  assert.ok(inEditor(m), "Escape drops the selection and stays");
  assert.deepEqual(rows(m), ["a", "b", "c", "d"].map(pad));
  key(m, KEY.DOWN, KEY.SHIFT);
  assert.deepEqual(rows(m).slice(0, 3), [pad("a"), star("b"), star("c")]);
  key(m, KEY.DOWN);
  assert.deepEqual(rows(m), ["a", "b", "c", "d"].map(pad), "a plain move drops it");
  type(m, "\b"); // at d's start: joins c and d
  assert.deepEqual(rows(m).slice(0, 3), ["a", "b", "cd"].map(pad), "Backspace with none selected deletes to the left");
  for (let i = 0; i < 3; i += 1) key(m, KEY.DOWN, KEY.SHIFT); // cd to g, past the screen's end
  type(m, "\b");
  assert.deepEqual(rows(m), [pad(""), pad(""), pad(""), pad("")], "the selected lines gone, the cursor on the empty last line");
  key(m, KEY.UP);
  key(m, KEY.UP);
  assert.deepEqual(rows(m), [pad("a"), pad("b"), pad(""), pad("")], "the lines before them intact");
  key(m, KEY.DOWN);
  ctrl(m, "y");
  assert.deepEqual(rows(m).slice(0, 2), [pad("a"), pad("")], "Ctrl-Y deletes the cursor's line");
  assert.equal(fileOf(image, "TC.CLP"), undefined, "no clipboard written");
  key(m, KEY.ESC);
  type(m, "y");
  assert.equal(rows(m)[3], note("Saved"));
  assert.equal(body(fileOf(image, "A.TXT")), "a\r\n");
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("a character typed with lines selected replaces them with a line holding it, in either line-end convention", () => {
  const image = card({ "A.TXT": textFile(FOUR), "L.TXT": textFile("a\nb\nlast", { eol: "\n" }) });
  let m = open(image);
  key(m, KEY.DOWN);
  key(m, KEY.DOWN, KEY.SHIFT); // two and three
  type(m, "X");
  assert.deepEqual(rows(m).slice(0, 3), [pad("one"), pad("X"), pad("four")], "one line in their place");
  type(m, "Y");
  assert.deepEqual(rows(m).slice(0, 3), [pad("one"), pad("XY"), pad("four")], "the cursor after the character");
  key(m, KEY.ESC);
  type(m, "y");
  assert.equal(rows(m)[3], note("Saved"));
  assert.equal(body(fileOf(image, "A.TXT")), "one\r\nXY\r\nfour\r\n");
  quit(m);
  m = open(image, "L.TXT");
  key(m, KEY.DOWN);
  key(m, KEY.DOWN);
  key(m, KEY.UP, KEY.SHIFT); // last, with no line end, and b
  type(m, "\t");
  type(m, "Z");
  key(m, KEY.ESC);
  type(m, "y");
  assert.equal(rows(m)[3], note("Saved"));
  assert.equal(body(fileOf(image, "L.TXT")), "a\n\tZ\n", "a tab replaces too, and the line gets the text's end");
  quit(m);
  m = open(image, "A.TXT", KEY.VIEW);
  key(m, KEY.DOWN, KEY.SHIFT);
  type(m, "Q");
  assert.deepEqual(rows(m), [pad("one"), pad("XY"), pad("four"), pad("View only")], "V replaces nothing");
  key(m, KEY.ESC);
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("the clipboard is written as TC.$$$ first: an old TC.CLP stays when the new one cannot be written or it is read-only, and a stale TC.$$$ goes", () => {
  const old = clip("old\n");
  const free = volume(card({ "A.TXT": textFile(FOUR), "TC.CLP": old }), "B").freeBytes();
  let image = card({ "A.TXT": textFile(FOUR), "TC.CLP": old, "FILL.DAT": new Uint8Array(free).fill(7) });
  let m = open(image);
  ctrl(m, "x", 4_000_000_000);
  assert.equal(rows(m)[3], pad("Clipboard not saved"), "a full disk");
  assert.deepEqual(rows(m).slice(0, 3), [pad("one"), pad("two"), pad("three")], "nothing cut");
  key(m, KEY.ESC);
  quit(m);
  reboot(m);
  assert.ok(fileOf(image, "TC.CLP").equals(old), "the old clipboard byte for byte");
  assert.equal(fileOf(image, "TC.$$$"), undefined, "no scratch left");
  assert.deepEqual(volume(image, "B").verify(), []);

  image = card({ "A.TXT": textFile(FOUR), "TC.CLP": { bytes: old, readOnly: true } });
  m = open(image);
  ctrl(m, "c", 4_000_000_000);
  assert.equal(rows(m)[3], pad("Clipboard not saved"), "a read-only clipboard");
  key(m, KEY.ESC);
  quit(m);
  reboot(m);
  assert.ok(fileOf(image, "TC.CLP").equals(old));
  assert.equal(fileOf(image, "TC.$$$"), undefined, "no scratch left");
  assert.deepEqual(volume(image, "B").verify(), []);

  image = card({ "A.TXT": textFile(FOUR), "TC.CLP": old, "TC.$$$": textFile("stale\n") });
  m = open(image);
  ctrl(m, "c", 4_000_000_000);
  assert.equal(rows(m)[3], pad("Copied to TC.CLP"));
  key(m, KEY.ESC);
  quit(m);
  reboot(m);
  assert.ok(fileOf(image, "TC.CLP").equals(clip("one\n")), "the new clipboard");
  assert.equal(fileOf(image, "TC.$$$"), undefined, "the stale scratch gone");
  assert.deepEqual(volume(image, "B").verify(), []);
});

test("a clipboard copy with block writes refused from each write leaves the old clipboard or the new lines whole, never neither", () => {
  const old = clip("old\n"), fresh = clip("one\n");
  let n = 0, kept = 0, made = 0, scratch = 0;
  for (;; n += 1) {
    const image = card({ "A.TXT": textFile(FOUR), "TC.CLP": old });
    const m = open(image);
    const w = cardWrites(m, n);
    ctrl(m, "c", 4_000_000_000);
    const said = rows(m)[3];
    w.heal();
    reboot(m);
    const now = fileOf(image, "TC.CLP"), tmp = fileOf(image, "TC.$$$");
    if (now?.equals(old)) kept += 1;
    else if (now?.equals(fresh)) made += 1;
    else {
      assert.equal(now, undefined, `write ${n}: no partial clipboard`);
      assert.ok(tmp?.equals(fresh), `write ${n}: the lines whole in TC.$$$`);
      scratch += 1;
    }
    assert.ok(fileOf(image, "A.TXT").equals(Buffer.from(textFile(FOUR))), `write ${n}: the text's file`);
    if (!w.refused) {
      assert.equal(said, pad("Copied to TC.CLP"));
      break;
    }
    assert.equal(said, pad("Clipboard not saved"), `write ${n}`);
    assert.ok(n < 40, "the copy ends");
  }
  console.log(`TC clip refused writes: ${JSON.stringify({ writes: n, kept, made, scratch })}`);
  assert.ok(kept > 0 && n > 2);
});

test("typing over a selection in a full text replaces it, because the selected bytes are given back first", () => {
  const text = "aaaa\nbbbb\ncccc\n".replace(/\n/g, "\r\n");
  const image = card({ "A.TXT": textFile("aaaa\nbbbb\ncccc\n") });
  const m = tcMachine(image);
  enter(m);
  const ceiling = tcSym("WSEND") + text.length + 1, bdos = m.read(6) | (m.read(7) << 8);
  [0xc3, bdos & 0xff, bdos >> 8].forEach((b, i) => m.write(ceiling + i, b));
  m.write(6, ceiling & 0xff);
  m.write(7, ceiling >> 8);
  settle(m);
  press(m, KEY.TAB);
  press(m, KEY.EDIT, undefined, waiting);
  assert.ok(inEditor(m));
  type(m, "y");
  type(m, "y");
  assert.equal(rows(m)[3], pad("Text full"), "the text is full");
  key(m, KEY.DOWN, KEY.SHIFT); // the first two lines
  type(m, "X");
  assert.deepEqual(rows(m), [pad("X"), pad("cccc"), pad(""), pad("")], "replaced with no refusal");
  key(m, KEY.ESC);
  type(m, "n");
  quit(m);
});

test("a clipboard of two extents with writes refused from each write says so and never loses both the old clipboard and the new lines", () => {
  const line = (i) => `${String(i).padStart(3, "0")} ${"x".repeat(244)}`;
  const text = Array.from({ length: 68 }, (_, i) => line(i)).join("\n") + "\n";
  const old = clip("old\n"), fresh = clip(text);
  assert.ok(fresh.length > 16384, "more than one extent");
  const read = (image, name) => { try { return fileOf(image, name); } catch { return null; } };
  const seen = { kept: 0, made: 0, scratch: 0, split: 0 };
  for (let n = 0; ; n += n < 30 ? 6 : 1) {
    const image = card({ "A.TXT": textFile(text), "TC.CLP": old }, { geometry: "G1M" });
    const m = open(image);
    for (let i = 0; i < 67; i += 1) key(m, KEY.DOWN, KEY.SHIFT);
    const w = cardWrites(m, n);
    ctrl(m, "c", 8_000_000_000);
    const said = rows(m)[3];
    w.heal();
    reboot(m);
    const now = read(image, "TC.CLP"), tmp = read(image, "TC.$$$");
    if (now?.equals(old)) seen.kept += 1;
    else if (now?.equals(fresh)) seen.made += 1;
    else if (now === undefined && tmp?.equals(fresh)) seen.scratch += 1;
    else {
      assert.ok(now !== undefined && tmp !== undefined, `write ${n}: part under each name, none lost without a trace`);
      seen.split += 1;
    }
    assert.ok(fileOf(image, "A.TXT").equals(Buffer.from(textFile(text))), `write ${n}: the text's file`);
    if (!w.refused) {
      assert.equal(said, pad("Copied to TC.CLP"));
      break;
    }
    assert.equal(said, pad("Clipboard not saved"), `write ${n}`);
    assert.ok(n < 80, "the copy ends");
  }
  console.log(`TC clip two extents: ${JSON.stringify(seen)}`);
  assert.ok(seen.kept > 0 && seen.made === 1);
});

test("Ctrl-V with no clipboard, a clipboard that is not text or one too large pastes nothing and leaves the text unchanged", () => {
  const big = clip(`${"x".repeat(60)}\n`.repeat(380)); // 23,560 bytes of lines
  for (const [what, files, row] of [
    ["none", {}, "No clipboard"],
    ["a high byte", { "TC.CLP": clip("good\nb\x80d\n") }, "Clipboard not text"],
    ["a control byte", { "TC.CLP": clip("good\nb\x01d\n") }, "Clipboard not text"],
    ["too large", { "TC.CLP": big }, "Text full"],
  ]) {
    const image = card({ "A.TXT": textFile(FOUR), ...files });
    const before = image.slice();
    const m = open(image);
    key(m, KEY.DOWN);
    const w = cardWrites(m);
    ctrl(m, "v", 4_000_000_000);
    assert.deepEqual(rows(m), [pad("one"), pad("two"), pad("three"), pad(row)], what);
    key(m, KEY.ESC);
    assert.ok(!inEditor(m), `${what}: the text counts as unchanged`);
    assert.equal(w.blocks.length, 0, `${what}: nothing written`);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)), `${what}: the card unchanged`);
    quit(m);
    assert.deepEqual(m.violations, [], what);
  }
});

test("a clipboard that cannot be written says so: Ctrl-X deletes nothing on a read-only volume, a full disk or with writes refused", () => {
  const free = volume(card({ "A.TXT": textFile(FOUR) }), "B").freeBytes();
  const FULL = { "FILL.DAT": new Uint8Array(free).fill(7) };
  for (const [what, vol, refuse, more] of [["a read-only volume", { readOnly: true }, false, {}], ["refused writes", {}, true, {}], ["a full disk", {}, false, FULL]]) {
    const image = card({ "A.TXT": textFile(FOUR), ...more }, vol);
    if (more === FULL) assert.equal(volume(image, "B").freeBytes(), 0, "no block free");
    const m = open(image);
    key(m, KEY.DOWN, KEY.SHIFT);
    const w = cardWrites(m, refuse ? 0 : Infinity);
    ctrl(m, "x", 4_000_000_000);
    w.heal();
    assert.equal(rows(m)[3], pad("Clipboard not saved"), what);
    assert.deepEqual(rows(m).slice(0, 3), [pad("one"), pad("two"), pad("three")], `${what}: the lines kept`);
    key(m, KEY.ESC);
    assert.ok(!inEditor(m), `${what}: the text unchanged`);
    quit(m);
    reboot(m);
    assert.ok(fileOf(image, "A.TXT").equals(Buffer.from(textFile(FOUR))), `${what}: the file as it was`);
    assert.equal(fileOf(image, "TC.CLP"), undefined, `${what}: no clipboard left`);
    assert.deepEqual(volume(image, "B").verify(), [], what);
  }
});

test("V selects and copies, and refuses Ctrl-X, Ctrl-V, Ctrl-Y and Backspace on a selection", () => {
  const image = card({ "A.TXT": textFile(FOUR), "TC.CLP": clip("old\n") });
  const m = open(image, "A.TXT", KEY.VIEW);
  key(m, KEY.DOWN, KEY.SHIFT);
  for (const ch of ["x", "v", "y"]) {
    ctrl(m, ch);
    assert.deepEqual(rows(m), [pad("one"), pad("two"), pad("three"), pad("View only")], `Ctrl-${ch}`);
    key(m, KEY.UP, KEY.CTRL);
    key(m, KEY.DOWN, KEY.SHIFT);
  }
  type(m, "\b");
  assert.equal(rows(m)[3], pad("View only"), "Backspace");
  assert.ok(fileOf(image, "TC.CLP").equals(clip("old\n")), "the clipboard untouched so far");
  key(m, KEY.UP, KEY.CTRL);
  key(m, KEY.DOWN, KEY.SHIFT);
  ctrl(m, "c");
  assert.ok(fileOf(image, "TC.CLP").equals(clip("one\ntwo\n")), "Ctrl-C copies while viewing");
  key(m, KEY.ESC);
  assert.ok(!inEditor(m));
  assert.ok(fileOf(image, "A.TXT").equals(Buffer.from(textFile(FOUR))));
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("an empty text and the empty last line copy nothing, and Ctrl-X or Ctrl-Y there change nothing", () => {
  for (const [what, text, keys] of [["an empty text", "", 0], ["the empty last line", "one\n", 1]]) {
    const image = card({ "A.TXT": textFile(text) });
    const m = open(image);
    for (let i = 0; i < keys; i += 1) key(m, KEY.DOWN);
    ctrl(m, "c");
    assert.ok(fileOf(image, "TC.CLP").equals(Buffer.alloc(128, 0x1a)), `${what}: an empty clipboard`);
    ctrl(m, "v");
    ctrl(m, "x");
    ctrl(m, "y");
    key(m, KEY.ESC);
    assert.ok(!inEditor(m), `${what}: the text counts as unchanged`);
    assert.ok(fileOf(image, "A.TXT").equals(Buffer.from(textFile(text))), what);
    quit(m);
    assert.deepEqual(m.violations, [], what);
  }
});

test("a read-only TC.CLP is left whole when a copy is refused, and text of exactly one record takes a second for its end", () => {
  const old = clip("keep\n");
  const image = card({ "A.TXT": textFile(FOUR), "TC.CLP": { bytes: old, readOnly: true } });
  let m = open(image);
  key(m, KEY.DOWN, KEY.SHIFT);
  ctrl(m, "x");
  assert.deepEqual(rows(m), [pad("one"), pad("two"), pad("three"), pad("Clipboard not saved")]);
  key(m, KEY.ESC);
  assert.ok(!inEditor(m), "nothing cut");
  quit(m);
  reboot(m);
  assert.ok(fileOf(image, "TC.CLP").equals(old), "the read-only clipboard byte for byte");
  assert.deepEqual(volume(image, "B").verify(), []);

  const line = `${"x".repeat(62)}\n`; // 64 bytes with CR LF
  const two = card({ "A.TXT": textFile(line + line + "end\n") });
  m = open(two);
  key(m, KEY.DOWN, KEY.SHIFT);
  ctrl(m, "c");
  const got = fileOf(two, "TC.CLP");
  assert.equal(got.length, 256, "128 bytes of text and a record for 1Ah");
  assert.ok(got.equals(clip(line + line)));
  ctrl(m, "v");
  key(m, KEY.ESC);
  type(m, "y");
  assert.equal(rows(m)[3], note("Saved"));
  assert.equal(body(fileOf(two, "A.TXT")), (line + line + line + line + "end\n").replace(/\n/g, "\r\n"));
  quit(m);
  assert.deepEqual(m.violations, []);
});
