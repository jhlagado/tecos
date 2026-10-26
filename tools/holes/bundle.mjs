#!/usr/bin/env node
// Make a generator's bundle for a hole: its contract, the visible third of
// its cases with their expected outputs, a runner for those cases alone, and
// notes on Atom's syntax. No body, no specification code, no held-out case.
//
//   node tools/holes/bundle.mjs HOLE DIR

import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT } from "../tecos.mjs";
import { HOLES } from "./score.mjs";
import * as dec from "./decode-spec.mjs";
import * as suc from "./succ-spec.mjs";

const [, , holeName, dirArg] = process.argv;
const dir = resolve(dirArg);
mkdirSync(dir, { recursive: true });
const hole = HOLES[holeName];
const visible = dec.split(hole.cases()).visible;
const hex = (b) => Buffer.from(b).toString("hex");

// Expected outputs for the visible cases only.
let cases;
if (holeName === "decode") {
  cases = visible.map((c) => ({ at: c.at, bytes: hex(c.bytes), record: hex(dec.expectedRecord((a) => c.bytes[(a - c.at) & 0xffff] ?? 0, c.at)) }));
} else if (holeName === "succ") {
  cases = visible.map((c) => {
    const read = (a) => (a === c.regs.sp ? c.top & 0xff : a === ((c.regs.sp + 1) & 0xffff) ? c.top >> 8 : c.bytes[(a - c.at) & 0xffff] ?? 0);
    return { at: c.at, bytes: hex(c.bytes), regs: c.regs, top: c.top, record: hex(dec.expectedRecord(read, c.at)), successors: hex(suc.expectedSucc(read, c.at, c.regs)) };
  });
} else {
  cases = visible.map((c) => ({ length: c.length, delta: c.delta, body: hex(c.body), bitmap: hex(c.bitmap) }));
}
writeFileSync(resolve(dir, "visible.json"), JSON.stringify({ hole: holeName, cases }, null, 0));

// The contract: the hole's section of docs/tdb.md.
const tdb = readFileSync(resolve(ROOT, "docs/tdb.md"), "utf8");
const name = { decode: "TDECODE", succ: "TSUCC", reloc: "TRELOC" }[holeName];
const start = tdb.indexOf(`### ${name}`);
const end = tdb.indexOf("\n### ", start + 4);
let contract = tdb.slice(start, end < 0 ? tdb.indexOf("\n## ", start) : end);
if (holeName === "succ") {
  // TSUCC reads TDECODE's record: carry its layout.
  const ds = tdb.indexOf("The record:");
  const de = tdb.indexOf("`@cases include=`", ds);
  contract += "\n\nTDECODE's record, which TSUCC reads:\n\n" + tdb.slice(ds + "The record:".length, de);
}
writeFileSync(resolve(dir, "CONTRACT.md"), `# Hole ${name}\n\nWrite one Z80 source file, in Atom's syntax (ATOM.md), whose entry label is \`${name}\`, meeting this contract. Labels of your own must not clash with the entry label. The file is assembled at an origin the caller chooses (A000h when scored); absolute addresses within it are fine, and a variable may live in it as DB or DS.\n\n${contract}\n\nCheck a candidate on the visible cases with:\n\n    node run.mjs YOURFILE.asm\n\nMinimise size first, then cycles, within the budgets. Report the file, its size and its result on the visible cases.\n`);

writeFileSync(resolve(dir, "ATOM.md"), `# Atom's syntax, in brief

- One statement a line: \`label:\` then an instruction or directive, or a
  directive alone. A comment starts at \`;\`.
- Names have at most 8 characters, letters, digits and \`_\`, case ignored.
  A name starting with \`.\` is private to the global label before it, and
  may be reused under another global label.
- Numbers: \`$1F\`, \`1FH\` (a leading digit), \`31\`, \`%00011111\`, \`'A'\`.
  \`$\` alone is the current address.
- \`NAME EQU value\`; \`DB 1,2,"text",0\`; \`DW word,label\`; \`DS count\` or
  \`DS count,fill\`.
- Expressions: + - * / % & ^ | << >> ~, parentheses, LOW() and HIGH(). A
  forward reference may only be a name plus or minus a constant.
- Instructions as Zilog writes them: \`LD (IX+5),A\`, \`JP (HL)\`,
  \`EX AF,AF'\`, \`IN A,(C)\`, \`ADD A,B\`, \`SUB B\`. JR and DJNZ are never
  widened: a target out of range is an error.
- No macros, no conditional assembly beyond %IF, no ORG needed: the runner
  supplies the origin.
`);

