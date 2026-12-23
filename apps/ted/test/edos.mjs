// TED's editing keys on Tecos, in emulation: ^Y deletes the line, Tab
// inserts two spaces, Enter keeps the line's indent, ^L goes to a line, Tab
// and Shift-Tab indent and outdent a selection by two spaces, Ctrl+Up finds
// the previous match.
// Usage: node test/edos.mjs TED.COM...
// Each case saves and compares the file, or checks the cursor's line and
// column on the status row. One JSON line per case; exit 1 if one fails.

import { readFileSync } from "node:fs";
import { RAMFILL } from "./tedsym.mjs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

// The Tecos checkout this folder is in, or another named by TECOS.
const TECOS = process.env.TECOS ?? resolve(import.meta.dirname, "../../..");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 2_000_000_000;
const D = "\x1b[B", U = "\x1b[A", R = "\x1b[C", SD = "\x1b[1;2B", STAB = "\x1b[Z", ESC = "\x1b";
const DELLINE = "\x19", GOTO = "\x0c", FIND = "\x06", PREV = "\x1b[1;5A", SAVE = "\x13", TAB = "\t";
const n = (k, c) => k.repeat(c);
const lines = (k) => Array.from({ length: k }, (_, i) => `line ${i + 1}`).join("\n") + "\n";

function keys(m, s, done) {
  m.enqueueInput(s, "matrix");
  m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, JSON.stringify(s));
}
function burst(m, s) {
  const q = [...s].map((c) => c.charCodeAt(0)), cpu = m.cpu.cpu, step = m.step.bind(m);
  m.step = () => {
    if (q.length && m.pc === 5 && cpu.c === 6 && cpu.e === 0xff) {
      cpu.pc = m.read(cpu.sp) | (m.read(cpu.sp + 1) << 8);
      cpu.sp += 2;
      cpu.a = cpu.l = q.shift();
    }
    return step();
  };
  try { m.runUntil(() => !q.length && m.waitingForInput(), LIMIT, JSON.stringify(s)); } finally { m.step = step; }
}
function open(ted, body) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  // Raw fixtures need exact LF offsets and lengths on the card.
  if (Buffer.isBuffer(body)) a.write("T.TXT", body);
  else a.write("T.TXT", Buffer.from(body, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true, ramFill: RAMFILL });
  m.runUntil(() => m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");
  keys(m, "ted t.txt\r", () => /L1 C1/.test(m.screen()[23]));
  const status = () => m.screen()[23];
  const at = () => { const [, l, c] = status().match(/L(\d+) C(\d+)/) ?? []; return { line: +l, col: +c }; };
  // TED waits 256 polls for a byte after ESC; ESC alone is past them.
  const press = (...k) => k.forEach((x) => {
    burst(m, x);
    if (x === ESC) { const c = m.cycles; m.runUntil(() => m.cycles > c + 4_000_000 && m.waitingForInput(), LIMIT, "ESC alone"); }
  });
  const save = () => {
    press(SAVE);
    const v = volume(image, "A");
    return Buffer.from(v.read("T.TXT", { text: true })).toString("latin1");
  };
  // A Go To cancelled with ESC clears a message and leaves the cursor.
  const line = () => (press(GOTO, ESC), at().line);
  return { m, at, status, press, save, line };
}
const body = lines(40);
const cut = (s, from, to) => s.slice(0, from) + s.slice(to);
const lineAt = (s, k) => s.split("\n").slice(0, k - 1).join("\n").length + (k > 1 ? 1 : 0);

