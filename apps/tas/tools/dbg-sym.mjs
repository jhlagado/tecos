#!/usr/bin/env node
// A symbol file from TAS's .TBG file: one line a global, its value in four
// hex digits and its name, for the tools that read TED's addresses by name.
// Global names carry the values of labels and equates.
//
//   node tools/dbg-sym.mjs NAME.TBG OUT.sym
//
// As a module: symbols(bytes) gives [[NAME, value], ...] in value order, the
// names in capitals; globals(bytes) gives each name as it was spelt.

import { readFileSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const RECORD = 128;
const NAMES = 1, LABELS = 2;

const word = (b, at) => b[at] | (b[at + 1] << 8);

/** The header's sections of a version 4 file, kind to its bytes. */
export function sections(bytes) {
  if (bytes.length < RECORD || bytes.length % RECORD !== 0) throw new Error("invalid debug file record length");
  const top = bytes.length - RECORD;
  const head = bytes.subarray(top);
  if (String.fromCharCode(...head.subarray(0, 4)) !== "TDBG" || head[4] !== 4) throw new Error("not a version 4 debug file");
  if (head[12] > 14) throw new Error("invalid section count");
  const out = new Map();
  for (let i = 0; i < head[12]; i += 1) {
    const e = 16 + i * 8;
    const from = word(head, e + 2) * RECORD, length = word(head, e + 4) + word(head, e + 6) * 0x10000;
    if (from + length > top) throw new Error("a section runs past the file");
    if (out.has(head[e])) throw new Error("duplicate section");
    out.set(head[e], bytes.subarray(from, from + length));
  }
  return out;
}

/** The globals of a version 4 debug file, each [name, value]. */
export function symbols(bytes) {
  return globals(bytes).map(r => [r.name.toUpperCase(), r.value])
    .sort((a, b) => a[1] - b[1]);
}

/** The globals by number, each { name, value, flags }: flags as docs/tbg4.md has them. */
export function globals(bytes) {
  const names = sections(bytes).get(NAMES);
  if (!names || names.length % 16) throw new Error("invalid global names");
  const out = [];
  for (let at = 0; at + 16 <= names.length; at += 16) {
    const r = names.subarray(at, at + 16);
    const name = [...String.fromCharCode(...r.subarray(0, 8)).replace(/\0+$/, "")].map((c, i) => (r[11] >> i) & 1 ? c.toLowerCase() : c).join("");
    out.push({ name, value: word(r, 8), flags: r[10] });
  }
  return out;
}

/**
 * The symbol content of a version 4 file, for comparing files across TAS
 * versions: the header with its section places zeroed, then the names and
 * labels sections.
 */
export function symbolContent(bytes) {
  const s = sections(bytes);
  const head = Buffer.from(bytes.subarray(bytes.length - RECORD));
  for (let i = 0; i < head[12]; i += 1) head[16 + i * 8 + 2] = head[16 + i * 8 + 3] = 0;
  return Buffer.concat([head, Buffer.from(s.get(NAMES) ?? []), Buffer.from(s.get(LABELS) ?? [])]);
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [dbg, sym] = process.argv.slice(2);
  if (!dbg || !sym) { console.error("usage: node tools/dbg-sym.mjs NAME.TBG OUT.sym"); process.exit(64); }
  const list = symbols(readFileSync(dbg));
  writeFileSync(sym, list.map(([n, v]) => `${v.toString(16).toUpperCase().padStart(4, "0")} ${n}\n`).join(""));
}
