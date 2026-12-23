// TED's selection and clipboard on Tecos, in emulation.
// Usage: node test/selos.mjs TED.COM...
// Shift with a move key (ESC [ 1 ; 2 A to D, ESC [ 6 ; 2 ~, as Tecos's
// matrix scanner sends them) selects; the selected cells must be reversed
// on the screen (bit 7 of the name-table byte) and no others but the
// cursor's. A plain move or ESC drops the selection; typing, Backspace and
// Delete replace it. ^C copies to TED.CLP, ^X cuts, ^V pastes; each case
// saves and compares the file, and the clipboard, byte for byte. One JSON
// line per case; exit 1 if a case fails.

import { readFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

// The Tecos checkout this folder is in, or another named by TECOS.
const TECOS = process.env.TECOS ?? resolve(import.meta.dirname, "../../..");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 2_000_000_000;
const lines = (n, eol = "\n") => Array.from({ length: n }, (_, i) => `line ${i + 1} text`).join(eol) + eol;
const L = "\x1b[D", R = "\x1b[C", U = "\x1b[A", D = "\x1b[B";
const SL = "\x1b[1;2D", SR = "\x1b[1;2C", SU = "\x1b[1;2A", SD = "\x1b[1;2B", SPGDN = "\x1b[6;2~", END = "\x1b[F";
const COPY = "\x03", CUT = "\x18", PASTE = "\x16", SAVE = "\x13", ESC = "\x1b";
const n = (k, c) => k.repeat(c);

function keys(m, s, done) {
  m.enqueueInput(s, "matrix");
  m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, JSON.stringify(s));
}
// Each of TED's BDOS 6 reads takes the next byte, as from a terminal. A bare
// ESC is sent alone, so TED's wait for a second byte sees none.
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

function open(ted, body, extra = {}) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("T.TXT", Buffer.from(body, "latin1"), { text: true });
  for (const [name, text] of Object.entries(extra)) a.write(name, Buffer.from(text, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true });
  m.runUntil(() => m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");
  keys(m, "ted t.txt\r", () => /L1 C1/.test(m.screen()[23]));
  const read = (name) => {
    const v = volume(image, "A");
    return v.find(name) ? Buffer.from(v.read(name, { text: true })).toString("latin1") : null;
  };
  const raw = (name) => [...volume(image, "A").read(name)];
  const at = () => { const [, l, c] = m.screen()[23].match(/L(\d+) C(\d+)/) ?? []; return { line: +l, col: +c }; };
  // Reversed cells as "row:col", leaving out the cursor's.
  const reversed = () => {
    const out = [], { line, col } = at(), { cols } = m.tmsLayout();
    for (let r = 0; r < 23; r++) for (let c = 0; c < cols; c++) if (m.cell(r, c) & 0x80 && !(r === line - 1 && c === col - 1)) out.push(`${r}:${c}`);
    return out;
  };
  // TED waits 256 polls for a byte after ESC; ESC alone is past them.
  const press = (...k) => k.forEach((x) => {
    burst(m, x);
    if (x === ESC) { const c = m.cycles; m.runUntil(() => m.cycles > c + 4_000_000 && m.waitingForInput(), LIMIT, "ESC alone"); }
  });
  const save = () => { press(SAVE); return read("T.TXT"); };
  return { m, at, reversed, press, save, read, raw };
}
const span = (r, c0, c1) => Array.from({ length: c1 - c0 }, (_, i) => `${r}:${c0 + i}`);

// Return one BDOS read error and capture the editor's response to the key.
function failedRead(t, key, fn, name, result, occurrence = 1) {
  const m = t.m, cpu = m.cpu.cpu, step = m.step.bind(m), mark = m.output.length;
  let fired = false;
  m.step = () => {
    if (!fired && m.pc === 5 && cpu.c === fn) {
      const fcb = cpu.d * 256 + cpu.e;
      const opened = String.fromCharCode(...Array.from({ length: 11 }, (_, i) => m.read(fcb + i + 1) & 0x7f));
      if (opened === name && --occurrence === 0) {
        cpu.pc = m.read(cpu.sp) | (m.read(cpu.sp + 1) << 8);
        cpu.sp += 2;
        cpu.a = cpu.l = result;
        fired = true;
      }
    }
    return step();
  };
  try { t.press(key); } finally { m.step = step; }
  return { fired, bell: m.text(mark).includes("\x07") };
}