const atomCli = resolve(ROOT, "build/atom-pinned/bin/atom.mjs");
const runtime = resolve(ROOT, "node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js");
writeFileSync(resolve(dir, "run.mjs"), `// Run a candidate on this bundle's visible cases.
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createZ80Runtime } from ${JSON.stringify(runtime)};

const ATOM = ${JSON.stringify(atomCli)};
const ORIGIN = 0x4000, REC = 0x9000, OUT = 0x9100, REGS = 0x9200, SENTINEL = 0xfff0, STACK = 0xffe0;
const file = process.argv[2];
const work = mkdtempSync(join(tmpdir(), "cand-"));
writeFileSync(join(work, "CAND.ASM"), "        ORG     $4000\\n" + readFileSync(file, "latin1"));
try { execFileSync(process.execPath, [ATOM, "CAND.ASM", "OUT.BIN", "OUT.SYM"], { cwd: work, stdio: ["ignore", "pipe", "pipe"] }); }
catch (e) { console.log(String(e.stderr)); process.exit(1); }
const bin = readFileSync(join(work, "OUT.BIN"));
const sym = new Map(readFileSync(join(work, "OUT.SYM"), "latin1").split(/\\r?\\n/).map((l) => /^([0-9A-F]{4}) (\\S+)/.exec(l)).filter(Boolean).map((m) => [m[2].toUpperCase(), parseInt(m[1], 16)]));
const { hole, cases } = JSON.parse(readFileSync(new URL("./visible.json", import.meta.url), "utf8"));
const entry = sym.get(${JSON.stringify(name)});
if (entry === undefined) { console.log("no entry ${name}"); process.exit(1); }
const unhex = (s) => Uint8Array.from(Buffer.from(s, "hex"));
function call(memory, regs) {
  const mem = new Uint8Array(0x10000);
  mem.set(bin, ORIGIN);
  for (const [a, b] of memory) mem.set(b, a);
  mem[SENTINEL] = 0x76;
  const rt = createZ80Runtime({ memory: mem, startAddress: 0 }, 0);
  const cpu = rt.cpu, m = rt.hardware.memory;
  let sp = STACK; m[--sp] = SENTINEL >> 8; m[--sp] = SENTINEL & 0xff; cpu.sp = sp; cpu.pc = entry;
  for (const k of ["a","b","c","d","e","h","l"]) if (regs[k] !== undefined) cpu[k] = regs[k];
  if (regs.ix !== undefined) cpu.ix = regs.ix; if (regs.iy !== undefined) cpu.iy = regs.iy;
  let cycles = 0, low = sp;
  while (cpu.pc !== SENTINEL) { const r = rt.step(); cycles += r.cycles ?? 0; if (cpu.sp < low) low = cpu.sp; if (cycles > 3000000) throw new Error("no return; pc=" + cpu.pc.toString(16)); }
  return { cpu, m, cycles, stack: STACK - 2 - low };
}
let pass = 0, fail = 0, maxCycles = 0, maxStack = 0; const shown = [];
for (const c of cases) {
  let ok = true, why = "";
  try {
    if (hole === "decode") {
      const bytes = unhex(c.bytes), mem = [[c.at, bytes.slice(0, Math.min(4, 0x10000 - c.at))], [0, c.at > 0xfffc ? bytes.slice(0x10000 - c.at) : new Uint8Array(0)], [REC, new Uint8Array(17).fill(0xaa)]];
      const r = call(mem, { h: c.at >> 8, l: c.at & 0xff, ix: REC });
      const got = Buffer.from(r.m.slice(REC, REC + 17)).toString("hex");
      const len = parseInt(c.record.slice(0, 2), 16);
      if (got !== c.record) { ok = false; why = "record " + got + " wanted " + c.record; }
      else if (r.cpu.a !== len || r.cpu.flags.C !== (len === 0 ? 1 : 0) || r.cpu.ix !== REC) { ok = false; why = "A, carry or IX wrong"; }
      maxCycles = Math.max(maxCycles, r.cycles); maxStack = Math.max(maxStack, r.stack);
    } else if (hole === "succ") {
      const img = new Uint8Array(16), put = (i, v) => { img[i] = v & 255; img[i + 1] = (v >> 8) & 255; };
      put(0, c.regs.af); put(2, c.regs.bc); put(4, c.regs.de); put(6, c.regs.hl); put(8, c.regs.ix); put(10, c.regs.iy); put(12, c.regs.sp); put(14, c.at);
      const mem = [[REC, unhex(c.record)], [REGS, img], [OUT, new Uint8Array(8).fill(0xaa)], [c.regs.sp, Uint8Array.from([c.top & 255, c.top >> 8])]];
      const r = call(mem, { ix: REC, iy: REGS, d: OUT >> 8, e: OUT & 255 });
      const got = Buffer.from(r.m.slice(OUT, OUT + 8)).toString("hex");
      if (got !== c.successors) { ok = false; why = "successors " + got + " wanted " + c.successors + " for " + c.bytes + "@" + c.at.toString(16); }
      else if (r.cpu.ix !== REC || r.cpu.iy !== REGS) { ok = false; why = "IX or IY not preserved"; }
      maxCycles = Math.max(maxCycles, r.cycles); maxStack = Math.max(maxStack, r.stack);
    } else {
      const body = unhex(c.body), bitmap = unhex(c.bitmap);
      const want = body.map((b, i) => ((bitmap[i >> 3] >> (7 - (i & 7))) & 1 ? (b + c.delta) & 255 : b));
      const r = call([[0x5000, body], [0x6800, bitmap], [0x7000, new Uint8Array(c.length + 1).fill(0xaa)]], { h: 0x50, l: 0, d: 0x70, e: 0, b: c.length >> 8, c: c.length & 255, ix: 0x6800, a: c.delta });
      const got = r.m.slice(0x7000, 0x7000 + c.length);
      if (!got.every((b, i) => b === want[i]) || r.m[0x7000 + c.length] !== 0xaa) { ok = false; why = "wrong bytes for length " + c.length + " delta " + c.delta; }
      maxCycles = Math.max(maxCycles, r.cycles); maxStack = Math.max(maxStack, r.stack);
    }
  } catch (e) { ok = false; why = e.message; }
  if (ok) pass++; else { fail++; if (shown.length < 15) shown.push(why); }
}
console.log(JSON.stringify({ size: bin.length, cases: cases.length, pass, fail, maxCycles, maxStack, failures: shown }, null, 1));
`);
console.log(`${dir}: ${cases.length} visible cases`);
