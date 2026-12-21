import { tecos } from "../tools/platform.mjs";
// Commander's viewer and quick editor on real files. TC
// reads the current file, checks its volume, its size against the panel's
// listing and that it is text in one line-end convention, and passes the
// text up to its 1Ah. V views and E edits: four rows, the cursor, fast
// vertical and horizontal moves, insert, delete, split, join, a save request
// that a protected drive refuses, a save and an explicit discard. Only the
// saves write. Starter card files come from dist/starter.img (starter 42) onto a
// private card. Emulator evidence: hardware remains separate. Each test
// prints measured costs as a "TC text cost" line.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
const { volume } = await tecos("test/lib/fixtures.mjs");
import { KEY, enter, settle, body, ctrl, filesOf, launch, measure, inEditor, edSym, press, quit, rows, starter, tcCard, tcMachine, tcSym, textFile, type, waiting } from "./lib/tc.mjs";

const blank = " ".repeat(20);
const note = (text) => ` ${text}`.padEnd(20);
const pad = (text) => text.padEnd(20);
const expand = (line) => line.replace(/[^\t]*\t/g, (s) => s.slice(0, -1).padEnd((s.length + 7) & ~7));
const TEXT = tcSym("WSEND");
const cost = (what, t) => console.log(`TC text cost ${what}: ${JSON.stringify({ cycles: t.cycles, ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes, bdos: t.bdos })}`);
const word = (m, at) => m.read(at) | (m.read(at + 1) << 8);
const len = (m) => word(m, tcSym("LEN"));
const textAt = (m, n) => String.fromCharCode(...Array.from({ length: n }, (_, i) => m.read(TEXT + i)));
const digest = (m) => createHash("sha256").update(m.sdImage).digest("hex");
const cursor = (m) => {
  const c = m.tec1g.state.lcdCtrl;
  const a = c.lcdAddr & 0x7f, starts = [0, 0x40, 0x14, 0x54];
  const row = starts.findIndex((s) => a >= s && a < s + 20);
  return { on: c.lcdCursorOn, row, col: a - starts[row] };
};

/** A card with TC on A:, A_FILES with them and B_FILES on B:. */
function card(a, b) {
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: a },
    { geometry: "G8M", label: "WORK", mount: "B", files: b },
  ]);
  return image;
}

/** Make NAME current in the active panel, from its first file. */
function pick(m, name) {
  const pan = tcSym(m.read(tcSym("ACTIVE")) ? "PAN1" : "PAN0");
  const count = word(m, pan + 4), table = word(m, pan + 10);
  const want = name.includes(".") ? name.split(".")[0].padEnd(8) + name.split(".")[1].padEnd(3) : name.padEnd(11);
  const at = Array.from({ length: count }, (_, i) => String.fromCharCode(...Array.from({ length: 11 }, (_, k) => m.read(table + i * 14 + k)))).indexOf(want);
  assert.ok(at >= 0, `${name} listed`);
  press(m, KEY.LEFT, KEY.CTRL); // the first file
  for (let i = 0; i < at; i += 1) press(m, KEY.DOWN);
  return table + at * 14;
}

/** V or E on the current file, run until TC or the editor waits, with its costs. */
const fkey = (m, key) => measure(m, () => press(m, key, undefined, waiting));
const key = (m, k, mod) => press(m, k, mod, waiting);

// The text policy. Accepted files reach the editor with exactly the text
// up to the first 1Ah; refused ones are never entered and leave a note.

const SYNTH = {
  "EMPTY.TXT": [new Uint8Array(0), ""],
  "NONL.TXT": [textFile("first\nno newline at the end"), "first\r\nno newline at the end"],
  "FULL.TXT": [textFile("A".repeat(128), { eof: false }), "A".repeat(128)],
  "TABS.TXT": [textFile("a\tb\n\tc\n"), "a\tb\r\n\tc\r\n"],
  "LF.TXT": [textFile("one\ntwo\n", { eol: "\n" }), "one\ntwo\n"],
  "B127.TXT": [textFile("X".repeat(127)), "X".repeat(127)],
  "B128.TXT": [textFile("X".repeat(128), { pad: 0x1a }), "X".repeat(128)],
  "B129.TXT": [textFile("X".repeat(129), { pad: 0x1a }), "X".repeat(129)],
  "PADS.TXT": [Uint8Array.from([0x41, 0x1a, 0, 0x1a, ...new Uint8Array(124)]), "A"],
};
const REFUSE = {
  "ZERO.TXT": textFile("x\0more"),
  "AFTER.TXT": textFile("x\x1a\0more", { eof: false }),
  "CR.TXT": textFile("a\rb"),
  "MIXED.TXT": textFile("a\r\nb\nc", { eol: "\n" }),
  "HIGH.TXT": textFile("x\x80"),
  "ENDCR.TXT": textFile("abc\r", { eol: "\n" }),
  "NOEOF.TXT": textFile("short", { eof: false }),
};

