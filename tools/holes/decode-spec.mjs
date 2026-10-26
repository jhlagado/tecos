// Hole TDECODE: the decoding table. This module defines, from the host
// decoder, the record the hole must produce for any bytes, and the cases
// that score it. docs/tdb.md gives the contract in words.

import { decode } from "../z80dis.mjs";

/** Mnemonic numbers, 1 to 68, in alphabetical order; 0 means not a form. */
export const MNEMONICS = [
  "ADC", "ADD", "AND", "BIT", "CALL", "CCF", "CP", "CPD", "CPDR", "CPI", "CPIR", "CPL",
  "DAA", "DEC", "DI", "DJNZ", "EI", "EX", "EXX", "HALT", "IM", "IN", "INC", "IND",
  "INDR", "INI", "INIR", "JP", "JR", "LD", "LDD", "LDDR", "LDI", "LDIR", "NEG", "NOP",
  "OR", "OTDR", "OTIR", "OUT", "OUTD", "OUTI", "POP", "PUSH", "RES", "RET", "RETI",
  "RETN", "RL", "RLA", "RLC", "RLCA", "RLD", "RR", "RRA", "RRC", "RRCA", "RRD", "RST",
  "SBC", "SCF", "SET", "SLA", "SLL", "SRA", "SRL", "SUB", "XOR",
];

/** Fixed operand numbers, 1 to 37. */
export const FIXED = [
  "A", "B", "C", "D", "E", "H", "L", "I", "R",
  "AF", "AF'", "BC", "DE", "HL", "SP", "IX", "IY", "IXH", "IXL", "IYH", "IYL",
  "(BC)", "(DE)", "(HL)", "(SP)", "(C)", "(IX)", "(IY)",
  "NZ", "Z", "NC", "PO", "PE", "P", "M", "0",
];

/** Flow classes. */
export const FLOWS = ["seq", "jp", "jpcc", "jr", "jrcc", "djnz", "call", "callcc", "rst", "ret", "retcc", "retn", "jpind", "halt"];

/** Operand kinds. */
export const KINDS = { fixed: 1, imm8: 2, imm16: 3, addr: 4, port: 5, disp: 6, rel: 7, rst: 8, number: 9 };

const CONDS = ["NZ", "Z", "NC", "C", "PO", "PE", "P", "M"];

/**
 * The 17-byte record for the instruction at pc, read through read(a):
 *  +0 length, 0 when the bytes are no form Atom emits
 *  +1 mnemonic number, +2 flow class, +3 condition 0-7 (cc forms) or the
 *  register of JP (HL), (IX), (IY) as 0, 1, 2; otherwise 0
 *  +4 operand count, then three operands of 4 bytes: kind, fixed number or
 *  index register (0 IX, 1 IY), value low, value high. Unused bytes are 0.
 */
export function expectedRecord(read, pc) {
  const r = new Uint8Array(17);
  const insn = decode(read, pc);
  if (!insn) return r;
  r[0] = insn.length;
  const m = MNEMONICS.indexOf(insn.mnemonic);
  if (m < 0) throw new Error(`mnemonic ${insn.mnemonic} not numbered`);
  r[1] = m + 1;
  r[2] = FLOWS.indexOf(insn.flow);
  if (["jpcc", "jrcc", "callcc", "retcc"].includes(insn.flow)) r[3] = CONDS.indexOf(insn.operands[0].text);
  if (insn.flow === "jpind") r[3] = ["HL", "IX", "IY"].indexOf(insn.reg);
  r[4] = insn.operands.length;
  insn.operands.forEach((op, i) => {
    const o = 5 + 4 * i;
    let kind;
    let reg = 0;
    let value = 0;
    if (!op.kind) {
      if (/^[0-7]$/.test(op.text) && (insn.mnemonic === "BIT" || insn.mnemonic === "RES" || insn.mnemonic === "SET" || insn.mnemonic === "IM")) {
        kind = KINDS.number;
        value = Number(op.text);
      } else {
        kind = KINDS.fixed;
        reg = FIXED.indexOf(op.text) + 1;
        if (reg === 0) throw new Error(`fixed operand ${op.text} not numbered`);
      }
    } else {
      kind = KINDS[op.kind];
      value = op.value & 0xffff;
      if (op.kind === "disp") reg = op.base === "IX" ? 0 : 1;
    }
    r[o] = kind;
    r[o + 1] = reg;
    r[o + 2] = value & 0xff;
    r[o + 3] = value >> 8;
  });
  return r;
}

/** Deterministic pseudo-random bytes. */
export function rng(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s * 1103515245 + 12345) >>> 0;
    return (s >>> 16) & 0xff;
  };
}

/**
 * Every case: an address and four bytes. Each opcode in every prefix group,
 * with operand bytes at the boundaries (0, 1, 7F, 80, FF) and random ones,
 * at addresses that take relative targets across 0000 and FFFF.
 */
export function allCases() {
  const cases = [];
  const operands = [[0, 0, 0], [1, 1, 1], [0x7f, 0x7f, 0x7f], [0x80, 0x80, 0x80], [0xff, 0xff, 0xff]];
  const next = rng(1975);
  for (let k = 0; k < 3; k += 1) operands.push([next(), next(), next()]);
  const addresses = [0x0100, 0x4000, 0xfffe, 0x0010];
  let n = 0;
  for (let a = 0; a < 256; a += 1) {
    for (const [x, y, z] of operands) {
      const at = addresses[n++ % addresses.length];
      cases.push({ at, bytes: [a, x, y, z] });
      cases.push({ at, bytes: [0xcb, a, x, y] });
      cases.push({ at, bytes: [0xed, a, x, y] });
      cases.push({ at, bytes: [0xdd, a, x, y] });
      cases.push({ at, bytes: [0xfd, a, x, y] });
      cases.push({ at, bytes: [0xdd, 0xcb, x, a] });
      cases.push({ at, bytes: [0xfd, 0xcb, x, a] });
    }
  }
  return cases;
}

/** One third visible, by a fixed stride; the rest held out. */
export function split(cases) {
  return { visible: cases.filter((_, i) => i % 3 === 0), heldOut: cases.filter((_, i) => i % 3 !== 0) };
}
