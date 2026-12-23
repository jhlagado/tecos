// TED's Page Up, Page Down, Home and End on Tecos, in emulation.
// Usage: node test/moveos.mjs TED.COM...
// The keys come as Tecos's matrix scanner sends them for Fn with an arrow,
// ESC [ 5 ~, ESC [ 6 ~, ESC [ H and ESC [ F, and as terminals send them,
// ESC [ 1 ~ and ESC [ 4 ~; Shift with an arrow, ESC [ 1 ; 2 A to D, moves as
// the arrow does. Each case checks the cursor's line and column on the status
// row and the line at the top of the screen. One JSON line per case; exit 1
// if a case fails.

import { readFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

// The Tecos checkout this folder is in, or another named by TECOS.
const TECOS = process.env.TECOS ?? resolve(import.meta.dirname, "../../..");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 2_000_000_000;
const LINES = 120;
// Line i (from 0) is "L<i+1> " and then words; line 5 ends CR LF, line 7 is
// empty, and the last has no LF.
const text = (i) => (i === 6 ? "" : `L${i + 1} ${"word ".repeat(1 + (i % 5))}`.trimEnd());
let source = "";
for (let i = 0; i < LINES; i++) source += text(i) + (i === 4 ? "\r\n" : i === LINES - 1 ? "" : "\n");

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
const PGUP = "\x1b[5~", PGDN = "\x1b[6~", HOME = "\x1b[H", END = "\x1b[F", VHOME = "\x1b[1~", VEND = "\x1b[4~";
const DOWN = "\x1b[B", RIGHT = "\x1b[C", SDOWN = "\x1b[1;2B", SUP = "\x1b[1;2A", SPGDN = "\x1b[6;2~";

function open(ted) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("SRC.TXT", Buffer.from(source, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true });
  m.runUntil(() => m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");
  keys(m, "ted src.txt\r", () => /L1 C1/.test(m.screen()[23]));
  const rows = m.screen().length - 1;
  const at = () => {
    const s = m.screen(), [, l, c] = s[rows].match(/L(\d+) C(\d+)/) ?? [];
    return { line: +l, col: +c, top: +(s[0].match(/^L(\d+)/)?.[1] ?? 0) };
  };
  return { m, rows, at, after: (...k) => (k.forEach((x) => burst(m, x)), at()) };
}
const len = (line) => text(line - 1).length;

const cases = [
  ["end-and-home", (t) => [t.after(END), t.after(HOME), t.after(DOWN, DOWN, END), t.after(VHOME), t.after(VEND)],
    (r) => [{ line: 1, col: len(1) + 1 }, { line: 1, col: 1 }, { line: 3, col: len(3) + 1 }, { line: 3, col: 1 }, { line: 3, col: len(3) + 1 }]],
  ["end-before-cr-lf", (t) => [t.after(DOWN, DOWN, DOWN, DOWN, END)], () => [{ line: 5, col: len(5) + 1 }]],
  ["end-on-empty-line", (t) => [t.after(...Array(6).fill(DOWN), END)], () => [{ line: 7, col: 1 }]],
  ["page-down-and-up", (t) => [t.after(PGDN), t.after(PGDN), t.after(PGUP), t.after(PGUP), t.after(PGUP)],
    (r) => [1, 2, 1, 0, 0].map((p) => ({ line: 1 + p * (r - 1), top: 1 + p * (r - 1) }))],
  ["page-keeps-column", (t) => [t.after(RIGHT, RIGHT, RIGHT, PGDN), t.after(PGUP)], () => [{ col: 4 }, { line: 1, col: 4 }]],
  // TOP stops where the last line is on the last row.
  ["page-down-to-the-end", (t) => [t.after(...Array(4).fill(PGDN)), t.after(PGDN), t.after(PGDN), t.after(END)],
    (r) => [{ line: 1 + 4 * (r - 1), top: 1 + 4 * (r - 1) }, { line: 1 + 5 * (r - 1), top: LINES - r + 1 }, { line: LINES, top: LINES - r + 1 }, { line: LINES, col: len(LINES) + 1 }]],
  ["shift-arrows-move", (t) => [t.after(SDOWN, SDOWN), t.after(SUP), t.after(SPGDN)], (r) => [{ line: 3 }, { line: 2 }, { line: 2 + r - 1 }]],
  ["typing-after-a-page", (t) => { t.after(PGDN, END); burst(t.m, "!"); return [t.m.screen()[0]]; }, (r) => [`L${r} ${"word ".repeat(1 + ((r - 1) % 5))}`.trimEnd() + "!"]],
];

let failed = 0;
for (const path of process.argv.slice(2)) {
  const ted = new Uint8Array(readFileSync(path));
  for (const [id, run, want] of cases) {
    let got, ok;
    try {
      const t = open(ted);
      got = run(t);
      const w = want(t.rows);
      ok = w.every((x, i) => typeof x === "string" ? got[i].trimEnd() === x : Object.entries(x).every(([k, v]) => got[i][k] === v));
      got = { got, want: w };
    } catch (error) {
      got = { error: String(error.message).split("\n")[0] };
      ok = false;
    }
    if (!ok) failed++;
    console.log(JSON.stringify({ image: basename(path), case: id, ok, ...got }));
  }
}
process.exit(failed ? 1 : 0);