// ABCDEFGH begins at 507. Insert at 509, then scan back through
// file page 1, page 0, the inserted piece and the original prefix.
const split = ("x".repeat(31) + "\n").repeat(15) + "a".repeat(27) + "ABCDEFGH\n" + lines(200);
// A full query straddles 512 and finishes exactly at EOF. The first
// candidate matches all but its last byte.
const query = "a".repeat(63) + "b";
const full = "a".repeat(64) + "x".repeat(415) + "\n" + query;
const cases = [
  ["full-query-at-eof", t => {
    t.press(FIND, query + "\r");
    const found = /Found/.test(t.status());
    t.press(GOTO, ESC);
    return { found, at: t.at() };
  }, x => x.found && x.at.line === 2 && x.at.col === 1, Buffer.from(full)],
  ["replace-all-bytes", t => {
    t.press(FIND, "abc\r", "\x12", "new\r");
    return { file: t.save() };
  }, x => x.file === "new", "abc"],
  ["replace-suffix-across-pieces", t => {
    t.press(n(R, 8), "ZZ", GOTO, "1\r", FIND, "aZZbc\r", "\x12", "Q\r");
    return { file: t.save() };
  }, x => x.file === "prefix Q", "prefix abc"],
  ["previous-across-page-and-edit", t => {
    t.press(FIND, "CDEFGH\r", "ZZ", GOTO, "1\r", FIND, n("\b", 6) + "ABZZCDEFGH\r");
    const found = /Found/.test(t.status());
    const start = t.m.cycles;
    t.press(PREV);
    const cycles = t.m.cycles - start;
    const wrapped = /Wrapped/.test(t.status());
    t.press(GOTO, ESC);
    return { found, wrapped, cycles, at: t.at(), saved: t.save() === split.replace("ABC", "ABZZC") };
  }, x => x.found && x.wrapped && x.at.line === 16 && x.at.col === 28 && x.saved, Buffer.from(split)],
  ["go-zero", t => { t.press(D, GOTO, "0\r"); return t.at(); }, x => x.line === 1],
  ["go-last-possible-line", t => {
    t.press(GOTO, "65535\r");
    const before = t.at();
    t.press(GOTO, "65536\r");
    return { before, last: t.at() };
  }, x => x.before.line === 65535 && x.last.line === 65536 && x.last.col === 1, Buffer.alloc(65535, 10)],
  ...["65535", "65536", "65537", "9999999999"].map(number => [
    "go-to-" + number, t => { t.press(GOTO, number + "\r"); return t.at(); },
    x => x.line === 41 && x.col === 1,
  ]),
  ["go-overflow-invalid", t => { t.press(D, GOTO, "65536x\r"); return t.at(); }, x => x.line === 2],
  ...[["start", "", ""], ["inside", R, ""], ["after-lf", D, "\n"]].map(([id, move, prefix]) => [
    "outdent-" + id, t => {
      if (move) t.press(move);
      t.press(STAB);
      const at = t.at();
      if (at.col === 1) t.press("x");
      return { at, file: t.save() };
    }, x => x.at.col === 1 && x.at.line === prefix.length + 1 && x.file === prefix + "xabc\n", prefix + "  abc\n",
  ]),
  ["delete-line", (t) => { t.press(D, D, R, R, DELLINE); const at = t.at(); return { at, file: t.save() }; },
    (x) => x.file === body.replace("line 3\n", "") && x.at.line === 3 && x.at.col === 1],
  ["delete-the-last-line", (t) => { t.press(n(D, 39), DELLINE); return { file: t.save() }; }, (x) => x.file === body.replace("line 40\n", "")],
  ["delete-a-last-line-with-no-end", (t) => { t.press(D, DELLINE); return { file: t.save() }; }, (x) => x.file === "a\n", "a\nb"],
  ["tab-is-two-spaces", (t) => { t.press(R, TAB, "x"); return { file: t.save() }; }, (x) => x.file === "l  xine 1\n" + body.slice(7)],
  ["enter-keeps-the-indent", (t) => { t.press(D, n(R, 6), "\r", "y"); const at = t.at(); return { at, file: t.save() }; },
    (x, b) => x.file === b.replace("    if x", "    if\n    y x") && x.at.col === 6, "top\n    if x\nend\n"],
  ["enter-in-the-indent-keeps-what-is-before", (t) => { t.press(D, R, R, "\r"); return { file: t.save() }; },
    (x, b) => x.file === b.replace("    if", "  \n    if"), "top\n    if x\nend\n"],
  ["go-to-a-line", (t) => { t.press(GOTO, "25\r"); const a = t.at(); t.press(GOTO, "3\r"); return { a, b: t.at(), top: t.m.screen()[0] }; },
    (x) => x.a.line === 25 && x.a.col === 1 && x.b.line === 3 && x.top === "line 1"],
  ["go-past-the-end", (t) => { t.press(GOTO, "999\r"); return { at: t.at() }; }, (x) => x.at.line === 41],
  ["go-to-not-a-number-changes-nothing", (t) => { t.press(D, GOTO, "x\r"); const a = t.at(); t.press(GOTO, "12", ESC); return { a, b: t.at() }; },
    (x) => x.a.line === 2 && x.b.line === 2],
  ["indent-a-selection", (t) => { t.press(D, SD, SD, SD, TAB); return { file: t.save() }; },
    (x) => x.file === body.replace("line 2\nline 3\nline 4\n", "  line 2\n  line 3\n  line 4\n")],
  ["outdent-a-selection", (t) => { t.press(SD, SD, SD, STAB); return { file: t.save() }; },
    // three lines selected, the fourth left out: two spaces, one, none
    (x) => x.file === "a\nb\nc\n   d\n", "a\n  b\n c\n   d\n"],
  ["outdent-the-cursor-line", (t) => { t.press(D, n(R, 5), STAB); const at = t.at(); return { at, file: t.save() }; },
    (x) => x.file === "top\n  x y\n" && x.at.col === 4, "top\n    x y\n"],
  // Found and Wrapped take the position's place on the status row.
  ["find-previous-wraps", (t) => { t.press(FIND, "line 2\r"); const a = t.line(); t.press(PREV); const wrapped = /Wrapped/.test(t.status()), b = t.line(); t.press(PREV); return { a, b, wrapped, c: t.line() }; },
    // line 2, then back past the start to line 29, then line 28 (each line 2x)
    (x) => x.a === 2 && x.b === 29 && x.wrapped && x.c === 28],
];

let failed = 0;
for (const path of process.argv.slice(2)) {
  const ted = new Uint8Array(readFileSync(path));
  for (const [id, run, expect, b = body] of cases) {
    let x, ok;
    try { x = run(open(ted, b)); ok = expect(x, b); } catch (error) { x = { error: String(error.message).split("\n")[0] }; ok = false; }
    if (!ok) failed++;
    console.log(JSON.stringify({ image: basename(path), case: id, ok, ...x }));
  }
}
process.exit(failed ? 1 : 0);
