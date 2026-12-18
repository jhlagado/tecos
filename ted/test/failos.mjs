// A page read that fails while TED walks to a far line: TED must stop,
// draw and take keys again, as the editor before the one-pass walk did.
// Usage: TECOS=/path/to/tecos node ted/test/failos.mjs TED.COM...
// Opens a 64 KB file and finds a mark near its end. While that key runs,
// a read of record 60 that is not its first fails (BDOS 33 returns 6):
// the find reads the record once and passes, and the walk from the top
// to the mark reads it again and fails, as a card taken out would. TED
// must be waiting for a key within the budget; with reads working again,
// ^L 1 must show the first line. One JSON line per image; exit 1 if an
// image hangs or ends wrong.

import { readFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { pathToFileURL } from "node:url";

const TECOS = process.env.TECOS;
if (!TECOS) throw new Error("set TECOS to a built Tecos checkout");
const { boot, standardCard, volume, withShell } = await import(pathToFileURL(resolve(TECOS, "test/lib/fixtures.mjs")));

const LIMIT = 2_000_000_000;
const HANG = 800_000_000; // 200 guest seconds: the find takes about 20 to 60
const line = (i) => `line ${String(i).padStart(5, "0")} of a long file, words to fill it out\n`;
let body = "";
for (let i = 0; i < 1333; i++) body += (i === 1323 ? "MARKEND " : "") + line(i);

function run(path) {
  const ted = new Uint8Array(readFileSync(path));
  const image = standardCard();
  const a = volume(image, "A");
  a.write("TED.COM", ted);
  a.write("BIG.TXT", Buffer.from(body, "latin1"), { text: true });
  if (withShell) withShell(image);
  const m = boot(image, { tms: true, width: 80, matrix: true });
  const cpu = m.cpu.cpu, plain = m.step;
  const status = () => m.screen()[23];
  m.runUntil(() => m.ready?.() !== false && m.waitingForInput() && m.screen().some((l) => /A(:[^>]*)?>/.test(l)), LIMIT, "the prompt");
  m.enqueueInput("ted big.txt\r", "matrix");
  m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && /L1 C1/.test(status())), LIMIT, "open");

  // Keys as a terminal sends them, and the failing reads, in one step hook.
  let q = [], failing = false, failed = 0;
  const seen = new Set();
  const step = plain.bind(m);
  m.step = () => {
    if (m.pc === 5) {
      if (q.length && cpu.c === 6 && cpu.e === 0xff) {
        cpu.pc = m.read(cpu.sp) | (m.read(cpu.sp + 1) << 8);
        cpu.sp += 2;
        cpu.a = cpu.l = q.shift();
      } else if (cpu.c === 33) {
        const fcb = cpu.d * 256 + cpu.e;
        const rec = m.read(fcb + 33) | (m.read(fcb + 34) << 8);
        if (failing && rec === 60 && seen.has(rec)) {
          cpu.pc = m.read(cpu.sp) | (m.read(cpu.sp + 1) << 8);
          cpu.sp += 2;
          cpu.a = cpu.l = 6;
          failed++;
        }
        seen.add(rec);
      }
    }
    return step();
  };
  const out = { image: basename(path) };
  try {
    failing = true;
    q = [..."\x06MARKEND\r"].map((c) => c.charCodeAt(0));
    const t = m.cycles;
    m.runUntil(() => !q.length && m.waitingForInput(), HANG, "the find with failing reads");
    out.seconds = +((m.cycles - t) / 4e6).toFixed(2);
    out.failed = failed;
    failing = false;
    q = [..."\x0c1\r"].map((c) => c.charCodeAt(0));
    m.runUntil(() => !q.length && m.waitingForInput() && /L1 C1/.test(status()), LIMIT, "^L 1 after");
    out.after = m.screen()[0].trimEnd();
  } catch (e) {
    out.error = String(e.message).split("\n")[0];
    out.failed = failed;
  }
  out.ok = !out.error && out.failed > 0 && out.after === line(0).trimEnd();
  return out;
}

let bad = 0;
for (const path of process.argv.slice(2)) {
  const out = run(path);
  if (!out.ok) bad++;
  console.log(JSON.stringify(out));
}
process.exit(bad ? 1 : 0);
