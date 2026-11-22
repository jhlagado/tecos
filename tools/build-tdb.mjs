// Build TBG.SVC, the TEC-OS debugger service. TAS assembles the body at 0100h
// and at 0200h. Every byte that differs by one is a relocation fixup, and any
// other difference fails the build. TAS is dist/TAS.COM, run on the host by
// tools/tas.mjs. TEC-OS's tools/lib/svc.mjs packs the image, so the build needs
// a TEC-OS checkout: node tools/build-tdb.mjs --service ../tec-os

import { cpSync, mkdirSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { assemble } from "./tas.mjs";
import { symbols as dbgSymbols } from "./dbg-sym.mjs";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const RECORD = 128;
const out = resolve(ROOT, "build/tbg");

/** TAS's flat image of DIR's ROOT as OUTPUT, cut at its end, and its globals by name. */
async function tas(dir, root, output) {
  const r = await assemble({ dir, root, out: output });
  if (r.code === 0xff00 || !r.bytes || !r.dbg) throw new Error(`TAS failed on ${root}: ${r.console.trim()}`);
  const head = r.dbg.subarray(r.dbg.length - RECORD);
  const origin = head[6] | (head[7] << 8);
  const end = (head[8] | (head[9] << 8)) || 0x10000;
  const bytes = Buffer.from(r.bytes.subarray(0, end - origin));
  if (bytes.length !== end - origin) throw new Error(`${output}: ${bytes.length} bytes, the debug file has ${end - origin}`);
  writeFileSync(resolve(out, output), bytes);
  writeFileSync(resolve(out, output.replace(/\.[^.]*$/, ".TBG")), r.dbg);
  return { bytes, symbols: new Map(dbgSymbols(r.dbg)) };
}

/** The body assembled at 0100h plus HIGH pages. */
async function body(high) {
  const stage = resolve(out, `body${high}`);
  rmSync(stage, { recursive: true, force: true });
  mkdirSync(stage, { recursive: true });
  for (const f of readdirSync(resolve(ROOT, "tdb/src")).filter((f) => f.endsWith(".asm"))) cpSync(resolve(ROOT, "tdb/src", f), resolve(stage, f));
  writeFileSync(resolve(stage, "bodyorg.asm"), `    ORG  $${(0x100 + high * 256).toString(16).toUpperCase().padStart(4, "0")}\n`);
  return tas(stage, "tdb.asm", `B${high}.BIN`);
}

/** Build TBG.SVC against the TEC-OS checkout at TECOSPATH and return the file and its resident size. */
export async function buildService(tecosPath) {
  if (!tecosPath) throw new Error("pass a TEC-OS checkout after --service");
  const { DHLEN, packSvc } = await import(pathToFileURL(resolve(tecosPath, "tools/lib/svc.mjs")));
  mkdirSync(out, { recursive: true });
  const { bytes: first, symbols } = await body(0);
  const { bytes: next } = await body(1);
  if (first.length !== next.length) throw new Error("service images differ in length");
  const pageZero = Uint8Array.from(first);
  const fixups = [];
  for (let i = DHLEN; i < first.length; i += 1) {
    const delta = (next[i] - first[i]) & 255;
    if (!delta) continue;
    if (delta !== 1) throw new Error(`invalid relocation at image offset ${i}`);
    pageZero[i] -= 1;
    fixups.push(i - DHLEN);
  }
  const { file, image } = packSvc(pageZero, Object.fromEntries(symbols), fixups);
  writeFileSync(resolve(out, "TBG.SVC"), file);
  return { file, image };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const at = process.argv.indexOf("--service");
  const { file, image } = await buildService(at >= 0 ? process.argv[at + 1] : undefined);
  console.log(`TBG.SVC: ${file.length} bytes, ${image} resident`);
}
