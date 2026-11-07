// Build TDB.COM: the body assembled at 0200h and at 0300h with desktop
// Atom at the commit build.json pins (tools/prepare-atom.sh), the bitmap of
// the bytes that differ, and the loader. A byte that differs by anything
// but 1 fails the build.

import { execFileSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");

const out = resolve(ROOT, "build/tdb");
const sym = (text, name) => {
  const m = text.match(new RegExp(`^([0-9A-F]{4}) ${name}$`, "m"));
  if (!m) throw new Error(`no ${name} in the symbols`);
  return parseInt(m[1], 16);
};

export function buildTdb() {
  for (const high of [0, 1]) execFileSync(resolve(ROOT, "tools/tdb-asm.sh"), [String(high)], { stdio: "pipe" });
  const b0 = readFileSync(resolve(out, "b0.bin"));
  const b1 = readFileSync(resolve(out, "b1.bin"));
  const s0 = readFileSync(resolve(out, "b0.sym"), "latin1");
  const varBase = sym(s0, "VARBASE");
  const varEnd = sym(s0, "VAREND");
  const bodyLen = varBase - 0x200;
  // The command line's buffer lies over the code that runs once.
  if (sym(s0, "TDBONCE") - sym(s0, "TDBBODY") < 64 + 3) throw new Error("the code before tdbOnce is shorter than the line buffer");
  const varLen = varEnd - varBase;
  if (b1.length !== b0.length) throw new Error("the two builds differ in length");
  const body = b0.subarray(0, bodyLen);
  const map = Buffer.alloc(Math.ceil(bodyLen / 8));
  let relocs = 0;
  for (let i = 0; i < bodyLen; i += 1) {
    const d = (b1[i] - b0[i]) & 0xff;
    if (d === 0) continue;
    if (d !== 1) throw new Error(`byte ${(0x200 + i).toString(16)} differs by ${d}`);
    map[i >> 3] |= 0x80 >> (i & 7);
    relocs += 1;
  }
  for (let i = bodyLen; i < b0.length; i += 1) if (b0[i] || b1[i]) throw new Error("the variables hold bytes");
  // The vector's bytes: 30h, 31h or the RST's F7h at each vPat label; the
  // loader adds the chosen vector less 30h to each.
  const patches = [...s0.matchAll(/^([0-9A-F]{4}) VPAT\d+$/gm)].map((m) => parseInt(m[1], 16) - 0x200);
  for (const o of patches) if (![0x30, 0x31, 0xf7].includes(body[o])) throw new Error(`vector byte at ${(o + 0x200).toString(16)} is ${body[o].toString(16)}`);
  const pt = Buffer.alloc(patches.length * 2);
  patches.forEach((o, i) => pt.writeUInt16LE(o, 2 * i));
  writeFileSync(resolve(out, "patches.bin"), pt);
  // The arena's size: the words at aPat1 (the cache's place, the size less
  // the cache) and aPat2 (the size), set by the loader.
  const a1 = sym(s0, "APAT1") - 0x200;
  const a2 = sym(s0, "APAT2") - 0x200;
  const cacheAt = body.readUInt16LE(a1);
  // The buffers at the arena's top, below the body, which the loader clears.
  const artop = parseInt(/^ARTOP\s+=([0-9A-F]{4}) /m.exec(readFileSync(resolve(out, "b0.lst"), "latin1"))[1], 16);
  if (body.readUInt16LE(a2) !== 4096) throw new Error("the arena's size is not at aPat2");
  // The relocation, checked: the body moved by the bitmap to the base the
  // loader chooses below B400h equals the body assembled at that base.
  const basePage = ((0xb400 - bodyLen - varLen) >> 8) & 0xff;
  execFileSync(resolve(ROOT, "tools/tdb-asm.sh"), [String(basePage - 2)], { stdio: "pipe" });
  const bR = readFileSync(resolve(out, `b${basePage - 2}.bin`));
  for (let i = 0; i < bodyLen; i += 1) {
    const marked = (map[i >> 3] >> (7 - (i & 7))) & 1;
    if (((body[i] + (marked ? basePage - 2 : 0)) & 0xff) !== bR[i]) throw new Error(`relocation differs at ${(0x200 + i).toString(16)}`);
  }
  writeFileSync(resolve(out, "body.bin"), body);
  writeFileSync(resolve(out, "bitmap.bin"), map);
  writeFileSync(resolve(out, "sizes.asm"),
    `; Written by tools/build-tdb.mjs.\n\nBODYLEN EQU ${bodyLen}\nVARLEN EQU ${varLen}\nMAPLEN EQU ${map.length}\nARENA EQU 4096\nNPATCH EQU ${patches.length}\nAPAT1 EQU ${a1}\nAPAT2 EQU ${a2}\nCACHESZ EQU ${4096 - cacheAt}\nARTOP EQU ${artop}\n`);
  const loader = readFileSync(resolve(ROOT, "tdb/src/loader.asm"), "latin1") + "\n" + readFileSync(resolve(ROOT, "tdb/src/reloc.asm"), "latin1");
  writeFileSync(resolve(out, "loader.asm"), loader);
  execFileSync(process.execPath, [resolve(ROOT, "build/atom-pinned/bin/atom.mjs"), "loader.asm", "TDB.BIN", "loader.lst"], { cwd: out, stdio: "pipe" });
  const com = readFileSync(resolve(out, "TDB.BIN"));
  writeFileSync(resolve(out, "TDB.COM"), com);
  return { patches: patches.length, bodyLen, varLen, resident: bodyLen + varLen, mapLen: map.length, relocs, comLen: com.length, symbols: s0 };
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const r = buildTdb();
  delete r.symbols;
  console.log(JSON.stringify(r, null, 1));
}
