// The host-side Z80 decoder: every instruction form Atom accepts, decoded
// from bytes into Atom's syntax with its operands described, and the
// successor class TDB's stepping needs. It is the reference the rebuilder
// uses and the second implementation T3's decoding table is checked
// against. Bytes Atom never emits as an instruction decode as null, which
// a listing prints as DB.
//
// decode(read, pc) -> { length, mnemonic, operands, flow } or null, where
// read(address) returns a byte. An operand is { text } for a fixed operand,
// or { kind, value, text } for one that carries a value:
//   imm8, imm16    an immediate byte or word
//   addr           (nn): a 16-bit absolute address
//   port           (n): an 8-bit port
//   disp           (IX+d) or (IY+d), value the signed displacement
//   rel            a JR or DJNZ target, value the target address
//   rst            an RST address
// flow names the successor class: seq, jp, jpcc, jr, jrcc, djnz, call,
// callcc, rst, ret, retcc, retn, jpind (with reg), halt.

const R = ["B", "C", "D", "E", "H", "L", "(HL)", "A"];
const RP = ["BC", "DE", "HL", "SP"];
const RP2 = ["BC", "DE", "HL", "AF"];
const CC = ["NZ", "Z", "NC", "C", "PO", "PE", "P", "M"];
const ALU = ["ADD", "ADC", "SUB", "SBC", "AND", "XOR", "OR", "CP"];
const ROT = ["RLC", "RRC", "RL", "RR", "SLA", "SRA", "SLL", "SRL"];
const BLOCK = [
  ["LDI", "CPI", "INI", "OUTI"],
  ["LDD", "CPD", "IND", "OUTD"],
  ["LDIR", "CPIR", "INIR", "OTIR"],
  ["LDDR", "CPDR", "INDR", "OTDR"],
];

export const hex2 = (v) => `$${(v & 0xff).toString(16).toUpperCase().padStart(2, "0")}`;
export const hex4 = (v) => `$${(v & 0xffff).toString(16).toUpperCase().padStart(4, "0")}`;
const signed = (b) => (b & 0x80 ? b - 256 : b);
const fixed = (text) => ({ text });

/** ALU operation text: ADD, ADC and SBC take A, as Atom writes them. */
function alu(y, src) {
  return { mnemonic: ALU[y], operands: y === 0 || y === 1 || y === 3 ? [fixed("A"), src] : [src] };
}

/**
 * Decode one instruction at pc. Returns null for bytes no Atom source
 * encodes: a prefix Atom would not emit, an undefined ED opcode, an
 * alternative encoding Atom does not choose.
 */
export function decode(read, pc) {
  const at = (i) => read((pc + i) & 0xffff) & 0xff;
  const w = (i) => at(i) | (at(i + 1) << 8);
  const op = at(0);
  if (op === 0xcb) return decodeCB(at, pc, 1, null);
  if (op === 0xed) return decodeED(at, w, pc);
  if (op === 0xdd || op === 0xfd) return decodeIndex(at, w, pc, op === 0xdd ? "IX" : "IY");
  return decodeMain(at, w, pc, 0, null);
}