/** Ctrl with Left or Right twice: the line's end, then the text's. */
function ends(m, arrow) {
  key(m, arrow, KEY.CTRL);
  key(m, arrow, KEY.CTRL);
}

/** Delete N characters to the right: Right, then Backspace. */
function del(m, n = 1) {
  for (let i = 0; i < n; i += 1) {
    key(m, KEY.RIGHT);
    type(m, "\b");
  }
}

test("E takes text up to its 1Ah in either line-end convention and refuses anything else unentered", () => {
  const m = tcMachine(card({ "AFTER.HLP": Uint8Array.from([...textFile("index\n"), ...new Array(256).fill(0x42)]) }, { ...Object.fromEntries(Object.entries(SYNTH).map(([n, [b]]) => [n, b])), ...REFUSE }));
  launch(m);
  const before = digest(m);
  press(m, KEY.TAB);
  for (const [name, [, text]] of Object.entries(SYNTH)) {
    pick(m, name);
    const f = fkey(m, KEY.EDIT);
    assert.ok(inEditor(m), `${name} entered`);
    assert.equal(len(m), text.length, `${name}: its length`);
    assert.equal(f.bdos[20] ?? 0, Math.ceil(SYNTH[name][0].length / 128), `${name}: every record read once`);
    const first = expand(text.split(/\r?\n/)[0]);
    assert.equal(rows(m)[0], pad(first.slice(0, 20)), `${name}: its first line`);
    key(m, KEY.ESC);
    assert.equal(rows(m)[3], note("Unchanged"));
    assert.equal(textAt(m, text.length), text, `${name}: the text`);
  }
  for (const name of Object.keys(REFUSE)) {
    pick(m, name);
    const f = fkey(m, KEY.EDIT);
    assert.ok(!inEditor(m), `${name} refused`);
    assert.equal(rows(m)[3], note("Not text"), `${name}: not text`);
    assert.equal(f.bdos[20], 1, `${name}: its record read once`);
  }
  press(m, KEY.TAB);
  pick(m, "AFTER.HLP");
  const t = fkey(m, KEY.EDIT);
  cost("E refusing AFTER.HLP, a 1Ah before more data", t);
  assert.ok(!inEditor(m));
  assert.equal(rows(m)[3], note("Not text"));
  assert.equal(digest(m), before, "the card unchanged");
  quit(m);
  assert.deepEqual(m.violations, []);
});

// Real files from starter 42 on the private card: CAVERNS.BAS and SNAKE9.ASM
// exceed the room and are refused before any of their records is read.

test("STARTUP.CMD views and cancels with every byte unchanged; CAVERNS.BAS and SNAKE9.ASM are refused before a record is read", () => {
  const startup = starter("STARTUP.CMD");
  const m = tcMachine(card({ "STARTUP.CMD": startup }, { "CAVERNS.BAS": starter("CAVERNS.BAS"), "SNAKE9.ASM": starter("SNAKE9.ASM") }));
  launch(m);
  const before = digest(m);
  pick(m, "STARTUP.CMD");
  const lines = body(startup).split("\r\n");
  const f = fkey(m, KEY.VIEW);
  cost("V on STARTUP.CMD", f);
  assert.deepEqual(rows(m), [...lines.slice(0, 3).map((l) => pad(l.slice(0, 20))), "Esc Back     F1 Help"]);
  type(m, "zap\r\b\x13");
  assert.equal(rows(m)[3], pad("View only"), "no change while viewing");
  key(m, KEY.DOWN);
  key(m, KEY.ESC);
  assert.equal(rows(m)[3], note("Unchanged"));
  pick(m, "STARTUP.CMD");
  fkey(m, KEY.EDIT);
  type(m, "zap\r");
  key(m, KEY.ESC);
  assert.equal(rows(m)[3], pad("Save changes? Y/N"));
  type(m, "n");
  assert.equal(rows(m)[3], note("Cancelled"));
  assert.equal(digest(m), before, "a cancelled edit writes nothing");
  press(m, KEY.TAB);
  for (const name of ["CAVERNS.BAS", "SNAKE9.ASM"]) {
    pick(m, name);
    const r = fkey(m, KEY.EDIT);
    cost(`E refusing ${name}`, r);
    assert.equal(rows(m)[3], note("No room"), name);
    assert.equal(r.bdos[20] ?? 0, 0, `${name}: none of its records read`);
  }
  assert.equal(digest(m), before);
  quit(m);
  assert.deepEqual(m.violations, []);
});

