#!/usr/bin/env node
// An anchor for TSUCC's reference outside the references themselves: every
// successor case's instruction is executed on the pinned debug80-runtime
// from the case's registers and memory, and the PC it reaches must be one
// of the successors succ-spec predicts. A conditional jump, call or return
// runs twice, its condition's flag forced each way, and DJNZ with B = 1 and
// B = 5, so that each of the two successors is reached; HALT must halt. A
// repeating block instruction runs until PC leaves it: on its first run
// the anchor found it back at its own address, which the reference leaves
// out by the contract's meaning, a step of it runs it to its end.
// Writes evidence/t3/anchor-succ.json.

import { writeFileSync, mkdirSync } from "node:fs";
import { resolve } from "node:path";
import { createZ80Runtime } from "@jhlagado/debug80-runtime/z80/runtime";
import { ROOT } from "../tecos.mjs";
import { HOLES } from "./score.mjs";
import * as dec from "./decode-spec.mjs";
import * as suc from "./succ-spec.mjs";

const COND_FLAG = [0x40, 0x40, 0x01, 0x01, 0x04, 0x04, 0x80, 0x80]; // NZ Z NC C PO PE P M
const setFlags = (cpu, v) => { const f = cpu.flags; f.S = (v >> 7) & 1; f.Z = (v >> 6) & 1; f.Y = (v >> 5) & 1; f.H = (v >> 4) & 1; f.X = (v >> 3) & 1; f.P = (v >> 2) & 1; f.N = (v >> 1) & 1; f.C = v & 1; };

function execute(c, regs) {
  const mem = new Uint8Array(0x10000);
  for (let i = 0; i < 4; i += 1) mem[(c.at + i) & 0xffff] = c.bytes[i];
  mem[regs.sp] = c.top & 0xff;
  mem[(regs.sp + 1) & 0xffff] = c.top >> 8;
  const rt = createZ80Runtime({ memory: mem, startAddress: 0 }, 0);
  const cpu = rt.cpu;
  cpu.pc = c.at; cpu.sp = regs.sp; cpu.ix = regs.ix; cpu.iy = regs.iy;
  cpu.a = regs.af >> 8; setFlags(cpu, regs.af & 0xff);
  cpu.b = regs.bc >> 8; cpu.c = regs.bc & 0xff; cpu.d = regs.de >> 8; cpu.e = regs.de & 0xff; cpu.h = regs.hl >> 8; cpu.l = regs.hl & 0xff;
  // A repeating block instruction (LDIR and the like) runs to its end, as
  // the contract means a step of it: until PC leaves it.
  const repeats = c.bytes[0] === 0xed && (c.bytes[1] & 0xf4) === 0xb0;
  let r = rt.step();
  for (let n = 0; repeats && (cpu.pc & 0xffff) === c.at && n < 70000; n += 1) r = rt.step();
  const m = rt.hardware.memory;
  const overwrote = repeats && (m[c.at] !== c.bytes[0] || m[(c.at + 1) & 0xffff] !== c.bytes[1]);
  return { pc: cpu.pc & 0xffff, halted: !!r.halted, repeats, overwrote };
}

const rows = { cases: 0, runs: 0, outside: 0, bothReached: 0, conditional: 0, halts: 0, first: [] };
for (const c of HOLES.succ.cases()) {
  rows.cases += 1;
  const read = (a) => (a === c.regs.sp ? c.top & 0xff : a === ((c.regs.sp + 1) & 0xffff) ? c.top >> 8 : c.bytes[(a - c.at) & 0xffff] ?? 0);
  const rec = dec.expectedRecord(read, c.at);
  const flow = rec[2];
  const variants = [];
  if ([2, 4, 7, 10].includes(flow)) {
    const bit = COND_FLAG[rec[3]];
    variants.push({ ...c.regs, af: (c.regs.af & 0xff00) | ((c.regs.af & ~bit) & 0xff) }, { ...c.regs, af: (c.regs.af & 0xff00) | ((c.regs.af | bit) & 0xff) });
  } else if (flow === 5) {
    variants.push({ ...c.regs, bc: (c.regs.bc & 0xff) | 0x0100 }, { ...c.regs, bc: (c.regs.bc & 0xff) | 0x0500 });
  } else variants.push(c.regs);
  const reached = new Set();
  let predicted;
  for (const regs of variants) {
    rows.runs += 1;
    const want = suc.expectedSucc(read, c.at, { ...regs, pc: c.at });
    const list = [...Array(want[0])].map((_, i) => want[2 + 2 * i] | (want[3 + 2 * i] << 8));
    predicted = list;
    const got = execute(c, regs);
    if (want[1] & 2) {
      rows.halts += 1;
      if (!got.halted) { rows.outside += 1; if (process.env.ANCHOR_FIRST) process.exit(1); if (rows.first.length < 10) rows.first.push({ bytes: Buffer.from(c.bytes).toString("hex"), at: c.at, why: "HALT did not halt" }); }
      continue;
    }
    if (got.overwrote) { rows.overwrote = (rows.overwrote ?? 0) + 1; continue; }
    if (!list.includes(got.pc)) {
      rows.outside += 1;
      if (process.env.ANCHOR_FIRST) process.exit(1);
      if (rows.first.length < 10) rows.first.push({ bytes: Buffer.from(c.bytes).toString("hex"), at: c.at.toString(16), pc: got.pc.toString(16), predicted: list.map((x) => x.toString(16)) });
    }
    reached.add(got.pc);
  }
  if (variants.length === 2) {
    rows.conditional += 1;
    if (predicted.length === 2 && predicted.every((p) => reached.has(p))) rows.bothReached += 1;
    else if (predicted.length === 2 && predicted[0] === predicted[1]) rows.bothReached += 1; // a target equal to the next address
  }
}
mkdirSync(resolve(ROOT, "evidence/t3"), { recursive: true });
writeFileSync(resolve(ROOT, "evidence/t3/anchor-succ.json"), JSON.stringify({ what: "each TSUCC case executed on debug80-runtime; the PC reached must be a predicted successor", ...rows }, null, 1) + "\n");
console.log(JSON.stringify(rows));
if (rows.outside) process.exit(1);
