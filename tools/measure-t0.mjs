#!/usr/bin/env node
// T0's measurements on the machine, through the binding:
//   load   CR to the program's first instruction, by COM size
//   save   the CCP's SAVE, by pages
//   atom   stock ATOM.COM on every corpus program the machine can assemble,
//          in every format, each output compared with desktop Atom's; with
//          Atom's T-states charged to its routines as CPU, BDOS and disk time
//
//   node tools/measure-t0.mjs [load|save|atom ...]
// Writes evidence/t0/<part>.json.

import { mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { ROOT, card, boot, run, readFile, profile, figures, seconds } from "./tecos.mjs";
import { desktopAtom } from "./desktop.mjs";
import { routineSpans } from "./census.mjs";
import { createHash } from "node:crypto";

const OUT = resolve(ROOT, "evidence/t0");
mkdirSync(OUT, { recursive: true });
const ATOM = readFileSync(resolve(ROOT, "build/atom/ATOM.COM"));
const CENSUS = JSON.parse(readFileSync(resolve(ROOT, "build/atom/census.json"), "utf8"));
const MANIFEST = JSON.parse(readFileSync(resolve(ROOT, "corpus/manifest.json"), "utf8"));
const sha256 = (b) => createHash("sha256").update(b).digest("hex");
const parts = process.argv.slice(2);
const want = (p) => parts.length === 0 || parts.includes(p);
const write = (name, data) => writeFileSync(resolve(OUT, `${name}.json`), JSON.stringify(data, null, 1) + "\n");

/**
 * A machine output against desktop Atom's, recorded by length and SHA-256.
 * COM, BIN and SYM must match byte for byte up to the desktop length, with
 * less than one record of padding after it: desktop Atom already writes the
 * SYM with CR LF and a ^Z. Desktop Atom writes HEX with LF and no ^Z, so a
 * machine HEX is compared to its first ^Z with CR LF read as LF.
 */
export function compareOutput(format, got, expected) {
  if (format === "HEX") {
    const end = got.indexOf(0x1a);
    const text = Buffer.from(got.subarray(0, end < 0 ? got.length : end).toString("latin1").replace(/\r\n/g, "\n"), "latin1");
    const same = text.length === expected.bytes && sha256(text) === expected.sha256;
    return { same, bytes: got.length, normalisedBytes: text.length, rule: "to the first ^Z, CR LF as LF" };
  }
  const head = got.subarray(0, expected.bytes);
  const same = head.length === expected.bytes && sha256(head) === expected.sha256;
  const pad = got.subarray(expected.bytes);
  return { same: same && pad.length < 128, bytes: got.length, padding: pad.length, paddingBytes: [...new Set(pad)] };
}

/** Cycles from the CR that ends `line` to PC=0100h, then to the next prompt. */
function loadAndRun(m, line) {
  m.type(line);
  m.counters.reset();
  m.mark = m.output.length;
  m.type("\r");
  m.runUntil(() => m.pc === 0x100, 400_000_000, "program entry");
  const load = figures(m);
  m.counters.reset();
  m.expect(/\r\n[A-P]>$/, { maxCycles: 400_000_000 });
  return { load, exit: figures(m) };
}

if (want("load")) {
  const rows = [];
  for (const bytes of [128, 1024, 4096, 8192, 16384, 22680, 32768, 45056]) {
    const com = Buffer.alloc(bytes);
    com[0] = 0xc9; // RET
    const m = boot(card({ "P.COM": com }));
    const { load, exit } = loadAndRun(m, "P");
    rows.push({ bytes, records: Math.ceil(bytes / 128), loadCycles: load.cycles, loadSeconds: load.seconds, blockReads: load.blockReads, diskCycles: load.diskCycles, exitCycles: exit.cycles, exitSeconds: exit.seconds });
    console.log(`load ${bytes}: ${load.seconds} s, ${load.blockReads} block reads`);
  }
  write("load", { what: "CR to PC=0100h for a COM of the given size whose first byte is RET; exit is RET to the next prompt", rows });
}

if (want("save")) {
  const rows = [];
  for (const pages of [1, 8, 32, 64, 128]) {
    const m = boot(card({}));
    const r = run(m, `SAVE ${pages} S.COM`);
    rows.push({ pages, bytes: pages * 256, cycles: r.cycles, seconds: r.seconds, blockReads: r.blockReads, blockWrites: r.blockWrites, diskCycles: r.diskCycles });
    console.log(`save ${pages} pages: ${r.seconds} s, ${r.blockWrites} block writes, ${r.blockReads} reads`);
  }
  write("save", { what: "the CCP's SAVE n S.COM on an empty A:, CR to prompt, the command typed before the count starts", rows });
}

if (want("console")) {
  // 20 lines of 50 characters: BDOS function 2 per character, as a listing
  // is printed, and function 9 per line. CR to the prompt, less the same
  // program printing nothing.
  const body = {
    2: "Line: PUSH BC\n LD HL,Text\n.ch: LD A,(HL)\n CP '$'\n JR Z,.end\n PUSH HL\n LD E,A\n LD C,2\n CALL 5\n POP HL\n INC HL\n JR .ch\n.end: POP BC\n DJNZ Line\n RET\n",
    9: "Line: PUSH BC\n LD DE,Text\n LD C,9\n CALL 5\n POP BC\n DJNZ Line\n RET\n",
  };
  const prog = (fn) => {
    const src = `ORG $100\n LD B,20\n${body[fn]}Text: DB "0123456789ABCDEFGHIJ0123456789ABCDEFGHIJ012345678",13,10,"$"\n`;
    const d = desktopAtom({ "P.ASM": Buffer.from(src) }, "P.ASM", ["P.COM"]);
    if (!d.ok) throw new Error(d.stderr);
    return d.outputs["P.COM"];
  };
  const empty = Buffer.from([0xc9]);
  const rows = [];
  for (const con of ["serial", "tms", "glcd"]) {
    for (const fn of [2, 9]) {
      const m = boot(card({ "P.COM": prog(fn), "E.COM": empty }), { console: con });
      const base = run(m, "E").cycles;
      const r = run(m, "P");
      const cycles = r.cycles - base;
      rows.push({ console: con, bdosFunction: fn, characters: 20 * 51, cycles, seconds: +seconds(cycles).toFixed(3), perCharacterCycles: Math.round(cycles / (20 * 51)) });
      console.log(`console ${con} fn ${fn}: ${seconds(cycles).toFixed(3)} s for 20 lines`);
    }
  }
  write("console", { what: "20 lines of 49 characters plus CR LF printed by a COM, CR to prompt, less an empty COM's run; the command line is typed before the count starts", rows });
}

if (want("atom")) {
  const spans = routineSpans(CENSUS.routines, 0x5998);
  const totals = new Map();
  const runs = [];
  for (const p of MANIFEST.programs.filter((q) => q.onMachine)) {
    const dir = resolve(ROOT, "corpus", p.name);
    const files = p.name.startsWith("suite/")
      ? { [p.entry]: readFileSync(resolve(ROOT, "corpus/suite", p.entry)) }
      : Object.fromEntries(readdirSync(dir).map((n) => [n, readFileSync(join(dir, n))]));
    const stem = p.entry.replace(/\.ASM$/i, "");
    // CP/M Atom writes one image and optionally a SYM: the default COM, then
    // BIN with the SYM, then HEX; a program not at 0100h gets HEX and SYM.
    const commands = [];
    if (p.outputs.COM) {
      commands.push({ line: `ATOM ${stem}`, formats: ["COM"] });
      commands.push({ line: `ATOM ${stem} ${stem}.BIN ${stem}.SYM`, formats: ["BIN", "SYM"] });
      commands.push({ line: `ATOM ${stem} ${stem}.HEX`, formats: ["HEX"] });
    } else {
      commands.push({ line: `ATOM ${stem} ${stem}.HEX ${stem}.SYM`, formats: ["HEX", "SYM"] });
    }
    for (const c of commands) {
      const image = card({ "ATOM.COM": ATOM, ...files });
      const m = boot(image);
      const read = profile(m, spans, { wrappers: ["cpBdos"] });
      const r = run(m, c.line, { maxCycles: 20_000_000_000 });
      const compared = {};
      for (const f of c.formats) {
        const got = readFile(image, `${stem}.${f}`, { text: false });
        const expected = p.outputs[f];
        if (!got) {
          compared[f] = { same: false, reason: "not written" };
          continue;
        }
        compared[f] = compareOutput(f, got, expected);
      }
      const prof = read();
      for (const row of prof) {
        const t = totals.get(row.name) ?? { name: row.name, cpu: 0, bdos: 0, disk: 0, total: 0 };
        for (const k of ["cpu", "bdos", "disk", "total"]) t[k] += row[k];
        totals.set(row.name, t);
      }
      const ok = Object.values(compared).every((x) => x.same);
      runs.push({
        program: p.name,
        command: c.line,
        sourceBytes: p.sourceBytes,
        ok,
        compared,
        ...r,
        output: r.output.replace(/\r/g, "").trim().split("\n").slice(1).join(" | "),
        top: prof.slice(0, 12).map((x) => ({ ...x, seconds: +seconds(x.total).toFixed(3) })),
      });
      console.log(`${ok ? "same" : "DIFF"} ${c.line}: ${r.seconds} s (cpu ${seconds(r.cpuCycles).toFixed(2)}, os ${seconds(r.osCycles).toFixed(2)}, disk ${seconds(r.diskCycles).toFixed(2)}), ${r.blockReads} reads, ${r.blockWrites} writes`);
    }
  }
  const all = [...totals.values()].sort((a, b) => b.total - a.total);
  const sum = all.reduce((n, x) => n + x.total, 0);
  write("atom", {
    what: "stock ATOM.COM on the machine, every on-machine corpus program; outputs compared with desktop Atom 505cee1 by length and SHA-256, CP/M record padding reported",
    runs,
    profile: {
      what: "T-states charged to the Atom routine running, or the one whose BDOS call was in progress: cpu is Atom's own instructions, bdos is TEC-OS outside the disk routines, disk is SDREAD and SDWRITE",
      totalCycles: sum,
      routines: all.map((x) => ({ ...x, share: +(x.total / sum).toFixed(4) })),
    },
  });
}
