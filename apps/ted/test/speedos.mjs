// TED's speed on a 64 KB document, on Tecos, in emulation.
// Usage: node test/speedos.mjs TED.COM...
// Opens a 63,992-byte file of 1,333 lines, pages down and up, finds a
// mark ten lines from the end, types there, goes to line 1 and to the last
// line, types at the top, finds a line whose first byte is on every line,
// saves and checks the file byte for byte; then opens the saved file at
// line 1,300. Each step's guest seconds at 4 MHz go to one JSON line per
// image, with "same": the steps whose whole screen differs from the first
// image's. SYM=ted.sym and PROF=n name each step's n costliest routines,
// TED's from the map and Tecos's from its debug map. Exit 1 if the saved
// file differs, a step stalls or a screen differs from the first image's.

import { existsSync, readFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

// The Tecos checkout this folder is in, or another named by TECOS.
const TECOS = process.env.TECOS ?? resolve(import.meta.dirname, "../../..");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = +(process.env.LIMIT ?? 4_000_000_000);
const LINES = 1333;
const MARK = LINES - 10;
const line = (i) => `line ${String(i).padStart(5, "0")} of a long file, words to fill it out\n`;
let original = "";
for (let i = 0; i < LINES; i++) original += (i === MARK ? "MARKEND " : "") + line(i);

const paths = process.argv.slice(2);
const symPath = process.env.SYM;
const top = +(process.env.PROF ?? 0);
const tedSyms = top && symPath ? readFileSync(symPath, "utf8").trim().split("\n")
  .map((l) => l.split(/\s+/)).map(([a, n]) => [parseInt(a, 16), n]).filter(([a]) => a >= 0x100 && a < 0x8000)
  .sort((x, y) => x[0] - y[0]) : [];
const osMap = resolve(TECOS, "build/tecos/tecos.d8.json");
const osSyms = top && existsSync(osMap) ? JSON.parse(readFileSync(osMap, "utf8")).symbols
  .filter((s) => s.kind === "label").map((s) => [s.address, "os:" + s.name]).sort((x, y) => x[0] - y[0]) : [];

function look(syms, pc) {
  let lo = 0, hi = syms.length - 1, r = "?" + (pc >> 8).toString(16);
  while (lo <= hi) {
    const mid = (lo + hi) >> 1;
    if (syms[mid][0] <= pc) { r = syms[mid][1]; lo = mid + 1; } else hi = mid - 1;
  }
  return r;
}
let tedEnd = 0;
const where = (pc) => pc >= 0xc000 ? look(osSyms, pc) : pc >= tedEnd ? "ram:" + (pc >> 8).toString(16) : look(tedSyms, pc);

function run(tedPath) {
  const ted = new Uint8Array(readFileSync(tedPath));
  tedEnd = 0x100 + ted.length;
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("BIG.TXT", Buffer.from(original, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true });
  m.runUntil(() => m.ready?.() !== false && m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");

  let prof = null;
  if (top) {
    const step = m.step.bind(m);
    m.step = () => {
      const pc = m.pc, c = m.cycles, r = step();
      if (prof) prof.set(pc, (prof.get(pc) ?? 0) + m.cycles - c);
      return r;
    };
  }
  function keys(s, done = () => true) {
    m.enqueueInput(s, "matrix");
    m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), LIMIT, JSON.stringify(s));
  }
  /** S as a terminal sends it, one byte to each of TED's BDOS 6 reads (as bigos.mjs). */
  function burst(s, done = () => true) {
    const q = [...s].map((c) => c.charCodeAt(0)), cpu = m.cpu.cpu, saved = m.step, step = saved.bind(m);
    m.step = () => {
      if (q.length && m.pc === 5 && cpu.c === 6 && cpu.e === 0xff) {
        cpu.pc = m.read(cpu.sp) | (m.read(cpu.sp + 1) << 8);
        cpu.sp += 2;
        cpu.a = cpu.l = q.shift();
      }
      return step();
    };
    try { m.runUntil(() => !q.length && m.waitingForInput() && done(), LIMIT, JSON.stringify(s)); } finally { m.step = saved; }
  }
  const status = () => m.screen()[23];
  const row = (n) => m.screen()[n].trimEnd();
  const out = { image: basename(tedPath), bytes: original.length };
  const shots = {};
  const costs = {};
  function phase(id, fn) {
    if (process.env.TRACE) console.error(id, (m.cycles / 4e6).toFixed(1));
    if (top) prof = new Map();
    const t = m.cycles;
    fn();
    const total = m.cycles - t;
    out[id] = +(total / 4e6).toFixed(2);
    shots[id] = m.screen().map((l) => l.trimEnd()).join("\n");
    if (top) {
      const by = new Map();
      for (const [pc, c] of prof) by.set(where(pc), (by.get(where(pc)) ?? 0) + c);
      costs[id] = [...by].sort((x, y) => y[1] - x[1]).slice(0, top).map(([n, c]) => `${n} ${(100 * c / total).toFixed(1)}%`).join(", ");
      prof = null;
    }
  }

  let want = original;
  try {
    phase("open", () => keys("ted big.txt\r", () => /L1 C1/.test(status()) && original.startsWith(row(0))));
    phase("pgdn", () => burst("\x1b[6~", () => /L23 /.test(status())));
    phase("pgup", () => burst("\x1b[5~", () => /L1 /.test(status())));
    phase("findEnd", () => burst("\x06MARKEND\r", () => /Found|Wrapped|Not found/.test(status())));
    phase("typeEnd", () => keys("C"));
    out.findLine = (/L(\d+) C2 /.exec(status()) ?? [])[1];
    want = want.replace("MARKEND", "CMARKEND");
    phase("gotoTop", () => burst("\x0c1\r", () => /L1 C1/.test(status()) && row(0).startsWith("line 00000")));
    phase("gotoEnd", () => burst(`\x0c${LINES}\r`, () => new RegExp(`L${LINES} `).test(status())));
    phase("gotoTop2", () => burst("\x0c1\r", () => /L1 C1/.test(status())));
    phase("typeTop", () => keys("A"));
    want = "A" + want;
    phase("findCommon", () => burst(`\x06${"\x08".repeat(7)}line 01300\r`, () => /Found|Wrapped|Not found/.test(status())));
    burst("\x1b[C\x1b[D", () => /L\d+ C1 /.test(status())); // the status row shows the line again
    out.commonLine = (/L(\d+) /.exec(status()) ?? [])[1];
    phase("gotoTop3", () => burst("\x0c1\r", () => /L1 C1/.test(status())));
    phase("save", () => burst("\x13", () => /Saved|failed/.test(status())));
    out.status = status().trim();
    const saved = Buffer.from(volume(image, "A").read("BIG.TXT", { text: true })).toString("latin1");
    out.saved = saved === want;
    // The saved file opened again at a line far down: the first screen is
    // drawn before the shadow screen is on.
    burst("\x11", () => m.screen().some((l) => /A(:[^>]*)?>/.test(l)));
    phase("openAt", () => keys("ted big.txt 1300\r", () => /L1300 C1/.test(status())));
  } catch (e) {
    out.error = String(e.message).split("\n")[0];
    out.screen = m.screen().filter((l) => l.trim()).slice(-3);
  }
  return { out, costs, shots };
}

let failed = 0, first = null;
for (const path of paths) {
  const { out, costs, shots } = run(path);
  if (!first) first = shots;
  else out.differ = Object.keys(first).filter((id) => first[id] !== shots[id]);
  const ok = out.saved && out.findLine === String(MARK + 1) && out.commonLine === "1301" && !out.differ?.length;
  if (!ok) failed++;
  console.log(JSON.stringify(out));
  if (top) for (const [id, c] of Object.entries(costs)) console.log(`${id}: ${c}`);
}
process.exit(failed ? 1 : 0);
