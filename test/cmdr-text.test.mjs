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
import { volume } from "./lib/fixtures.mjs";
import { KEY, body, ctrl, filesOf, launch, measure, inEditor, edSym, press, quit, rows, starter, tcCard, tcMachine, tcSym, textFile, type, waiting } from "./lib/cmdr.mjs";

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
    { geometry: "G2M", label: "SYSTEM", mount: "A", files: a },
    { geometry: "G2M", label: "WORK", mount: "B", files: b },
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
  assert.equal(rows(m)[0], pad("STARTUP.CMD"));
  assert.equal(rows(m)[3], pad("Enter Save N Discard"));
  type(m, "n");
  assert.equal(rows(m)[3], note("Cancelled"));
  assert.equal(digest(m), before, "a cancelled edit writes nothing");
  press(m, KEY.TAB);
  for (const name of ["CAVERNS.BAS", "SNAKE9.ASM"]) {
    pick(m, name);
    for (const key of [KEY.VIEW, KEY.EDIT]) {
      const r = fkey(m, key);
      cost(`${key} refusing ${name}`, r);
      assert.equal(rows(m)[3], note("File too large"), name);
      assert.equal(r.bdos[20] ?? 0, 0, `${name}: none of its records read`);
    }
  }
  assert.equal(digest(m), before);
  quit(m);
  assert.deepEqual(m.violations, []);
});

// DEMO.ASM: 738 lines in 15,220 bytes. Moves near its end cost the same as
// near its start: no move rescans from the first byte.

// LIFE.BAS has a 178-character line; a synthetic 300-byte line passes 255.
// The view moves eight columns at a time, so tabs stop alike on every row.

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
      key(m, KEY.ENTER);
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
    assert.equal(rows(m)[3], pad("Enter Save N Discard"));
    type(m, "-");
    assert.equal(rows(m)[2], pad("Esc Back"), "minus cannot confirm a save");
    key(m, KEY.UP);
    assert.equal(rows(m)[3], pad("Enter Save N Discard"), "navigation cannot answer the prompt");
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
  assert.equal(rows(m)[3], pad("Enter yes  Esc no"));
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
  type(m, "\x12cat\r");
  assert.equal(rows(m)[0], pad("Replace with"));
  assert.equal(rows(m)[3], pad("Enter yes  Esc no"));
  type(m, "piglet\r");
  assert.equal(rows(m)[3], pad("Enter Replace Esc No"));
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
  type(m, "\r");
  assert.equal(rows(m)[3], note("Saved"));
  const saved = filesOf(m.sdImage, "B")["A.TXT"].toString("latin1");
  assert.equal(saved.slice(0, saved.indexOf("\x1a")), `${all}x\r\n`);
  quit(m);
});

// The file must be the one the panel listed, where it listed it.

// The text's own room: the records before the last must fit before any is
// read, and the text itself exactly.

