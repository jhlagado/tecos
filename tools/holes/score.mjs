#!/usr/bin/env node
// The hole driver: assemble a candidate for a hole, run it on its cases on a
// bare Z80, and score it against the contract: outputs, clobbers, size,
// stack and cycles.
//
//   node tools/holes/score.mjs HOLE candidate.asm [--visible]
//
// HOLE is decode, succ or reloc. --visible runs only the visible third; the
// generators get that form. Without it every case runs, the held-out two
// thirds included. Prints a summary and exits 1 on any failure.

import { readFileSync } from "node:fs";
import { basename, dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { assembleAt, call } from "../z80run.mjs";
import * as dec from "./decode-spec.mjs";
import * as suc from "./succ-spec.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
export const ORIGIN = 0xa000; // where a candidate is assembled: clear of every case address
const REC = 0x9000; // the decoder's record, and the successor decoder's input
const OUT = 0x9100; // the successor record
const REGS = 0x9200; // the register image
const CODE = 0x2000; // instruction bytes under test are copied here...

/** The holes: entry labels, budgets and the case runners. */
export const HOLES = {
  decode: {
    entries: ["TDECODE"],
    size: 2600,
    cycles: 4000,
    stack: 16,
    cases() {
      // Each case with an alternate set of its own, never zero.
      const next = dec.rng(29);
      return dec.allCases().map((c) => ({
        ...c,
        alt: { a: next(), b: next(), c: next(), d: next() | 1, e: next() | 1, h: next(), l: next() },
        free: { a: next() | 1, b: next() | 1, c: next() | 1, d: next() | 1, e: next() | 1, iy: (next() << 8) | next() | 1 },
        shift: next() & 0x7f,
      }));
    },
    run(z, c) {
      // The record, output and image at an offset of the case's own, so a
      // body cannot lean on their low bytes being zero.
      const REC = 0x9000 + (c.shift ?? 0), OUT = 0x9100 + (c.shift ?? 0), REGS = 0x9200 + (c.shift ?? 0);
      // Put the bytes at their address, and a record of $AA under IX.
      const memory = { [c.at]: Uint8Array.from(c.bytes), [REC]: new Uint8Array(17).fill(0xaa) };
      if (c.at > 0xfffc) memory[c.at] = Uint8Array.from(c.bytes.slice(0, 0x10000 - c.at));
      if (c.at > 0xfffc) memory[0] = Uint8Array.from(c.bytes.slice(0x10000 - c.at));
      const read = (a) => c.bytes[(a - c.at) & 0xffff] ?? 0;
      const want = dec.expectedRecord(read, c.at);
      // The registers the contract leaves free hold the case's own values,
      // never all zero, and IY must come back as it went in.
      const fr = c.free ?? {};
      const r = call(z, "TDECODE", { regs: { a: fr.a, b: fr.b, c: fr.c, d: fr.d, e: fr.e, iy: fr.iy, h: c.at >> 8, l: c.at & 0xff, ix: REC, alt: c.alt }, memory, maxCycles: 200_000 });
      const got = r.memory.slice(REC, REC + 17);
      const problems = [];
      if (!got.every((b, i) => b === want[i])) problems.push(`record ${hex(got)} wanted ${hex(want)}`);
      if (r.regs.a !== want[0]) problems.push(`A=${r.regs.a} wanted the length ${want[0]}`);
      if (r.regs.carry !== (want[0] === 0)) problems.push(`carry ${r.regs.carry} wanted ${want[0] === 0}`);
      if (r.regs.ix !== REC) problems.push("IX not preserved");
      if (fr.iy !== undefined && r.regs.iy !== fr.iy) problems.push("IY not preserved");
      return { problems, cycles: r.cycles, stack: r.stackDepth };
    },
  },
  succ: {
    entries: ["TSUCC"],
    size: 400,
    cycles: 1500,
    stack: 16,
    cases() {
      // Valid instructions only, each with three register images.
      const out = [];
      const next = dec.rng(31);
      for (const c of dec.allCases()) {
        const read = (a) => c.bytes[(a - c.at) & 0xffff] ?? 0;
        if (!dec.expectedRecord(read, c.at)[0]) continue;
        for (let k = 0; k < 2; k += 1) {
          const w = () => (next() << 8) | next();
          // The alternate set too, never zero: a body may use it, and a
          // mutant that leans on it being zero survived when it always was.
          const alt = { a: next(), b: next(), c: next(), d: next() | 1, e: next() | 1, h: next(), l: next() };
          const free = { a: next() | 1, b: next() | 1, c: next() | 1, h: next() | 1, l: next() | 1 };
          out.push({ ...c, regs: { sp: 0x8000 + 2 * next(), hl: w(), ix: w(), iy: w(), af: w(), bc: w(), de: w() }, top: w(), alt, free, shift: next() & 0x7f });
        }
      }
      return out;
    },
    run(z, c) {
      // The record, output and image at an offset of the case's own, so a
      // body cannot lean on their low bytes being zero.
      const REC = 0x9000 + (c.shift ?? 0), OUT = 0x9100 + (c.shift ?? 0), REGS = 0x9200 + (c.shift ?? 0);
      const read = (a) => (a === c.regs.sp ? c.top & 0xff : a === ((c.regs.sp + 1) & 0xffff) ? c.top >> 8 : c.bytes[(a - c.at) & 0xffff] ?? 0);
      const record = dec.expectedRecord(read, c.at);
      const want = suc.expectedSucc(read, c.at, c.regs);
      const image = new Uint8Array(16);
      const put = (i, v) => { image[i] = v & 0xff; image[i + 1] = (v >> 8) & 0xff; };
      put(0, c.regs.af); put(2, c.regs.bc); put(4, c.regs.de); put(6, c.regs.hl);
      put(8, c.regs.ix); put(10, c.regs.iy); put(12, c.regs.sp); put(14, c.at);
      const memory = { [REC]: record, [REGS]: image, [OUT]: new Uint8Array(8).fill(0xaa), [c.regs.sp]: Uint8Array.from([c.top & 0xff, c.top >> 8]) };
      const fr = c.free ?? {};
      const r = call(z, "TSUCC", { regs: { a: fr.a, b: fr.b, c: fr.c, h: fr.h, l: fr.l, ix: REC, iy: REGS, d: OUT >> 8, e: OUT & 0xff, alt: c.alt }, memory, maxCycles: 100_000 });
      const got = r.memory.slice(OUT, OUT + 8);
      const problems = [];
      if (!got.every((b, i) => b === want[i])) problems.push(`successors ${hex(got)} wanted ${hex(want)}`);
      if (r.regs.ix !== REC || r.regs.iy !== REGS) problems.push("IX or IY not preserved");
      if (!r.memory.slice(REGS, REGS + 16).every((b, i) => b === image[i])) problems.push("register image changed");
      return { problems, cycles: r.cycles, stack: r.stackDepth };
    },
  },
  reloc: {
    entries: ["TRELOC"],
    size: 64,
    cycles: 700_000,
    stack: 16,
    cases() {
      const out = [];
      const next = dec.rng(7);
      for (const length of [1, 7, 8, 9, 64, 255, 256, 257, 1000, 4095]) {
        for (const delta of [0, 1, 0x7f, 0x80, 0xff, next()]) {
          const body = Array.from({ length }, () => next());
          const bitmap = Array.from({ length: Math.ceil(length / 8) }, () => next());
          out.push({ length, delta, body, bitmap });
        }
      }
      return out;
    },
    run(z, c) {
      const src = 0x5000;
      const dst = 0x7000;
      const bmp = 0x6800;
      const want = c.body.map((b, i) => ((c.bitmap[i >> 3] >> (7 - (i & 7))) & 1 ? (b + c.delta) & 0xff : b));
      const memory = { [src]: Uint8Array.from(c.body), [bmp]: Uint8Array.from(c.bitmap), [dst]: new Uint8Array(c.length + 1).fill(0xaa) };
      const r = call(z, "TRELOC", { regs: { h: src >> 8, l: src & 0xff, d: dst >> 8, e: dst & 0xff, b: c.length >> 8, c: c.length & 0xff, ix: bmp, a: c.delta }, memory, maxCycles: 2_000_000 });
      const got = r.memory.slice(dst, dst + c.length);
      const problems = [];
      if (!got.every((b, i) => b === want[i])) problems.push(`first wrong byte at ${got.findIndex((b, i) => b !== want[i])}`);
      if (r.memory[dst + c.length] !== 0xaa) problems.push("wrote past the end");
      if (!r.memory.slice(src, src + c.length).every((b, i) => b === c.body[i])) problems.push("changed the source");
      return { problems, cycles: r.cycles, stack: r.stackDepth };
    },
  },
};

const hex = (b) => Buffer.from(b).toString("hex");

const caseCache = new Map();

/** Score candidate source text for a hole over the chosen cases; with
 *  firstFailure, stop at the first case that fails. */
export function score(holeName, source, { visible = false, limit = Infinity, firstFailure = false } = {}) {
  const hole = HOLES[holeName];
  let z;
  try {
    z = assembleAt({ "CAND.ASM": Buffer.from(source) }, "CAND.ASM", ORIGIN);
  } catch (e) {
    return { assembled: false, error: e.message };
  }
  for (const e of hole.entries) if (!z.symbols.has(e)) return { assembled: true, error: `no entry ${e}` };
  const size = z.bytes.length;
  if (!caseCache.has(holeName)) caseCache.set(holeName, hole.cases());
  const all = caseCache.get(holeName);
  const cases = visible ? dec.split(all).visible : all;
  let passed = 0;
  let maxCycles = 0;
  let maxStack = 0;
  const failures = [];
  for (const c of cases.slice(0, limit)) {
    let r;
    try {
      r = hole.run(z, c);
    } catch (e) {
      r = { problems: [e.message], cycles: 0, stack: 0 };
    }
    maxCycles = Math.max(maxCycles, r.cycles);
    maxStack = Math.max(maxStack, r.stack);
    if (r.problems.length) {
      failures.push({ case: c.bytes ? hex(c.bytes) + "@" + c.at.toString(16) : `length ${c.length} delta ${c.delta}`, problems: r.problems });
      if (firstFailure) break;
    } else passed += 1;
  }
  const budgets = [];
  if (size > hole.size) budgets.push(`size ${size} over ${hole.size}`);
  if (maxCycles > hole.cycles) budgets.push(`cycles ${maxCycles} over ${hole.cycles}`);
  if (maxStack > hole.stack) budgets.push(`stack ${maxStack} over ${hole.stack}`);
  return { assembled: true, cases: cases.length, passed, failed: failures.length, size, maxCycles, maxStack, budgets, failures: failures.slice(0, 20) };
}

if (process.argv[1] && basename(process.argv[1]) === "score.mjs") {
  const [, , holeName, file, ...flags] = process.argv;
  const r = score(holeName, readFileSync(resolve(file), "latin1"), { visible: flags.includes("--visible") });
  console.log(JSON.stringify(r, null, 1));
  process.exit(r.assembled && r.failed === 0 && !r.budgets.length ? 0 : 1);
}