// DEMO.ASM: 738 lines in 15,220 bytes. Moves near its end cost the same as
// near its start: no move rescans from the first byte.

test("DEMO.ASM: the end and back, stepping near the end, pages and an edit, each priced", () => {
  const demo = starter("DEMO.ASM"), text = body(demo), lines = text.split("\r\n");
  const m = tcMachine(card({}, { "DEMO.ASM": demo }));
  launch(m);
  press(m, KEY.TAB);
  pick(m, "DEMO.ASM");
  const show = (top) => lines.slice(top, top + 4).map((l) => pad(l.slice(0, 20)));
  const open = fkey(m, KEY.VIEW);
  cost(`V on DEMO.ASM, ${demo.length / 128} records`, open);
  assert.equal(len(m), text.length);
  assert.deepEqual(rows(m), [...show(0).slice(0, 3), "Esc Back     F1 Help"]);
  const end = measure(m, () => ends(m, KEY.RIGHT));
  cost("Shift-Down to the end", end);
  const last = lines.length - 1; // the empty line after the last CR LF
  assert.deepEqual(rows(m), show(last - 3), "the last four lines");
  assert.deepEqual(cursor(m), { on: true, row: 3, col: 0 });
  const steps = [KEY.UP, KEY.UP, KEY.UP, KEY.UP, KEY.UP, KEY.DOWN].map((k) => measure(m, () => key(m, k)));
  steps.forEach((s, i) => cost(`step ${i < 5 ? "up" : "down"} ${i + 1} near the end`, s));
  assert.deepEqual(rows(m), show(last - 5), "five up scrolled two lines; one down kept them");
  const pgUp = measure(m, () => key(m, KEY.UP, KEY.CTRL));
  cost("Fn-Up, four lines", pgUp);
  const pgDn = measure(m, () => key(m, KEY.DOWN, KEY.CTRL));
  cost("Fn-Down, four lines", pgDn);
  const top = measure(m, () => ends(m, KEY.LEFT));
  cost("Shift-Up to the start", top);
  assert.deepEqual(rows(m), show(0));
  assert.deepEqual(cursor(m), { on: true, row: 0, col: 0 });
  const near = [KEY.DOWN, KEY.DOWN].map((k) => measure(m, () => key(m, k)));
  near.forEach((s, i) => cost(`step down ${i + 1} near the start`, s));
  for (const s of [...steps, ...near]) assert.ok(s.cycles < 150_000 && s.reads === 0, `a step costs ${s.cycles} T-states`);
  key(m, KEY.ESC);
  assert.equal(rows(m)[3], note("Unchanged"));
  pick(m, "DEMO.ASM");
  const edit = fkey(m, KEY.EDIT);
  cost("E on DEMO.ASM", edit);
  ends(m, KEY.RIGHT);
  const typed = measure(m, () => type(m, "x"));
  cost("a character typed at the end", typed);
  ends(m, KEY.LEFT);
  const first = measure(m, () => type(m, "y"));
  cost("a character typed at the start", first);
  assert.equal(rows(m)[0], pad(`y${lines[0]}`.slice(0, 20)));
  key(m, KEY.ESC);
  const out = measure(m, () => type(m, "n"));
  cost("discard and return from the start", out);
  assert.equal(rows(m)[3], note("Cancelled"));
  quit(m);
  assert.deepEqual(m.violations, []);
});

