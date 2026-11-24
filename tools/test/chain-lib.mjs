// Helpers for the chained-line tests: assemble a source with a TAS.COM on
// the host, give its bytes or its error as one line, and read a case
// file.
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