/** Unprefixed, or after DD/FD with ix set: offset is the prefix length. */
function decodeMain(at, w, pc, offset, ix) {
  const op = at(offset);
  const x = op >> 6;
  const y = (op >> 3) & 7;
  const z = op & 7;
  const p = y >> 1;
  const q = y & 1;
  const n = offset + 1; // the first byte after the opcode
  let used = false; // did the index prefix change anything?
  let dispAt = -1;
  // Registers, with the index prefix applied: HL to IX, H and L to the
  // halves, (HL) to (IX+d). An instruction with (IX+d) keeps H and L plain.
  const hasMem = (a, b) => a === 6 || b === 6;
  const reg = (k, memInsn) => {
    if (!ix) return k === 6 ? fixed("(HL)") : fixed(R[k]);
    if (k === 6) {
      used = true;
      dispAt = n;
      const d = signed(at(n));
      return { kind: "disp", value: d, base: ix, text: `(${ix}${d < 0 ? "-" : "+"}${Math.abs(d)})` };
    }
    if ((k === 4 || k === 5) && !memInsn) {
      used = true;
      return fixed(ix + (k === 4 ? "H" : "L"));
    }
    return fixed(R[k]);
  };
  const pair = (k, table = RP) => {
    if (ix && k === 2) {
      used = true;
      return fixed(ix);
    }
    return fixed(table[k]);
  };
  const extra = () => (dispAt >= 0 ? 1 : 0); // a displacement byte
  let r;
  if (x === 0) {
    if (z === 0) {
      if (y === 0) r = { mnemonic: "NOP", operands: [], length: 1 };
      else if (y === 1) r = { mnemonic: "EX", operands: [fixed("AF"), fixed("AF'")], length: 1 };
      else {
        const target = (pc + offset + 2 + signed(at(n))) & 0xffff;
        const rel = { kind: "rel", value: target, text: hex4(target) };
        if (y === 2) r = { mnemonic: "DJNZ", operands: [rel], length: 2, flow: "djnz" };
        else if (y === 3) r = { mnemonic: "JR", operands: [rel], length: 2, flow: "jr" };
        else r = { mnemonic: "JR", operands: [fixed(CC[y - 4]), rel], length: 2, flow: "jrcc" };
      }
    } else if (z === 1) {
      if (q === 0) r = { mnemonic: "LD", operands: [pair(p), { kind: "imm16", value: w(n), text: hex4(w(n)) }], length: 3 };
      else r = { mnemonic: "ADD", operands: [pair(2), pair(p)], length: 1 };
    } else if (z === 2) {
      const addr = { kind: "addr", value: w(n), text: `(${hex4(w(n))})` };
      if (p === 0) r = { mnemonic: "LD", operands: q ? [fixed("A"), fixed("(BC)")] : [fixed("(BC)"), fixed("A")], length: 1 };
      else if (p === 1) r = { mnemonic: "LD", operands: q ? [fixed("A"), fixed("(DE)")] : [fixed("(DE)"), fixed("A")], length: 1 };
      else if (p === 2) r = { mnemonic: "LD", operands: q ? [pair(2), addr] : [addr, pair(2)], length: 3 };
      else r = { mnemonic: "LD", operands: q ? [fixed("A"), addr] : [addr, fixed("A")], length: 3 };
    } else if (z === 3) r = { mnemonic: q ? "DEC" : "INC", operands: [pair(p)], length: 1 };
    else if (z === 4 || z === 5) {
      const o = reg(y, y === 6);
      r = { mnemonic: z === 4 ? "INC" : "DEC", operands: [o], length: 1 + extra() };
    } else if (z === 6) {
      if (ix && (y === 4 || y === 5)) return null; // Atom has no LD IXH,n
      const o = reg(y, y === 6);
      const at8 = n + extra();
      r = { mnemonic: "LD", operands: [o, { kind: "imm8", value: at(at8), text: hex2(at(at8)) }], length: 2 + extra() };
    } else r = { mnemonic: ["RLCA", "RRCA", "RLA", "RRA", "DAA", "CPL", "SCF", "CCF"][y], operands: [], length: 1 };
  } else if (x === 1) {
    if (y === 6 && z === 6) r = { mnemonic: "HALT", operands: [], length: 1, flow: "halt" };
    else {
      const mem = hasMem(y, z);
      const a = reg(y, mem);
      const b = reg(z, mem);
      r = { mnemonic: "LD", operands: [a, b], length: 1 + extra() };
    }
  } else if (x === 2) {
    const o = reg(z, z === 6);
    r = { ...alu(y, o), length: 1 + extra() };
  } else {
    const nn = { kind: "imm16", value: w(n), text: hex4(w(n)) };
    if (z === 0) r = { mnemonic: "RET", operands: [fixed(CC[y])], length: 1, flow: "retcc" };
    else if (z === 1) {
      if (q === 0) r = { mnemonic: "POP", operands: [pair(p, RP2)], length: 1 };
      else if (p === 0) r = { mnemonic: "RET", operands: [], length: 1, flow: "ret" };
      else if (p === 1) r = { mnemonic: "EXX", operands: [], length: 1 };
      else if (p === 2) {
        const via = ix ? ix : "HL";
        if (ix) used = true;
        r = { mnemonic: "JP", operands: [fixed(`(${via})`)], length: 1, flow: "jpind", reg: via };
      } else r = { mnemonic: "LD", operands: [fixed("SP"), pair(2)], length: 1 };
    } else if (z === 2) r = { mnemonic: "JP", operands: [fixed(CC[y]), nn], length: 3, flow: "jpcc" };
    else if (z === 3) {
      if (y === 0) r = { mnemonic: "JP", operands: [nn], length: 3, flow: "jp" };
      else if (y === 2) r = { mnemonic: "OUT", operands: [{ kind: "port", value: at(n), text: `(${hex2(at(n))})` }, fixed("A")], length: 2 };
      else if (y === 3) r = { mnemonic: "IN", operands: [fixed("A"), { kind: "port", value: at(n), text: `(${hex2(at(n))})` }], length: 2 };
      else if (y === 4) r = { mnemonic: "EX", operands: [fixed("(SP)"), pair(2)], length: 1 };
      else if (y === 5) r = { mnemonic: "EX", operands: [fixed("DE"), fixed("HL")], length: 1 };
      else if (y === 6) r = { mnemonic: "DI", operands: [], length: 1 };
      else if (y === 7) r = { mnemonic: "EI", operands: [], length: 1 };
      else return null; // CB is handled by the caller
    } else if (z === 4) r = { mnemonic: "CALL", operands: [fixed(CC[y]), nn], length: 3, flow: "callcc" };
    else if (z === 5) {
      if (q === 0) r = { mnemonic: "PUSH", operands: [pair(p, RP2)], length: 1 };
      else if (p === 0) r = { mnemonic: "CALL", operands: [nn], length: 3, flow: "call" };
      else return null; // a prefix, handled by the caller
    } else if (z === 6) {
      r = { ...alu(y, { kind: "imm8", value: at(n), text: hex2(at(n)) }), length: 2 };
    } else r = { mnemonic: "RST", operands: [{ kind: "rst", value: y * 8, text: String(y * 8) }], length: 1, flow: "rst" };
  }
  if (ix && !used) return null; // Atom never puts a prefix on these
  r.length += offset;
  r.flow ??= "seq";
  return r;
}

