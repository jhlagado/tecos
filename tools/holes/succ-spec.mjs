// Hole TSUCC: the successor decoder. This module computes, from the raw
// bytes and the registers and with nothing from the host decoder, where
// control can go next: the independent implementation the hole and the host
// decoder's flow classes are both probed against.
//
// The output record, 8 bytes:
//   +0 count of successors, 0 to 2
//   +1 flags: bit 0, a call (+6 is the step-over address); bit 1, HALT
//   +2 successor 0, +4 successor 1, +6 the step-over address, or 0
//
// Registers come as a 16-byte image: F A C B E D L H, IX, IY, SP, PC, each
// pair little-endian; memory supplies the word at SP.

const word = (read, a) => read(a & 0xffff) | (read((a + 1) & 0xffff) << 8);

/** Instruction length from the bytes alone (for forms Atom emits). */
export function lengthOf(read, pc) {
  const b0 = read(pc);
  const b1 = read((pc + 1) & 0xffff);
  if (b0 === 0xcb) return 2;
  if (b0 === 0xed) {
    if ((b1 & 0xc7) === 0x43) return 4; // LD (nn),rp / LD rp,(nn)
    return 2;
  }
  if (b0 === 0xdd || b0 === 0xfd) {
    if (b1 === 0xcb) return 4;
    return 1 + lengthMain(b1, true);
  }
  return lengthMain(b0, false);
}

function lengthMain(op, ix) {
  const x = op >> 6;
  const z = op & 7;
  const y = (op >> 3) & 7;
  // (HL) operands take a displacement byte behind an index prefix.
  const mem = ix && ((x === 1 && (y === 6 || z === 6) && op !== 0x76) || (x === 2 && z === 6) || (x === 0 && (z === 4 || z === 5 || z === 6) && y === 6));
  let n;
  if (x === 0) {
    if (z === 0) n = y >= 2 ? 2 : 1;
    else if (z === 1) n = (y & 1) ? 1 : 3;
    else if (z === 2) n = y >= 4 ? 3 : 1;
    else if (z === 6) n = 2;
    else n = 1;
  } else if (x === 3) {
    if (z === 2 || z === 4) n = 3;
    else if (z === 3) n = y === 0 ? 3 : (y === 2 || y === 3) ? 2 : 1;
    else if (z === 5) n = y === 1 ? 3 : 1;
    else if (z === 6) n = 2;
    else n = 1;
  } else n = 1;
  return n + (mem ? 1 : 0);
}

/**
 * The successor record for the instruction at pc, given the register image
 * as an object { sp, hl, ix, iy, pc } and read(a) for memory.
 */
export function expectedSucc(read, pc, regs) {
  const out = new Uint8Array(8);
  const put = (i, v) => { out[i] = v & 0xff; out[i + 1] = (v >> 8) & 0xff; };
  const len = lengthOf(read, pc);
  const next = (pc + len) & 0xffff;
  const b0 = read(pc);
  const b1 = read((pc + 1) & 0xffff);
  const succ = (list, flags = 0, over = 0) => {
    out[0] = list.length;
    out[1] = flags;
    list.forEach((v, i) => put(2 + 2 * i, v));
    put(6, over);
    return out;
  };
  const top = word(read, regs.sp);
  if (b0 === 0xed) {
    if (b1 === 0x45 || b1 === 0x4d) return succ([top]);
    return succ([next]);
  }
  if (b0 === 0xdd || b0 === 0xfd) {
    if (b1 === 0xe9) return succ([b0 === 0xdd ? regs.ix : regs.iy]);
    return succ([next]);
  }
  if (b0 === 0xcb) return succ([next]);
  const x = b0 >> 6;
  const y = (b0 >> 3) & 7;
  const z = b0 & 7;
  const nn = word(read, pc + 1);
  const rel = (pc + 2 + ((b1 & 0x80) ? b1 - 256 : b1)) & 0xffff;
  if (b0 === 0x76) return succ([], 2);
  if (b0 === 0x10) return succ([rel, next]);
  if (b0 === 0x18) return succ([rel]);
  if (x === 0 && z === 0 && y >= 4) return succ([rel, next]);
  if (b0 === 0xc3) return succ([nn]);
  if (b0 === 0xcd) return succ([nn], 1, next);
  if (b0 === 0xc9) return succ([top]);
  if (b0 === 0xe9) return succ([regs.hl]);
  if (x === 3 && z === 2) return succ([nn, next]);
  if (x === 3 && z === 4) return succ([nn, next], 1, next);
  if (x === 3 && z === 0) return succ([top, next]);
  if (x === 3 && z === 7) return succ([y * 8], 1, next);
  return succ([next]);
}