// LIFE.BAS has a 178-character line; a synthetic 300-byte line passes 255.
// The view moves eight columns at a time, so tabs stop alike on every row.

test("long lines: End, Home and Shift with Left and Right scroll every row together", () => {
  const life = starter("LIFE.BAS"), lines = body(life).split("\r\n");
  const at = lines.findIndex((l) => l.length === 178);
  assert.ok(at >= 0, "LIFE.BAS has its 178-character line");
  const long = Array.from({ length: 300 }, (_, i) => String.fromCharCode(0x41 + (i % 26))).join("");
  const m = tcMachine(card({}, { "LIFE.BAS": life, "LONG.TXT": textFile(`${long}\nnext\n`) }));
  launch(m);
  press(m, KEY.TAB);
  pick(m, "LIFE.BAS");
  fkey(m, KEY.VIEW);
  for (let i = 0; i < at; i += 1) key(m, KEY.DOWN);
  const row = cursor(m).row;
  const end = measure(m, () => key(m, KEY.RIGHT, KEY.CTRL));
  cost("End of the 178-character line", end);
  // Column 178, past the last character: the view from column 160.
  assert.equal(rows(m)[row], pad(lines[at].slice(160, 180)));
  assert.deepEqual(cursor(m), { on: true, row, col: 18 });
  key(m, KEY.LEFT);
  assert.deepEqual(cursor(m), { on: true, row, col: 17 }, "the last character");
  key(m, KEY.LEFT, KEY.CTRL);
  assert.equal(rows(m)[row], pad(lines[at].slice(0, 20)), "Home: the view at column 0");
  assert.deepEqual(cursor(m), { on: true, row, col: 0 });
  key(m, KEY.ESC);
  pick(m, "LONG.TXT");
  fkey(m, KEY.EDIT);
  key(m, KEY.RIGHT, KEY.SHIFT);
  assert.deepEqual(cursor(m), { on: true, row: 0, col: 12 }, "twenty on: column 20 in a view from 8");
  assert.equal(rows(m)[0], long.slice(8, 28));
  const far = measure(m, () => key(m, KEY.RIGHT, KEY.CTRL));
  cost("End of a 300-byte line", far);
  assert.deepEqual([rows(m)[0], rows(m)[1], cursor(m)], [pad(long.slice(288)), blank, { on: true, row: 0, col: 12 }]);
  key(m, KEY.DOWN);
  assert.deepEqual([rows(m)[1], cursor(m)], [pad("next"), { on: true, row: 1, col: 4 }], "down to the next line's end, the view back at 0");
  key(m, KEY.UP);
  assert.deepEqual(cursor(m), { on: true, row: 0, col: 12 }, "up to the column it came from");
  key(m, KEY.LEFT, KEY.SHIFT);
  assert.deepEqual([rows(m)[0], cursor(m)], [long.slice(264, 284), { on: true, row: 0, col: 16 }]);
  type(m, "!");
  assert.equal(rows(m)[0], long.slice(264, 280) + "!" + long.slice(280, 283));
  key(m, KEY.ESC);
  type(m, "n");
  assert.equal(rows(m)[3], note("Cancelled"));
  quit(m);
  assert.deepEqual(m.violations, []);
});

// Edits and the save request: TC sees exactly the edited text with the
// file's own line ends. Refused on a protected drive, it enters again where
// the cursor was; saved, the card holds the text. The test reads the
// request where the editor returns to TC.

/** Run the save request: the status, the length and the text TC sees when the editor returns. */
function save(m) {
  const sp = m.read(tcSym("SP0")) | (m.read(tcSym("SP0") + 1) << 8);
  const at = m.read(sp) | (m.read(sp + 1) << 8);
  let seen;
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === at && !seen) {
      const c = m.cpu.cpu, n = (c.b << 8) | c.c;
      seen = { status: c.a, text: textAt(m, n) };
    }
    return step();
  };
  try {
    const t = measure(m, () => {
      key(m, KEY.ESC);
      type(m, "y");
    });
    cost("a save request to the next key wait", t);
  } finally {
    m.step = step;
  }
  return seen;
}