const body = lines(30);
const cases = [
  ["shift-right-reverses", (t) => { t.press(n(SR, 5)); return { rev: t.reversed(), at: t.at() }; },
    (x) => JSON.stringify(x.rev) === JSON.stringify(span(0, 0, 5)) && x.at.col === 6],
  ["shift-down-takes-the-line-end", (t) => { t.press(SD, SD); return { rev: t.reversed() }; },
    // two whole lines and their ends, as a reversed space after the text
    (x) => JSON.stringify(x.rev) === JSON.stringify([...span(0, 0, 12), ...span(1, 0, 12)])],
  ["a-plain-move-drops-it", (t) => { t.press(SD, SR, R); return { rev: t.reversed() }; }, (x) => x.rev.length === 0],
  ["esc-drops-it", (t) => { t.press(SR, SR, SR, ESC); return { rev: t.reversed(), file: t.save() }; }, (x) => x.rev.length === 0 && x.file === body],
  ["typing-replaces-it", (t) => { t.press(n(SR, 4), "X"); return { file: t.save() }; }, (x) => x.file === "X" + body.slice(4)],
  ["backspace-deletes-it", (t) => { t.press(D, SD, SD, "\b"); return { file: t.save() }; }, (x) => x.file === body.replace("line 2 text\nline 3 text\n", "")],
  ["delete-deletes-it-backwards", (t) => { t.press(D, D, n(R, 4), SU, "\x7f"); return { file: t.save() }; },
    (x) => x.file === body.replace("line 2 text\nline", "line")],
  ["copy-and-paste", (t) => { t.press(n(SR, 6), COPY, END, PASTE); return { file: t.save(), clip: t.read("TED.CLP"), rev: t.reversed() }; },
    (x) => x.clip === "line 1" && x.file === body.replace("line 1 text", "line 1 textline 1") && x.rev.length === 0],
  ["cut-and-paste-lines", (t) => { t.press(SD, SD, CUT, D, D, PASTE); return { file: t.save(), clip: t.read("TED.CLP") }; },
    (x) => { const a = body.split("\n"); return x.clip === "line 1 text\nline 2 text\n" && x.file === [a[2], a[3], a[0], a[1], ...a.slice(4)].join("\n"); }],
  // Over 128 bytes, a CR LF across a record's end: 12-byte lines of CR LF.
  // The card's text is CR LF. A first line of 127 bytes puts its CR last
  // in TED.CLP's first record and its LF first in the second; lines 1 to 3
  // are copied and pasted before line 9, "line 8". Files read back with LF.
  ["copy-crlf-across-records", (t) => { t.press(n(SD, 3), COPY, n(D, 5), PASTE); return { file: t.save(), clip: t.read("TED.CLP"), raw: t.raw("TED.CLP") }; },
    (x, b) => { const c = b.slice(0, b.indexOf("line 3 ")), at = b.indexOf("line 8 "); return x.raw[127] === 13 && x.raw[128] === 10 && x.clip === c && x.file === b.slice(0, at) + c + b.slice(at); },
    "y".repeat(127) + "\n" + lines(20)],
  ["paste-with-no-clipboard-rings", (t) => { t.press(PASTE); return { file: t.save() }; }, (x) => x.file === body],
  ["missing-clipboard-keeps-selection", (t) => {
    t.press(n(SR, 4), PASTE);
    return { at: t.at(), reversed: t.reversed(), file: t.save() };
  }, (x) => x.at.line === 1 && x.at.col === 5 &&
    JSON.stringify(x.reversed) === JSON.stringify(span(0, 0, 4)) && x.file === body],
  ["paste-replaces-selection", (t) => {
    t.press(n(SR, 4), COPY, n(SR, 2), PASTE);
    return { at: t.at(), reversed: t.reversed(), file: t.save() };
  }, (x) => x.at.line === 1 && x.at.col === 9 && x.reversed.length === 0 &&
    x.file === "lineline" + body.slice(6)],
  ["cut-keeps-selection-on-source-read-error", (t) => {
    t.press(n(SPGDN, 8)); // The selection spans more than four cache pages.
    const at = t.at();
    const fault = failedRead(t, CUT, 33, "T       TXT", 4);
    const kept = t.at(), partial = t.read("TED.CLP");
    t.press(COPY);
    return { ...fault, at, kept, partial, clip: t.read("TED.CLP"), file: t.save() };
  }, (x, b) => x.fired && x.bell && x.partial === null && x.file === b &&
    x.at.line === x.kept.line && x.at.col === x.kept.col &&
    x.clip === b.split("\n").slice(0, x.at.line - 1).join("\n") + "\n", lines(220)],
  ["unreadable-clipboard-keeps-selection", (t) => {
    t.press(n(SR, 4), COPY, n(SR, 2));
    const fault = failedRead(t, PASTE, 20, "TED     CLP", 0xff);
    return { ...fault, reversed: t.reversed(), file: t.save() };
  }, (x) => x.fired && x.bell && x.file === body &&
    JSON.stringify(x.reversed) === JSON.stringify(span(0, 4, 6))],
  ...[["clipboard-end-of-file", 1, false], ["later-clipboard-read-error", 0xff, true]].map(([id, result, bell]) => [id, (t) => {
    t.press(SD, SD, COPY);
    const fault = failedRead(t, PASTE, 20, "TED     CLP", result, 2);
    return { ...fault, file: t.save() };
  }, (x, b) => x.fired && x.bell === bell &&
    x.file === b.replace("third", "a".repeat(126) + "\nthird"),
  "a".repeat(126) + "\nsecond\nthird\n"]),
  // A page moves the view, so the selection is copied to be seen.
  ["shift-page-down-selects-a-page", (t) => { t.press(SPGDN, COPY); return { clip: t.read("TED.CLP"), at: t.at() }; },
    (x) => x.clip === body.slice(0, body.indexOf("line 23")) && x.at.line === 23],
];

let failed = 0;
for (const path of process.argv.slice(2)) {
  const ted = new Uint8Array(readFileSync(path));
  for (const [id, run, expect, b = body] of cases) {
    let x, ok;
    try {
      x = run(open(ted, b));
      ok = expect(x, b);
    } catch (error) {
      x = { error: String(error.message).split("\n")[0] };
      ok = false;
    }
    if (!ok) failed++;
    console.log(JSON.stringify({ image: basename(path), case: id, ok, ...x }));
  }
}
process.exit(failed ? 1 : 0);
