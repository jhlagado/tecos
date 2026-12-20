// Build TECO.COM, the Tec Commander prototype with its viewer and quick editor,
// with the pinned TAS. Writes build/tc/TECO.COM and its symbols.
//
//   node tools/tc.mjs

import { mkdirSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { assembleProgram } from "./lib/assemble.mjs";
import { isMain } from "./lib/main.mjs";

const root = resolve(import.meta.dirname, "..");

/** TECO.COM's bytes and symbols. */
export const tcBuild = () => assembleProgram(resolve(root, "programs/tc/tc.asm"));

if (isMain(import.meta.url)) {
  const { bytes, symbols } = await tcBuild();
  const out = resolve(root, "build/tc");
  mkdirSync(out, { recursive: true });
  writeFileSync(resolve(out, "TECO.COM"), bytes);
  writeFileSync(resolve(out, "tc.sym.json"), JSON.stringify(symbols, null, 1));
  const hex = (v) => v.toString(16).toUpperCase().padStart(4, "0") + "h";
  console.log(`build/tc/TECO.COM: ${bytes.length} bytes, workspace ${hex(symbols.IMAGEEND)} to ${hex(symbols.WSEND)}, text from ${hex(symbols.WSEND)}`);
}