for (const [eol, name] of [["\r\n", "CRLF.TXT"], ["\n", "LF.TXT"]]) {
  test(`edits with ${JSON.stringify(eol)} line ends: insert, split, join both ways, delete, tab, a refused save, then a save and an explicit discard`, () => {
    const m = tcMachine(card({}, { [name]: textFile("alpha\nbeta\ngamma\n", { eol }), "EMPTY.TXT": new Uint8Array(0) }));
    launch(m);
    const before = digest(m);
    press(m, KEY.TAB);
    pick(m, name);
    fkey(m, KEY.EDIT);
    key(m, KEY.DOWN);
    key(m, KEY.RIGHT, KEY.CTRL);
    type(m, "!");
    assert.deepEqual(rows(m).slice(0, 3), ["alpha", "beta!", "gamma"].map(pad));
    key(m, KEY.LEFT, KEY.CTRL);
    key(m, KEY.RIGHT);
    key(m, KEY.RIGHT);
    type(m, "\r");
    assert.deepEqual(rows(m), ["alpha", "be", "ta!", "gamma"].map(pad), "split");
    assert.deepEqual(cursor(m), { on: true, row: 2, col: 0 });
    type(m, "\b");
    assert.deepEqual(rows(m).slice(0, 3), ["alpha", "beta!", "gamma"].map(pad), "Backspace joins");
    assert.deepEqual(cursor(m), { on: true, row: 1, col: 2 });
    key(m, KEY.RIGHT, KEY.CTRL);
    del(m);
    assert.deepEqual(rows(m).slice(0, 2), ["alpha", "beta!gamma"].map(pad), "Right and Backspace at the end join");
    del(m, 3);
    assert.deepEqual(rows(m).slice(0, 2), ["alpha", "beta!ma"].map(pad), "Right and Backspace delete");
    ends(m, KEY.LEFT);
    type(m, "\t\b\t");
    assert.equal(rows(m)[0], pad("        alpha"), "a tab to column 8");
    assert.deepEqual(cursor(m), { on: true, row: 0, col: 8 });
    type(m, "\b\b");
    assert.deepEqual(cursor(m), { on: true, row: 0, col: 0 }, "Backspace at the start does nothing");
    ends(m, KEY.RIGHT);
    m.write(tcSym("INITRO"), 2); // B: protected as by function 28
    const got = save(m);
    const want = ["alpha", "beta!ma", ""].join(eol);
    assert.deepEqual(got, { status: 2, text: want }, "the request: OSEDIT and the edited text");
    assert.deepEqual(rows(m), ["Read-only  check", `Old   B:${name}`, "", ""].map(pad), "refused");
    assert.equal(digest(m), before, "nothing written");
    key(m, KEY.SPACE);
    assert.ok(inEditor(m), "entered again");
    assert.deepEqual(rows(m), ["alpha", "beta!ma", "", "Not saved: text kept"].map(pad));
    assert.deepEqual(cursor(m), { on: true, row: 2, col: 0 }, "the cursor where it was");
    key(m, KEY.ESC);
    assert.equal(rows(m)[3], pad("Save changes? Y/N"));
    key(m, KEY.UP);
    assert.equal(rows(m)[3], pad("Save changes? Y/N"), "navigation cannot answer the prompt");
    key(m, KEY.ESC);
    assert.deepEqual([rows(m)[3], cursor(m).row], [blank, 2], "Escape resumes editing at the same place");
    m.write(tcSym("INITRO"), 0);
    assert.deepEqual(save(m), { status: 2, text: want }, "the same text again");
    assert.equal(rows(m)[3], note("Saved"));
    const file = volume(m.sdImage, "B").read(name);
    assert.equal(Buffer.from(file).toString("latin1"), want + "\x1a".repeat(128 - want.length), "the text and its own line ends on the card");
    pick(m, name);
    fkey(m, KEY.EDIT);
    type(m, "x");
    key(m, KEY.ESC);
    type(m, "n");
    assert.equal(rows(m)[3], note("Cancelled"));
    pick(m, "EMPTY.TXT");
    fkey(m, KEY.EDIT);
    type(m, "hi\r");
    assert.deepEqual(save(m), { status: 2, text: "hi\r\n" }, "an empty file takes CR LF");
    assert.equal(Buffer.from(volume(m.sdImage, "B").read("EMPTY.TXT")).toString("latin1"), "hi\r\n" + "\x1a".repeat(124));
    quit(m);
    assert.deepEqual(m.violations, []);
  });
}

