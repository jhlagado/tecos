// TED, TED.COM and its map ted.sym, assembled from apps/ted/src by TED's own
// pinned TAS, apps/ted/dist/TAS.COM.

import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { assemble } from "../../apps/ted/tools/tas.mjs";
import { symbols } from "../../apps/ted/tools/dbg-sym.mjs";

/** TED's image and its map from the sources in ROOT, a matched pair. */
export async function tedProgram(root) {
  const run = await assemble({ dir: resolve(root, "apps/ted/src"), root: "ted.asm", out: "TED.COM", com: resolve(root, "apps/ted/dist/TAS.COM") });
  if (run.code === 0xff00 || !run.bytes || !run.dbg) throw new Error(`TED did not assemble:\n${run.console}`);
  const sym = symbols(run.dbg).map(([name, value]) => `${value.toString(16).toUpperCase().padStart(4, "0")} ${name}\n`).join("");
  return { bytes: Buffer.from(run.bytes), sym: Buffer.from(sym, "latin1") };
}

/** TED built into ROOT's build/ted: the paths of TED.COM and ted.sym. */
export async function tedFiles(root) {
  const { bytes, sym } = await tedProgram(root);
  const dir = resolve(root, "build/ted");
  mkdirSync(dir, { recursive: true });
  const com = resolve(dir, "TED.COM"), map = resolve(dir, "ted.sym");
  // Tests in other processes may be reading them: an unchanged file is left alone.
  for (const [path, want] of [[com, bytes], [map, sym]]) {
    if (!existsSync(path) || !readFileSync(path).equals(want)) writeFileSync(path, want);
  }
  return { com, map };
}
