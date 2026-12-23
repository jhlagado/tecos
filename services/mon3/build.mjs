import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = fileURLToPath(new URL(".", import.meta.url));
if (!process.env.TECOS_SRC) throw new Error("Set TECOS_SRC to the Tecos checkout");
const tecos = resolve(process.env.TECOS_SRC);
const { assembleProgram } = await import(pathToFileURL(join(tecos, "tools/lib/assemble.mjs")));
const { makeSvc } = await import(pathToFileURL(join(tecos, "tools/lib/svc.mjs")));
const abi = join(tecos, "src/abi.inc");
if (!/^TN_LSTR\s+EQU\b/m.test(readFileSync(abi, "utf8"))) {
  throw new Error("Build MON3 with the Tecos ABI 6.1-or-later declarations");
}
const tecosBuild = join(tecos, "build");
mkdirSync(tecosBuild, { recursive: true });
const work = mkdtempSync(join(tecosBuild, "mon3-"));
const source = join(work, "src");
const dist = join(root, "dist");

try {
  mkdirSync(source);
  mkdirSync(dist, { recursive: true });
  for (const name of readdirSync(join(root, "src"))) {
    copyFileSync(join(root, "src", name), join(source, name));
  }
  copyFileSync(abi, join(source, "abi.inc"));

  const result = await makeSvc(join(source, "mon3.asm"), { work });
  const runner = await assembleProgram(join(source, "mrun.asm"));
  writeFileSync(join(dist, "MON3.SVC"), result.file);
  writeFileSync(join(dist, "MRUN.COM"), runner.bytes);
} finally {
  rmSync(work, { recursive: true, force: true });
}