test("Ctrl-S on unchanged text reports Unchanged and stays in the editor", () => {
  const m = tcMachine(card({}, { "A.TXT": textFile("abc\n") }));
  launch(m);
  press(m, KEY.TAB);
  fkey(m, KEY.EDIT);
  type(m, "\x13");
  assert.ok(inEditor(m));
  assert.equal(rows(m)[3], pad("Unchanged"));
  key(m, KEY.ESC);
  quit(m);
});

test("Ctrl-F finds literal text and steps both ways in the viewer", () => {
  const text = "A cat\r\ncat\r\nCat\r\nlast cat";
  const image = card({}, { "A.TXT": textFile(text, { eol: "\n" }) });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  fkey(m, KEY.VIEW);
  assert.ok(inEditor(m));
  const original = digest(m);
  const at = () => word(m, edSym("GAP")) - TEXT;
  ctrl(m, "f");
  assert.equal(rows(m)[0], pad("Find"));
  type(m, "cat");
  assert.equal(rows(m)[1], pad("cat_"));
  key(m, KEY.ENTER);
  assert.equal(at(), text.indexOf("cat"));
  key(m, KEY.DOWN);
  assert.equal(at(), text.indexOf("cat", 3));
  key(m, KEY.DOWN);
  assert.equal(at(), text.lastIndexOf("cat"), "case-sensitive");
  key(m, KEY.DOWN);
  assert.equal(at(), text.lastIndexOf("cat"), "the last match stays put");
  key(m, KEY.UP);
  assert.equal(at(), text.indexOf("cat", 3));
  key(m, KEY.ESC);
  type(m, "\x12");
  assert.equal(rows(m)[3], pad("View only"));
  key(m, KEY.ESC);
  assert.equal(digest(m), original);
  quit(m);
});

test("Ctrl-R replaces only the chosen match and Ctrl-S saves the edit in place", () => {
  const image = card({}, { "A.TXT": textFile("first cat\ncat\nlast cat") });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  fkey(m, KEY.EDIT);
  const original = digest(m);
  type(m, "\x12cat\rpiglet\r");
  assert.equal(rows(m)[3], pad("Enter Replace"));
  key(m, KEY.DOWN);
  key(m, KEY.ENTER);
  key(m, KEY.ESC);
  assert.equal(digest(m), original, "replace edits the buffer");
  type(m, "\x13", 2_000_000_000);
  assert.ok(inEditor(m));
  assert.equal(body(volume(image, "B").read("A.TXT")), "first cat\r\npiglet\r\nlast cat");
  key(m, KEY.ESC);
  assert.ok(!inEditor(m));
  quit(m);
});

test("every printable character is inserted as itself and none acts as a command", () => {
  // The board types ] ` } and ~ with Fn, which the matrix helper's map lacks.
  const FN = { "}": 0x3e, "]": 0x11, "`": 0x0e, "~": 0x3f };
  const all = String.fromCharCode(...Array.from({ length: 95 }, (_, i) => 32 + i));
  const m = tcMachine(card({}, { "A.TXT": textFile("x\n") }));
  launch(m);
  press(m, KEY.TAB);
  fkey(m, KEY.EDIT);
  for (const ch of all) {
    if (FN[ch]) key(m, FN[ch], KEY.FN);
    else type(m, ch);
    assert.ok(inEditor(m), `the editor after ${JSON.stringify(ch)}`);
  }
  key(m, KEY.ESC);
  type(m, "y");
  assert.equal(rows(m)[3], note("Saved"));
  const saved = filesOf(m.sdImage, "B")["A.TXT"].toString("latin1");
  assert.equal(saved.slice(0, saved.indexOf("\x1a")), `${all}x\r\n`);
  quit(m);
});

