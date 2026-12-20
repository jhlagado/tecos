// TED's find on Tecos, in emulation: each case's screens against a
// reference TED's.
// Usage: TECOS=/path/to/tecos node ted/test/findos.mjs REF.COM TED.COM...
// The first image is the reference, a TED from before the match keys: it
// gets ^N and ^P, and every later image Ctrl+Down and Ctrl+Up. At least
// two images are needed. Each case types its keys on a fresh
// card and records the whole screen after each step; every later image
// must show the same screens. Cases: a match across a 512-byte page of
// the file, a match across a piece boundary after an edit, a match in
// typed text, the next match and on past the end (Wrapped), back, a
// query not in the document, a query that runs past the document's end,
// a query whose first byte is on every line, and a find from the last
// byte. The reference goes to the next and previous match with ^N and ^P,
// as TED before the match keys did, and every later image with Ctrl+Down
// and Ctrl+Up, ESC [ 1 ; 5 B and A. One JSON line per image and case;
// exit 1 if a screen differs.

import { readFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

if (process.argv.length < 4) {
  console.error("usage: TECOS=/path/to/tecos node ted/test/findos.mjs REF.COM TED.COM...");
  process.exit(1);
}

const TECOS = process.env.TECOS;
if (!TECOS) throw new Error("set TECOS to a built Tecos checkout");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 2_000_000_000;
// Lines of 32 bytes, so a page of 512 holds 16 lines and the mark is placed
// to straddle the end of the first page (offset 512).
const line = (i) => `row ${String(i).padStart(3, "0")} of the find text...\n`.padStart(32, " ");
let body = "";
for (let i = 0; i < 120; i++) body += line(i);
// Put "SPLITMARK" across offset 512: 4 bytes before, 5 after.
body = body.slice(0, 508) + "SPLITMARK" + body.slice(517);
body += "the last line ends here";

function session(ted) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("FIND.TXT", Buffer.from(body, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true });
  m.runUntil(() => m.ready?.() !== false && m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");
  const keys = (s, done = () => true) => {
    m.enqueueInput(s, "matrix");
    m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, JSON.stringify(s));
  };
  const burst = (s) => {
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
  };
  keys("ted find.txt\r", () => /L1 C1/.test(m.screen()[23]));
  return { m, keys, burst, screen: () => m.screen().map((l) => l.trimEnd()).join("\n") };
}

// The prompt offers the last query: backspaces clear it first.
const F = (q) => `\x06${"\x08".repeat(12)}${q}\r`;
// The next and previous match, written as ^N and ^P and sent as each
// image's keys.
const NEXT = "\x0e", PREV = "\x10";
const matchKeys = (n, s) => (n === 0 ? s : s === NEXT ? "\x1b[1;5B" : s === PREV ? "\x1b[1;5A" : s);
const cases = [
  ["across-a-page", [F("SPLITMARK")]],
  ["next-and-wrap", [F("row 11"), NEXT, NEXT, NEXT]],
  ["previous", [F("row 05"), PREV, PREV, PREV]],
  ["not-found", [F("NOWHERE")]],
  ["past-the-end", [F("ends hereX")]],
  ["at-the-end", [F("ends here")]],
  ["common-first-byte", [F("row 099"), NEXT]],
  ["one-byte", [F("S"), NEXT, NEXT]],
  // Typed text makes pieces: a match across the typed text and the file,
  // and one wholly in the typed text, from the top and again to the next.
  ["across-a-piece", ["\x1b[B\x1b[B", "ZZQ", "\x0c1\r", F("ZQ  "), "\x0c1\r", F("Q  ro"), NEXT]],
  ["in-typed-text", ["\x1b[B", "QQQ", "\x0c1\r", F("QQ"), NEXT]],
  ["from-the-last-byte", [`\x0c999\r`, "\x1b[F", F("row 000")]],
];

const reference = new Map();
let failed = 0;
for (const [n, path] of process.argv.slice(2).entries()) {
  const ted = new Uint8Array(readFileSync(path));
  for (const [id, steps] of cases) {
    const r = { image: basename(path), case: id };
    try {
      const s = session(ted);
      const shots = [];
      for (const each of steps) {
        const step = matchKeys(n, each);
        if (step.startsWith("\x06") || step.startsWith("\x0c") || step.startsWith("\x1b") || /^[\x0e\x10]$/.test(step)) s.burst(step);
        else s.keys(step);
        shots.push(s.screen());
      }
      r.status = shots.map((x) => x.split("\n")[23].trim());
      if (n === 0) reference.set(id, shots);
      else {
        const want = reference.get(id);
        const at = shots.findIndex((x, i) => x !== want[i]);
        r.same = at < 0;
        if (at >= 0) { r.step = at; r.got = shots[at].split("\n").filter((l) => l).slice(-3); failed++; }
      }
    } catch (e) {
      r.error = String(e.message).split("\n")[0];
      if (n > 0) failed++;
    }
    console.log(JSON.stringify(r));
  }
}
process.exit(failed ? 1 : 0);
