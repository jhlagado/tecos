// How editing feels: each key timed on its own, on Tecos, in emulation.
// Usage: [LINES=n] node test/feelos.mjs TED.COM...
// Opens a source file of LINES lines (640 by default, about 20 KB), arrows
// down half of them, types a 40-character line and Enter on the bottom row,
// then Enter and joins in mid-screen, moves left and right, arrows down to
// the end and back up 100 lines, then pages down and up. Last, three times,
// it goes to a comment line with ^L, splits it with Enter after "; Part"
// and joins it again with Backspace, only the Backspace timed: the line
// above the join keeps text, so no row starts where the joined one went.
// Prints one JSON line per COM with guest milliseconds at 4 MHz for each
// kind of key: the median, the slowest tenth and the slowest, and the
// total.

import { readFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

// The Tecos checkout this folder is in, or another named by TECOS.
const TECOS = process.env.TECOS ?? resolve(import.meta.dirname, "../../..");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 2_000_000_000;
const LINES = +(process.env.LINES ?? 640), HALF = LINES >> 1;
const ops = ["ld a,(hl)", "inc hl", "call PRINT", "jr nz,LOOP", "ld (COUNT),de", "push bc"];
const line = (i) => i % 8 === 0 ? `; Part ${i}, words for a comment line\n` : `  ${ops[i % ops.length].padEnd(16)}; step ${i}\n`;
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
const UP = "\x1b[A", DOWN = "\x1b[B", RIGHT = "\x1b[C", LEFT = "\x1b[D";

function run(ted) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("SRC.ASM", Buffer.from(source, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true });
  m.runUntil(() => m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");
  let t = m.cycles;
  keys(m, "ted src.asm\r", () => /L1 C1/.test(m.screen()[23]));
  const out = { bytes: source.length, open: +((m.cycles - t) / 4e6).toFixed(2) };
  // before(i) sends the untimed keys that set up the ith timed key, and
  // after(i) checks what it did, both outside the time.
  const timed = (name, list, before, after) => {
    const ms = list.map((k, i) => { before?.(i); const c = m.cycles; burst(m, k); const t = (m.cycles - c) / 4000; after?.(i); return t; }).sort((x, y) => x - y);
    const at = (f) => +ms[Math.min(ms.length - 1, Math.floor(f * ms.length))].toFixed(1);
    out[name] = { keys: ms.length, median: at(0.5), p90: at(0.9), max: at(1), totalS: +(ms.reduce((x, y) => x + y, 0) / 1000).toFixed(2) };
  };
  timed("downHalf", Array(HALF).fill(DOWN));
  timed("typeLine", [..."  ld hl,(TABLE)  ; a line typed in full"]);
  timed("enterAtBottom", ["\r"]);
  timed("typeNext", [..."  ret"]);
  burst(m, UP.repeat(10));
  timed("enterMid", ["\r", "\r", "\r"]);
  timed("joinMid", ["\b", "\b", "\b"]);
  timed("left20", Array(20).fill(LEFT));
  timed("right20", Array(20).fill(RIGHT));
  timed("downToEnd", Array(LINES - HALF).fill(DOWN));
  timed("up100", Array(100).fill(UP));
  timed("pageDown", Array(4).fill("\x1b[6~"));
  timed("pageUp", Array(4).fill("\x1b[5~"));
  if (LINES < 310) throw new Error("joinAfterSplit needs LINES of at least 310");
  const lines = source.split(/\r?\n/);
  const want = (n, c) => { if (!new RegExp(`L${n} C${c} `).test(m.screen()[23])) throw new Error(`joinAfterSplit: want L${n} C${c}, have ${m.screen()[23].trim()}`); };
  timed("joinAfterSplit", Array(3).fill("\b"), (i) => {
    burst(m, "\x0c");
    burst(m, `${289 + 8 * i}\r`);
    burst(m, RIGHT.repeat(6));
    burst(m, "\r");
    want(290 + 8 * i, 1);
  }, (i) => {
    want(289 + 8 * i, 7);
    const text = lines[288 + 8 * i].slice(0, 79).trimEnd();
    if (!m.screen().some((l) => l.trimEnd() === text)) throw new Error(`joinAfterSplit: line ${289 + 8 * i} not restored`);
  });
  out.status = m.screen()[23].trim();
  return out;
}

for (const path of process.argv.slice(2)) {
  let r;
  try { r = run(new Uint8Array(readFileSync(path))); } catch (e) { r = { error: String(e.message).split("\n")[0] }; }
  console.log(JSON.stringify({ image: basename(path), ...r }));
}
