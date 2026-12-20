import { cpSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { platform, root, tecos } from "./platform.mjs";

const { assembleProgram } = await tecos("tools/lib/assemble.mjs");

export async function tcBuild() {
  const dir = mkdtempSync(resolve(tmpdir(), "cmdr-"));
  try {
    cpSync(resolve(root, "src"), dir, { recursive: true });
    cpSync(resolve(platform, "src/abi.inc"), resolve(dir, "abi.inc"));
    return await assembleProgram(resolve(dir, "tc.asm"));
  } finally {
    rmSync(dir, { force: true, recursive: true });
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const { bytes, symbols } = await tcBuild();
  const out = resolve(root, "build");
  mkdirSync(out, { recursive: true });
  writeFileSync(resolve(out, "CMDR.COM"), bytes);
  writeFileSync(resolve(out, "cmdr.sym.json"), JSON.stringify(symbols, null, 1));
  const hex = (n) => n.toString(16).toUpperCase().padStart(4, "0") + "h";
  console.log(`build/CMDR.COM: ${bytes.length} bytes, workspace ${hex(symbols.IMAGEEND)} to ${hex(symbols.WSEND)}`);
}
