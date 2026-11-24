// Helpers for the chained-line tests: assemble a source with a TAS.COM on
// the host, give its bytes or its error as one line, decode the debug
// file's statements and regions, and read a case file.
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { assemble } from "../tas.mjs";

export const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
export const DIST = join(ROOT, "dist/TAS.COM");
export const FIXTURES = join(ROOT, "tools/test/chain");

/** A case file: cases after lines "== name", each a whole source. */
export function cases(file) {
  return readFileSync(join(FIXTURES, file), "latin1").split(/^== /m).slice(1).map((part) => {
    const nl = part.indexOf("\n");
    return { name: part.slice(0, nl).trim(), text: part.slice(nl + 1) };
  });
}

/** Expected results: "name<TAB>result" lines. */
export function expected(file) {
  return new Map(readFileSync(join(FIXTURES, file), "latin1").split("\n").filter(Boolean).map((l) => l.split("\t")));
}

/** Assembles text as T.ASM; gives { bytes, dbg, error }. */
export async function build(text, com = DIST, name = "T.ASM") {
  const dir = mkdtempSync(join(tmpdir(), "chain-"));
  try {
    writeFileSync(join(dir, name), Buffer.from(text.replace(/\r?\n/g, "\r\n") + "\x1a", "latin1"));
    const r = await assemble({ dir, root: name, com });
    if (r.code === 0xff00 || !r.bytes) return { error: r.console.replace(/[|/\\-]\x08| \x08/g, "").replace(/\s+/g, " ").trim() };
    return { bytes: Buffer.from(r.bytes), dbg: Buffer.from(r.dbg) };
  } finally { rmSync(dir, { recursive: true, force: true }); }
}

/** The result as one line: the bytes in hex, or ERR and the message. */
export const result = (r) => (r.error ? `ERR ${r.error}` : [...r.bytes].map((b) => b.toString(16).padStart(2, "0")).join(" "));

/** The statements and regions of a format 2 debug file, from docs/format.md. */
export function decode(b) {
  const w = (i) => b[i] | (b[i + 1] << 8);
  const statements = [], regions = [];
  let i = 0, address = 0, line = 0;
  for (;;) {
    const x = b[i++];
    if (x !== 0) {
      const a = x >> 4, l = x & 15;
      if (a) address += a; else { address = w(i); i += 2; }
      if (l) line += l; else { line = w(i); i += 2; }
      statements.push([address, line]);
      continue;
    }
    const tag = b[i++];
    if (tag === 0x01) { address = w(i); line = w(i + 2); i += 4; statements.push([address, line]); }
    else if (tag === 0x10) { address = w(i + 1); line = w(i + 3); i += 5; statements.push([address, line]); }
    else if ((tag & 0xf0) === 0x20) { regions.push([w(i), tag & 15]); i += 2; }
    else if (tag === 0x30) i += 2 + 8 * w(i);
    else if (tag === 0x50) i += 1 + 11 * b[i];
    else if (tag === 0x60) i += 4;
    else if (tag === 0xff) break;
    else throw new Error(`tag ${tag.toString(16)} at ${i - 1}`);
  }
  const h = (n) => n.toString(16).padStart(4, "0");
  return `statements ${statements.map(([a, l]) => `${h(a)}@${l}`).join(" ")}; regions ${regions.map(([a, k]) => `${h(a)}k${k}`).join(" ")}`;
}

/** A chained line of exactly L characters: S: nop, then \ nop pieces, padded with blanks. */
export function chain(L) {
  let s = "S: nop";
  while (s.length + 6 <= L) s += " \\ nop";
  return s.padEnd(L, " ");
}

/** The worst place for a long line: after a slide that left 129 bytes, it has 130 before the window's end. */
export function worst(line) {
  const comment = (n) => ";".padEnd(n - 2, "x") + "\n";
  return comment(767) + comment(128) + comment(767) + line + "\n S2: nop\n" + comment(64).repeat(128);
}