/** CB, or DD CB d / FD CB d with ix and the displacement before the opcode. */
function decodeCB(at, pc, offset, ix) {
  const op = ix ? at(3) : at(offset);
  const x = op >> 6;
  const y = (op >> 3) & 7;
  const z = op & 7;
  let target;
  if (ix) {
    const d = signed(at(2));
    target = { kind: "disp", value: d, base: ix, text: `(${ix}${d < 0 ? "-" : "+"}${Math.abs(d)})` };
  } else target = fixed(R[z]);
  const length = ix ? 4 : 2;
  if (x === 0) {
    const operands = [target];
    if (ix && z !== 6) operands.push(fixed(R[z]));
    return { mnemonic: ROT[y], operands, length, flow: "seq" };
  }
  if (x === 1) {
    if (ix && z !== 6) return null; // BIT has no register-copy form
    return { mnemonic: "BIT", operands: [fixed(String(y)), target], length, flow: "seq" };
  }
  const operands = [fixed(String(y)), target];
  if (ix && z !== 6) operands.push(fixed(R[z]));
  return { mnemonic: x === 2 ? "RES" : "SET", operands, length, flow: "seq" };
}

function decodeED(at, w, pc) {
  const op = at(1);
  const x = op >> 6;
  const y = (op >> 3) & 7;
  const z = op & 7;
  const p = y >> 1;
  const q = y & 1;
  if (x === 2) {
    if (z <= 3 && y >= 4) return { mnemonic: BLOCK[y - 4][z], operands: [], length: 2, flow: "seq" };
    return null;
  }
  if (x !== 1) return null;
  const seq = (mnemonic, operands = [], length = 2, flow = "seq") => ({ mnemonic, operands, length, flow });
  if (z === 0) return y === 6 ? seq("IN", [fixed("(C)")]) : seq("IN", [fixed(R[y]), fixed("(C)")]);
  if (z === 1) return y === 6 ? seq("OUT", [fixed("(C)"), fixed("0")]) : seq("OUT", [fixed("(C)"), fixed(R[y])]);
  if (z === 2) return seq(q ? "ADC" : "SBC", [fixed("HL"), fixed(RP[p])]);
  if (z === 3) {
    if (p === 2) return null; // Atom encodes LD (nn),HL and LD HL,(nn) without ED
    const addr = { kind: "addr", value: w(2), text: `(${hex4(w(2))})` };
    return seq("LD", q ? [fixed(RP[p]), addr] : [addr, fixed(RP[p])], 4);
  }
  if (z === 4) return y === 0 ? seq("NEG") : null;
  if (z === 5) {
    if (y === 0) return seq("RETN", [], 2, "retn");
    if (y === 1) return seq("RETI", [], 2, "retn");
    return null;
  }
  if (z === 6) {
    const mode = { 0: 0, 2: 1, 3: 2 }[y];
    return mode === undefined ? null : seq("IM", [fixed(String(mode))]);
  }
  return [seq("LD", [fixed("I"), fixed("A")]), seq("LD", [fixed("R"), fixed("A")]), seq("LD", [fixed("A"), fixed("I")]), seq("LD", [fixed("A"), fixed("R")]), seq("RRD"), seq("RLD")][y] ?? null;
}

function decodeIndex(at, w, pc, ix) {
  const next = at(1);
  if (next === 0xcb) return decodeCB(at, pc, 1, ix);
  if (next === 0xdd || next === 0xfd || next === 0xed) return null;
  return decodeMain(at, w, pc, 1, ix);
}

/** Atom's text for a decoded instruction: mnemonic, three spaces' pad, operands. */
export function format(insn, operandTexts) {
  const ops = (operandTexts ?? insn.operands.map((o) => o.text)).join(",");
  return ops ? `${insn.mnemonic.padEnd(4)} ${ops}` : insn.mnemonic;
}
