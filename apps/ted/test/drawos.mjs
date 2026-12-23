// What TED draws, against a reference TED, on Tecos, in emulation.
// Usage: [LINES=n] node test/drawos.mjs REF TED.COM...
// REF is a TED.COM, or a git revision whose dist/TED.COM is taken. Each TED
// runs the same keys on the same source file: edits in mid-screen, on the
// bottom row, which scrolls, on the top row and at the end of the file,
// with arrows between. The screen after every key must be the reference's.
// A change to how TED draws, such as moving rows instead of redrawing them,
// must leave every screen the same. One JSON line per TED: the keys, the
// screens that differ (the first three shown), and the guest milliseconds
// for all keys and for the editing keys alone. Exit 1 if a screen differs.

import { execFileSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { basename, dirname, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
// The Tecos checkout this folder is in, or another named by TECOS.
const TECOS = process.env.TECOS ?? resolve(import.meta.dirname, "../../..");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 2_000_000_000;
const LINES = +(process.env.LINES ?? 200);
const ops = ["ld a,(hl)", "inc hl", "call PRINT", "jr nz,LOOP", "ld (COUNT),de", "push bc"];
// No line starts with a blank, so Enter's indent adds nothing and a TED
// with it draws as one without.
const line = (i) => i % 8 === 0 ? `; Part ${i}, words for a comment line\n` : `${ops[i % ops.length].padEnd(16)}; step ${i}\n`;
let source = "";
for (let i = 0; i < LINES; i++) source += line(i);

function keys(m, s, done) {
  m.enqueueInput(s, "matrix");
  m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, JSON.stringify(s));
}
// Each of TED's BDOS 6 reads takes the next byte, as from a terminal: the
// matrix keyboard has no arrows of its own.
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
const UP = "\x1b[A", DOWN = "\x1b[B", RIGHT = "\x1b[C", BS = "\b", DEL = "\x7f";
const n = (k, c) => Array(c).fill(k);
const script = [
  // mid-screen
  ...n(DOWN, 8), "\r", "\r", ..."abc", "\r", BS, BS, BS, BS, BS, ..."xy",
  ...n(RIGHT, 3), "\r", BS, ...n(DOWN, 14), "\r", "\r", BS,
  ...n(DOWN, 30), "\r", ..."nop", "\r", UP, UP, ...n(RIGHT, 40), DEL, DEL, ...n(UP, 25), "\r", BS,
  // the bottom row: Enter, typing and joins there
  ...n(DOWN, 40), "\r", "\r", "\r", "q", "\r", BS, BS, ..."zz", RIGHT, RIGHT, "\r", BS, BS,
  // the top row
  ...n(UP, 60), "\r", "\r", BS, UP, UP, "\r", BS, DEL, "t",
  // to the end of the file and edits there
  ...n(DOWN, 120), "\r", "\r", ..."end", "\r", BS, BS, UP, UP, UP, "\r", BS, DEL, DEL,
];
const editing = new Set(["\r", BS, DEL]);

function screens(ted) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("SRC.ASM", Buffer.from(source, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true });
  m.runUntil(() => m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");
  keys(m, "ted src.asm\r", () => /L1 C1/.test(m.screen()[23]));
  return script.map((k) => {
    const c = m.cycles;
    burst(m, k);
    return { k, ms: (m.cycles - c) / 4000, screen: m.screen() };
  });
}
const bytes = (p) => new Uint8Array(existsSync(p) ? readFileSync(p) : execFileSync("git", ["show", `${p}:dist/TED.COM`], { cwd: ROOT, maxBuffer: 1 << 20 }));

const [ref, ...teds] = process.argv.slice(2);
if (!ref || !teds.length) throw new Error("usage: drawos.mjs REF TED.COM...");
const want = screens(bytes(ref));
const total = (s, only) => Math.round(s.filter((x) => !only || editing.has(x.k)).reduce((t, x) => t + x.ms, 0));
let failed = 0;
for (const path of teds) {
  const got = screens(bytes(path));
  const differ = [];
  for (let i = 0; i < script.length; i++) {
    if (got[i].screen.join("\n") === want[i].screen.join("\n")) continue;
    if (differ.length < 3) differ.push({ at: i, key: script[i], rows: got[i].screen.map((l, r) => [r, want[i].screen[r], l]).filter(([, w, g]) => w !== g) });
    else differ.push({ at: i });
  }
  if (differ.length) failed++;
  console.log(JSON.stringify({ image: basename(path), ref: basename(ref), lines: LINES, keys: script.length, ok: !differ.length, differ: differ.length, shown: differ.slice(0, 3), ms: total(got), refMs: total(want), editMs: total(got, true), refEditMs: total(want, true) }));
}
process.exit(failed ? 1 : 0);
