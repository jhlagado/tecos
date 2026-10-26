// The hole driver's machine: a bare Z80 with 64 KB of RAM, from the pinned
// debug80-runtime, for calling one routine with given registers and memory
// and reading back what it leaves. Every hole is scored through here.
//
//   const z = assembleAt(files, entry, origin)        desktop Atom, BIN
//   const r = call(z, label, { regs, memory, maxCycles })
// r is { regs, memory (the 64 KB after), cycles, stackDepth }. regs.alt
// gives the alternate set, which is otherwise zero.

import { createZ80Runtime } from "@jhlagado/debug80-runtime/z80/runtime";
import { desktopAtom } from "./desktop.mjs";

const SENTINEL = 0xfff0; // a HALT the routine returns to
const STACK = 0xffe0;

/** Assemble `files` at `origin` with desktop Atom: bytes and symbols. */
export function assembleAt(files, entry, origin) {
  const withOrg = { ...files };
  const root = `ROOT${Math.random().toString(36).slice(2, 6).toUpperCase()}.ASM`;
  withOrg[root] = Buffer.from(`        ORG     $${origin.toString(16)}\n%INCLUDE "${entry}"\n`);
  // A root may not carry the ORG ahead of an %INCLUDE in every Atom; put the
  // ORG in the entry's own text instead.
  const text = Buffer.from(files[entry]).toString("latin1");
  withOrg[entry] = Buffer.from(`        ORG     $${origin.toString(16)}\n${text}`, "latin1");
  delete withOrg[root];
  const d = desktopAtom(withOrg, entry, ["OUT.BIN", "OUT.SYM"]);
  if (!d.ok) throw new Error(d.stderr.trim());
  const symbols = new Map();
  for (const line of d.outputs["OUT.SYM"].toString("latin1").split(/\r?\n/)) {
    const m = /^([0-9A-F]{4}) (\S+)/.exec(line);
    if (m) symbols.set(m[2].toUpperCase(), parseInt(m[1], 16));
  }
  return { origin, bytes: d.outputs["OUT.BIN"], symbols };
}

const REG8 = ["a", "b", "c", "d", "e", "h", "l"];

/**
 * Call routine `label` (or an address) of the assembled program with the
 * given registers (a b c d e h l ix iy, f as a byte) and memory writes
 * ({ address: bytes }). Returns the registers, memory, cycles and the
 * deepest the stack went below its start.
 */
export function call(z, label, { regs = {}, memory = {}, maxCycles = 10_000_000, fill = 0 } = {}) {
  const mem = new Uint8Array(0x10000).fill(fill);
  mem.set(z.bytes, z.origin);
  for (const [a, b] of Object.entries(memory)) mem.set(b, Number(a));
  mem[SENTINEL] = 0x76;
  const rt = createZ80Runtime({ memory: mem, startAddress: 0 }, 0);
  const memory64 = rt.hardware.memory;
  const cpu = rt.cpu;
  const entry = typeof label === "number" ? label : z.symbols.get(label.toUpperCase());
  if (entry === undefined) throw new Error(`no routine ${label}`);
  let sp = STACK;
  memory64[--sp] = SENTINEL >> 8;
  memory64[--sp] = SENTINEL & 0xff;
  cpu.sp = sp;
  cpu.pc = entry;
  for (const k of REG8) if (regs[k] !== undefined) cpu[k] = regs[k] & 0xff;
  if (regs.ix !== undefined) cpu.ix = regs.ix & 0xffff;
  if (regs.iy !== undefined) cpu.iy = regs.iy & 0xffff;
  if (regs.f !== undefined) setFlags(cpu, regs.f);
  // The alternate set, zero unless given: { a b c d e h l } in regs.alt.
  for (const k of REG8) if (regs.alt?.[k] !== undefined) cpu[`${k}_prime`] = regs.alt[k] & 0xff;
  let cycles = 0;
  let low = sp;
  while (!(cpu.pc === SENTINEL)) {
    const r = rt.step();
    cycles += r.cycles ?? 0;
    if (cpu.sp < low) low = cpu.sp;
    if (cycles > maxCycles) throw new Error(`no return within ${maxCycles} cycles; pc=${cpu.pc.toString(16)}`);
    if (r.halted && cpu.pc !== SENTINEL) throw new Error(`halted at ${cpu.pc.toString(16)}`);
  }
  const out = { a: cpu.a, b: cpu.b, c: cpu.c, d: cpu.d, e: cpu.e, h: cpu.h, l: cpu.l, ix: cpu.ix, iy: cpu.iy, sp: cpu.sp, f: getFlags(cpu) };
  out.bc = (out.b << 8) | out.c;
  out.de = (out.d << 8) | out.e;
  out.hl = (out.h << 8) | out.l;
  out.carry = (out.f & 1) !== 0;
  out.zero = (out.f & 0x40) !== 0;
  return { regs: out, memory: memory64, cycles, stackDepth: STACK - 2 - low };
}

function getFlags(cpu) {
  const f = cpu.flags;
  return (f.S << 7) | (f.Z << 6) | (f.Y << 5) | (f.H << 4) | (f.X << 3) | (f.P << 2) | (f.N << 1) | f.C;
}

function setFlags(cpu, v) {
  const f = cpu.flags;
  f.S = (v >> 7) & 1; f.Z = (v >> 6) & 1; f.Y = (v >> 5) & 1; f.H = (v >> 4) & 1;
  f.X = (v >> 3) & 1; f.P = (v >> 2) & 1; f.N = (v >> 1) & 1; f.C = v & 1;
}
