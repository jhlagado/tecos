// Build TC.COM, the Tec Commander prototype, from programs/tc/tc.asm with the
// pinned TAS. Writes build/tc/TC.COM and its symbols beside it.
//
//   node tools/tc.mjs

import { mkdirSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { assembleProgram } from "./lib/assemble.mjs";
import { isMain } from "./lib/main.mjs";

const root = resolve(import.meta.dirname, "..");

/** TC.COM's bytes and TAS's symbols. */
export const tcBuild = () => assembleProgram(resolve(root, "programs/tc/tc.asm"));

if (isMain(import.meta.url)) {
  const { bytes, symbols } = await tcBuild();
  const out = resolve(root, "build/tc");
  mkdirSync(out, { recursive: true });
  writeFileSync(resolve(out, "TC.COM"), bytes);
  writeFileSync(resolve(out, "tc.sym.json"), JSON.stringify(symbols, null, 1));
  const hex = (v) => v.toString(16).toUpperCase().padStart(4, "0") + "h";
  console.log(`build/tc/TC.COM: ${bytes.length} bytes, workspace ${hex(symbols.ImageEnd ?? symbols.IMAGEEND)} to ${hex(symbols.WsEnd ?? symbols.WSEND)}`);
}
