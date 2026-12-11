// The globals of a TBG, for comparing TAS with an older shipped TAS: each
// "VALUE NAME", names in capitals, in order of value then name. Version 3
// is read by tools/dbg-sym.mjs; version 2, which only the older baselines
// write, is read here.
import { symbols } from "../dbg-sym.mjs";

const RECORD = 128;
const RADIX = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_";
const word = (b, at) => b[at] | (b[at + 1] << 8);

function version2(bytes) {
  const head = bytes.subarray(bytes.length - RECORD);
  const from = word(head, 12) * RECORD, count = word(head, 14);
  const out = [];
  for (let i = 0; i < count; i += 1) {
    const r = bytes.subarray(from + i * 8, from + i * 8 + 8);
    const w1 = word(r, 0), w2 = word(r, 2), w3 = word(r, 4) & 0x7ff;
    const chars = [Math.floor(w1 / 1600), Math.floor(w1 / 40) % 40, w1 % 40, Math.floor(w2 / 1600), Math.floor(w2 / 40) % 40, w2 % 40, Math.floor(w3 / 40), w3 % 40];
    out.push([chars.map((c) => RADIX[c]).join("").trimEnd(), word(r, 6)]);
  }
  return out;
}

export function symList(bytes) {
  const b = Buffer.from(bytes);
  if (b.length < RECORD || b.length % RECORD || b.subarray(-RECORD, -RECORD + 4).toString() !== "TDBG") return null;
  const list = b[b.length - RECORD + 4] === 2 ? version2(b) : symbols(b);
  return list.map(([n, v]) => `${v.toString(16).padStart(4, "0")} ${n.toUpperCase()}`).sort();
}