test("TC.CLP and files of type $$$, $$0, BAK and BA0 open to view by E or Enter and are never changed", () => {
  const own = ["TC.CLP", "N.$$$", "N.$$0", "N.BAK", "N.BA0"];
  const files = Object.fromEntries(own.map((n) => [n, textFile(`in ${n}\n`)]));
  for (const name of own) {
    for (const by of [KEY.EDIT, KEY.ENTER]) {
      const m = tcMachine(card({}, { ...files, "N.TXT": textFile("real\n") }));
      launch(m);
      press(m, KEY.TAB);
      pick(m, name);
      const before = digest(m);
      fkey(m, by);
      assert.ok(inEditor(m), `${name} opens`);
      assert.deepEqual(rows(m), [pad(`in ${name}`), blank, blank, "Esc Back     F1 Help"], `${name} by ${by}`);
      type(m, "Z");
      type(m, "\x13");
      assert.deepEqual(rows(m), [pad(`in ${name}`), blank, blank, pad("View only")], `${name} takes no edit and no save`);
      key(m, KEY.ESC);
      assert.ok(!inEditor(m));
      assert.equal(digest(m), before, `${name}: the card byte for byte`);
      quit(m);
    }
  }
});

test("a text too large for memory is refused by V and E as No room with the card unchanged", () => {
  const big = textFile(Array.from({ length: 1500 }, (_, i) => `line ${i} of a big text`).join("\n") + "\n");
  assert.ok(big.length > 30000);
  for (const by of [KEY.VIEW, KEY.EDIT]) {
    const m = tcMachine(card({}, { "BIG.TXT": big }));
    launch(m);
    press(m, KEY.TAB);
    const before = digest(m);
    fkey(m, by);
    assert.ok(!inEditor(m));
    assert.equal(rows(m)[3], note("No room"));
    assert.equal(digest(m), before);
    quit(m);
  }
});

test("Ctrl-Q leaves edits in place, Escape asks to save, and Ctrl with Left or Right goes to line and text ends", () => {
  const image = card({}, { "A.TXT": textFile("abc\ndef\nghi\n") });
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  fkey(m, KEY.EDIT);
  key(m, KEY.DOWN);
  key(m, KEY.RIGHT);
  assert.deepEqual(cursor(m), { on: true, row: 1, col: 1 });
  key(m, KEY.RIGHT, KEY.CTRL);
  assert.deepEqual(cursor(m), { on: true, row: 1, col: 3 }, "the line's end");
  key(m, KEY.LEFT, KEY.CTRL);
  assert.deepEqual(cursor(m), { on: true, row: 1, col: 0 }, "the line's start");
  key(m, KEY.LEFT, KEY.CTRL);
  assert.deepEqual(cursor(m), { on: true, row: 0, col: 0 }, "then the text's start");
  type(m, "\x07");
  key(m, KEY.DOWN, KEY.SHIFT);
  key(m, KEY.UP, KEY.SHIFT);
  assert.deepEqual(cursor(m), { on: true, row: 0, col: 0 }, "Ctrl-G and Shift with Up or Down move and change nothing");
  key(m, KEY.RIGHT, KEY.CTRL);
  key(m, KEY.RIGHT, KEY.CTRL);
  type(m, "end");
  assert.equal(rows(m)[3], pad("end"), "typed at the text's end");
  const before = digest(m), at = cursor(m);
  type(m, "\x11");
  assert.ok(inEditor(m), "Ctrl-Q no longer exits");
  assert.equal(rows(m)[3], pad("end"));
  key(m, KEY.ESC);
  assert.equal(rows(m)[3], pad("Save changes? Y/N"));
  key(m, KEY.ENTER);
  assert.equal(rows(m)[3], pad("Save changes? Y/N"), "Enter cannot accidentally save");
  assert.equal(digest(m), before, "the prompt has not written to the card");
  key(m, KEY.ESC);
  assert.deepEqual(cursor(m), at);
  assert.equal(rows(m)[3], pad("end"), "Esc keeps editing the same text");
  key(m, KEY.ESC);
  assert.equal(rows(m)[3], pad("Save changes? Y/N"));
  type(m, "Y", 2_000_000_000);
  assert.ok(!inEditor(m));
  assert.equal(rows(m)[3], note("Saved"));
  assert.equal(body(volume(image, "B").read("A.TXT")), "abc\r\ndef\r\nghi\r\nend");
  quit(m);
});

// The file must be the one the panel listed, where it listed it.

