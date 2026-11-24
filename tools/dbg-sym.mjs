#!/usr/bin/env node
// A symbol file from TAS's debug file: one line a global, its value in four
// hex digits and its name, for the tools that read TED's addresses by name.
// It reads format 2 (docs/format.md): the header in the last record, then the
// globals sorted by value.
//
//   node tools/dbg-sym.mjs NAME.TBG OUT.sym
//
// As a module: symbols(bytes) gives [[name, value], ...] in the file's order.

import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const RECORD = 128;
const RADIX = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_";

/** The globals of a format 2 debug file, each [name, value]. */
export function symbols(bytes) {
  if (bytes.length < RECORD || bytes.length % RECORD !== 0) throw new Error("invalid debug file record length");
  const head = bytes.subarray(bytes.length - RECORD);
  const word = (b, at) => b[at] | (b[at + 1] << 8);
  if (String.fromCharCode(...head.subarray(0, 4)) !== "TDBG" || head[4] !== 2) throw new Error("not a format 2 debug file");
  const from = word(head, 12) * RECORD, count = word(head, 14);
  if (from + count * 8 > bytes.length - RECORD) throw new Error("global symbols overlap the debug header or run past the file");
  const out = [];
  for (let i = 0; i < count; i += 1) {
    const r = bytes.subarray(from + i * 8, from + i * 8 + 8);
    const w1 = word(r, 0), w2 = word(r, 2), w3 = word(r, 4) & 0x7ff;
    const chars = [Math.floor(w1 / 1600), Math.floor(w1 / 40) % 40, w1 % 40, Math.floor(w2 / 1600), Math.floor(w2 / 40) % 40, w2 % 40, Math.floor(w3 / 40), w3 % 40];
    if (chars.some((c) => c >= RADIX.length)) throw new Error("invalid packed global symbol name");
    out.push([chars.map((c) => RADIX[c]).join("").trimEnd(), word(r, 6)]);
  }
  return out;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [dbg, sym] = process.argv.slice(2);
  if (!dbg || !sym) { console.error("usage: node tools/dbg-sym.mjs NAME.TBG OUT.sym"); process.exit(64); }
  const list = symbols(readFileSync(dbg));
  writeFileSync(sym, list.map(([n, v]) => `${v.toString(16).toUpperCase().padStart(4, "0")} ${n}\n`).join(""));
}
