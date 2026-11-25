// TEDP on a file larger than TED's text arena, on TEC-OS, in emulation.
// Usage: TECOS=/path/to/tec-os node ted/test/bigos.mjs TEDP.COM...
// Opens a 48 KiB file, edits at its top, middle and end, reached with ^F,
// saves, checks the file byte for byte, edits and saves again, and times
// opening, a find to the end and each Save. One JSON line per case; exit 1
// if a case fails.

import { readFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const TECOS = process.env.TECOS;
if (!TECOS) throw new Error("set TECOS to a built TEC-OS checkout");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 2_000_000_000;
const line = (i) => `line ${String(i).padStart(5, "0")} of a long file, words to fill it out\n`;
function body(lines, marks) {
  let s = "";
  for (let i = 0; i < lines; i++) s += (marks[i] ?? "") + line(i);
  return s;
}
const text = (image, name) => {
  const v = volume(image, "A");
  return v.find(name) ? Buffer.from(v.read(name, { text: true })).toString("latin1") : null;
};
const names = (image) => volume(image, "A").list().map((f) => f.name ?? f).sort();

let current = null;
function start(ted, name, content) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write(name, Buffer.from(content, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true });
  current = m;
  m.runUntil(() => m.ready?.() !== false && m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");
  const t = m.cycles;
  keys(m, `ted ${name.toLowerCase()}\r`, () => m.screen()[0] === content.split("\n")[0]);
  return { m, image, open: m.cycles - t };
}
function keys(m, s, done = () => true) {
  m.enqueueInput(s, "matrix");
  m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, JSON.stringify(s));
}
/**
 * S as a terminal sends it: each of TED's BDOS 6 reads takes the next byte.
 * The matrix keyboard has no ^F or ^S of its own, so control keys come this
 * way, as langos.mjs sends function keys.
 */
function burst(m, s, done = () => true) {
  const q = [...s].map((c) => c.charCodeAt(0)), cpu = m.cpu.cpu, step = m.step.bind(m);
  m.step = () => {
    if (q.length && m.pc === 5 && cpu.c === 6 && cpu.e === 0xff) {
      cpu.pc = m.read(cpu.sp) | (m.read(cpu.sp + 1) << 8);
      cpu.sp += 2;
      cpu.a = cpu.l = q.shift();
    }
    return step();
  };
  try { m.runUntil(() => !q.length && m.waitingForInput() && done(), LIMIT, JSON.stringify(s)); } finally { m.step = step; }
}
const status = (m) => m.screen()[23];
const seconds = (c) => +(c / 4_000_000).toFixed(2);

const cases = [];
cases.push({
  id: "big-edit-save",
  run(ted) {
    const original = body(1000, { 500: "MARKMID ", 990: "MARKEND " });
    const { m, image, open } = start(ted, "BIG.TXT", original);
    const x = { bytes: original.length, open: seconds(open) };
    let want = original;
    // Top: three bytes before everything.
    keys(m, "AAA", () => m.screen()[0].startsWith("AAA"));
    want = "AAA" + want;
    // Middle and end, by find: the cursor stops on the match.
    let t = m.cycles;
    burst(m, "\x06MARKMID\r", () => /Found|Wrapped/.test(status(m)));
    x.findMiddle = seconds(m.cycles - t);
    keys(m, "BBB");
    want = want.replace("MARKMID", "BBBMARKMID");
    t = m.cycles;
    burst(m, "\x06MARKEND\r", () => /Found|Wrapped/.test(status(m)));
    x.findEnd = seconds(m.cycles - t);
    keys(m, "CCC");
    want = want.replace("MARKEND", "CCCMARKEND");
    t = m.cycles;
    burst(m, "\x13", () => /Saved|failed/.test(status(m)));
    x.save1 = seconds(m.cycles - t);
    x.status1 = status(m).trim();
    const file1 = text(image, "BIG.TXT");
    x.first = file1 === want;
    if (!x.first) x.firstDiff = diff(file1, want);
    // Again after the Save: the saved file is now the document's.
    burst(m, "\x06MARKMID\r", () => /Found|Wrapped/.test(status(m)));
    burst(m, "\x08\x08\x08DDD");
    want = want.replace("BBBMARKMID", "DDDMARKMID");
    t = m.cycles;
    burst(m, "\x13", () => /Saved|failed/.test(status(m)) && !/\*/.test(status(m).slice(0, 30)));
    x.save2 = seconds(m.cycles - t);
    const file2 = text(image, "BIG.TXT");
    x.second = file2 === want;
    if (!x.second) x.secondDiff = diff(file2, want);
    x.names = names(image);
    x.top = m.screen()[0];
    return x;
  },
  expect: (x) => x.first && x.second && /Saved/.test(x.status1) && !x.names.some((n) => /\.(\$\$\$|BAK)$/.test(n)),
});

// Typing a long run joins one growing piece: 600 bytes typed at the middle,
// then saved.
cases.push({
  id: "big-typing",
  run(ted) {
    const original = body(1000, { 500: "MARKMID " });
    const { m, image } = start(ted, "BIG.TXT", original);
    burst(m, "\x06MARKMID\r", () => /Found|Wrapped/.test(status(m)));
    const typed = "0123456789".repeat(60);
    const t = m.cycles;
    for (let i = 0; i < typed.length; i += 30) keys(m, typed.slice(i, i + 30));
    const typing = seconds(m.cycles - t);
    burst(m, "\x13", () => /Saved|failed/.test(status(m)));
    const want = original.replace("MARKMID", typed + "MARKMID");
    const file = text(image, "BIG.TXT");
    return { typing, ok600: file === want, status: status(m).trim(), ...(file === want ? {} : { diff: diff(file, want) }) };
  },
  expect: (x) => x.ok600 && /Saved/.test(x.status),
});

function diff(a, b) {
  if (a == null) return "no file";
  let i = 0;
  while (i < a.length && a[i] === b[i]) i++;
  return { at: i, lengths: [a.length, b.length], got: JSON.stringify(a.slice(Math.max(0, i - 20), i + 40)), want: JSON.stringify(b.slice(Math.max(0, i - 20), i + 40)) };
}

let failed = 0;
for (const path of process.argv.slice(2)) {
  const ted = new Uint8Array(readFileSync(path));
  for (const c of cases) {
    let result;
    try {
      result = c.run(ted);
    } catch (error) {
      result = { error: String(error.message).split("\n")[0], screen: current?.screen().filter((l) => l.trim()).slice(-4) };
    }
    const ok = !result.error && c.expect(result);
    if (!ok) failed++;
    console.log(JSON.stringify({ image: basename(path), case: c.id, ok, ...result }));
  }
}
process.exit(failed ? 1 : 0);