for (const [what, poke] of [
  ["its size changed since the listing", (m, entry) => m.write(entry + 11, m.read(entry + 11) + 1)],
  ["its name gone", (m, entry) => m.write(entry, 0x5a)],
  ["the panel's volume no longer on its drive", (m) => m.write(tcSym("PAN1") + 14, m.read(tcSym("PAN1") + 14) ^ 1)],
]) {
  test(`E when ${what}: Changed, never entered`, () => {
    const m = tcMachine(card({}, { "A.TXT": textFile("abc\n"), "B.TXT": textFile("def\n") }));
    launch(m);
    press(m, KEY.TAB);
    const entry = pick(m, "B.TXT");
    poke(m, entry);
    const f = fkey(m, KEY.EDIT);
    assert.ok(!inEditor(m));
    assert.equal(rows(m)[3], note("Changed"));
    assert.equal(f.bdos[20] ?? 0, 0, "no record of the file read");
    assert.equal(f.writes, 0);
    quit(m);
    assert.deepEqual(m.violations, []);
  });
}

// The text's own room: the records before the last must fit before any is
// read, and the text itself exactly.

for (const [n, want] of [[256, "Unchanged"], [257, "No room"], [385, "No room"]]) {
  test(`with room for 256 bytes of text, a ${n}-byte text: ${want}`, () => {
    const m = tcMachine(card({}, { "T.TXT": textFile("Z".repeat(n)) }));
    enter(m);
    const ceiling = TEXT + 256, bdos = word(m, 6);
    [0xc3, bdos & 0xff, bdos >> 8].forEach((b, i) => m.write(ceiling + i, b));
    m.write(6, ceiling & 0xff);
    m.write(7, ceiling >> 8);
    settle(m);
    press(m, KEY.TAB);
    const f = fkey(m, KEY.EDIT);
    if (want === "Unchanged") {
      assert.equal(len(m), 256);
      type(m, "z");
      assert.equal(rows(m)[3], pad("Text full"));
      key(m, KEY.ESC);
    }
    assert.equal(rows(m)[3], note(want));
    assert.equal(f.bdos[20] ?? 0, n > 384 ? 0 : Math.ceil((n + 1) / 128), "records read");
    assert.deepEqual([m.read(ceiling), word(m, ceiling + 1)], [0xc3, bdos], "the jump at the ceiling intact");
    quit(m);
    assert.deepEqual(m.violations, []);
  });
}

test("a tabbed line wider than 65535 cells never redraws its beginning at the end", () => {
  const m = tcMachine(card({ "WIDE.TXT": textFile("FIRST" + "\t".repeat(8191) + "LAST") }, {}));
  launch(m);
  fkey(m, KEY.EDIT);
  assert.equal(rows(m)[0], pad("FIRST"));
  ends(m, KEY.RIGHT);
  const check = () => {
    const at = cursor(m).col;
    assert.ok(at >= 4 && at < 20);
    assert.equal(rows(m)[0], pad(" ".repeat(at - 4) + "LAST"));
  };
  check();
  key(m, KEY.LEFT, KEY.CTRL);
  key(m, KEY.TAB);
  key(m, KEY.RIGHT, KEY.CTRL);
  check();
  key(m, KEY.ESC);
  type(m, "n");
  quit(m);
});

test("V and E refuse a literal question mark before opening a neighbouring file", () => {
  const image = card({}, { "NOTE.TXT": textFile("keep"), "NOTX.TXT": textFile("second") });
  volume(image, "B").entry(1)[4] = 63; // malformed NOT?.TXT on the card
  const m = tcMachine(image);
  launch(m);
  press(m, KEY.TAB);
  pick(m, "NOT?.TXT");
  const before = digest(m);
  for (const k of [KEY.VIEW, KEY.EDIT]) {
    const t = fkey(m, k);
    assert.equal(rows(m)[3], note("Bad name"));
    assert.equal(inEditor(m), false);
    assert.equal(t.bdos[15] ?? 0, 0, "nothing opened");
    assert.equal(t.writes, 0);
  }
  pick(m, "NOTE.TXT");
  fkey(m, KEY.EDIT);
  assert.ok(inEditor(m));
  assert.equal(rows(m)[0], pad("keep"));
  key(m, KEY.ESC);
  quit(m);
  assert.equal(digest(m), before);
});
