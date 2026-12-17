// Build TC.COM, the Tec Commander prototype, and TCEDIT.OVL, its editor
// overlay, with the pinned TAS. The overlay is assembled at TC's WsEnd. Both
// carry one build identity, from both images, and the overlay's header
// carries the checksum TC checks before entry. Writes build/tc/TC.COM,
// build/tc/TCEDIT.OVL and their symbols.
//
//   node tools/tc.mjs

import { createHash } from "node:crypto";
import { mkdirSync, writeFileSync } from "node:fs";
import { relative, resolve } from "node:path";
import { assembleProgram } from "./lib/assemble.mjs";
import { isMain } from "./lib/main.mjs";
import { tasAssembler } from "./lib/tas-rom.mjs";

const root = resolve(import.meta.dirname, "..");
const src = (name) => resolve(root, "programs/tc", name);

// The overlay header's offsets, as programs/tc/tcovl.inc has them.
const OHID = 4, OHORG = 6, OHLEN = 8, OHSUM = 10, OHSIZE = 12;

/** The overlay's checksum: add each byte from OHSIZE on, then rotate the word left. */
export function ovlSum(bytes) {
  let s = 0;
  for (const b of bytes.subarray(OHSIZE)) {
    s = (s + b) & 0xffff;
    s = ((s << 1) | (s >> 15)) & 0xffff;
  }
  return s;
}

const word = (b, at) => b[at] | (b[at + 1] << 8);
const put = (b, at, v) => ((b[at] = v & 0xff), (b[at + 1] = v >> 8));

/**
 * TC.COM's bytes and symbols, and the matching overlay's padded bytes and
 * symbols as `overlay`, built from SOURCE: tcedit.asm ships, tcedtst.asm adds
 * the test-only keys that return invalid results.
 */
export async function tcBuild(source = "tcedit.asm") {
  const tc = await assembleProgram(src("tc.asm"));
  const wsEnd = tc.symbols.WSEND;
  const run = await tasAssembler();
  const entry = relative(root, src(source));
  const { image, globals } = await run({ root, entry, origin: wsEnd, phase: "program", target: source.toUpperCase() });
  const symbols = Object.fromEntries([...globals].map(([name, symbol]) => [name, symbol.value]));
  const length = image.length;
  if (length !== symbols.END - wsEnd) throw new Error(`TCEDIT image ${length} bytes, END at ${symbols.END}`);
  const ovl = new Uint8Array(Math.ceil(length / 128) * 128);
  ovl.set(image);
  if (word(ovl, OHORG) !== wsEnd || word(ovl, OHLEN) !== length) throw new Error("TCEDIT header disagrees with its build");
  const id = createHash("sha256").update(tc.bytes).update(ovl).digest().readUInt16LE(0);
  const bytes = Uint8Array.from(tc.bytes);
  put(bytes, tc.symbols.BUILDID - 0x100, id);
  put(bytes, tc.symbols.BUILDLEN - 0x100, length);
  put(ovl, OHID, id);
  put(ovl, OHSUM, ovlSum(ovl));
  return { bytes, symbols: tc.symbols, overlay: { bytes: ovl, symbols, id } };
}

if (isMain(import.meta.url)) {
  const { bytes, symbols, overlay } = await tcBuild();
  const out = resolve(root, "build/tc");
  mkdirSync(out, { recursive: true });
  writeFileSync(resolve(out, "TC.COM"), bytes);
  writeFileSync(resolve(out, "TCEDIT.OVL"), overlay.bytes);
  writeFileSync(resolve(out, "tc.sym.json"), JSON.stringify(symbols, null, 1));
  writeFileSync(resolve(out, "tcedit.sym.json"), JSON.stringify(overlay.symbols, null, 1));
  const hex = (v) => v.toString(16).toUpperCase().padStart(4, "0") + "h";
  const ovEnd = symbols.WSEND + overlay.bytes.length;
  console.log(`build/tc/TC.COM: ${bytes.length} bytes, workspace ${hex(symbols.IMAGEEND)} to ${hex(symbols.WSEND)}`);
  console.log(`build/tc/TCEDIT.OVL: ${overlay.bytes.length} bytes (${overlay.bytes.length / 128} records), ${hex(symbols.WSEND)} to ${hex(ovEnd)}, identity ${hex(overlay.id)}, text from ${hex(ovEnd)} needs ${0x100} bytes`);
}
