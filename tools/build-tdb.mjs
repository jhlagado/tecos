// Build TDB.COM: the body assembled by TAS at 0200h and at 0300h, the bitmap
// of the bytes that differ, and the loader. A byte that differs by anything
// but 1 fails the build. TAS is dist/TAS.COM, run on the host by tools/tas.mjs;
// the loader's INCBIN lines are taken by its --incbin, which changes no byte.
// Then the COM must be the one build.json records: after a change to the
// source, node tools/build-tdb.mjs --record writes the new figures.

import { createHash } from "node:crypto";
import { cpSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { assemble } from "./tas.mjs";
import { symbols as dbgSymbols } from "./dbg-sym.mjs";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const RECORD = 128;

const svcArg = process.argv.indexOf("--service");
const service = svcArg >= 0;
const matrix = service || process.argv.includes("--lcd-matrix");
const lcd = matrix || process.argv.includes("--lcd-prototype");
const out = resolve(ROOT, service ? "build/tbg" : matrix ? "build/tdb-matrix" : lcd ? "build/tdb-lcd" : "build/tdb");

/** TAS's flat image of DIR's ROOT as OUT, cut at its end, and its globals by name. */
async function tas(dir, root, output, incbin = false) {
  const r = await assemble({ dir, root, out: output, incbin });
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

/** The TDB body assembled at 0200h plus HIGH pages: HIGH=0 for 0200h, 1 for 0300h, and the page of the loader's base for the check. */
async function body(high) {
  const stage = resolve(out, `body${high}`);
  rmSync(stage, { recursive: true, force: true });
  mkdirSync(stage, { recursive: true });
  for (const f of readdirSync(resolve(ROOT, "tdb/src")).filter((f) => f.endsWith(".asm") && f !== "loader.asm" && f !== "reloc.asm")) cpSync(resolve(ROOT, "tdb/src", f), resolve(stage, f));
  writeFileSync(resolve(stage, "bodyorg.asm"), `    ORG  $${((service ? 0x100 : 0x200) + high * 256).toString(16).toUpperCase().padStart(4, "0")}\nLCDPROT EQU ${Number(lcd)}\nLCDMATR EQU ${Number(matrix)}\nTBGSVC EQU ${Number(service)}\n`);
  return tas(stage, "tdb.asm", `B${high}.BIN`);
}

const need = (symbols, name) => {
  if (!symbols.has(name)) throw new Error(`no ${name} in the symbols`);
  return symbols.get(name);
};

export async function buildTdb() {
  mkdirSync(out, { recursive: true });
  const { bytes: b0, symbols: s0 } = await body(0);
  const { bytes: b1 } = await body(1);
  const varBase = need(s0, "VARBASE");
  const varEnd = need(s0, "VAREND");
  const bodyLen = varBase - 0x200;
  // The command line's buffer lies over the code that runs once.
  if (need(s0, "TDBONCE") - need(s0, "TDBBODY") < 64 + 3) throw new Error("the code before tdbOnce is shorter than the line buffer");
  const varLen = varEnd - varBase;
  if (b1.length !== b0.length) throw new Error("the two builds differ in length");
  const image = b0.subarray(0, bodyLen);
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
  const patches = [...s0].filter(([n]) => /^VPAT\d+$/.test(n)).map(([, v]) => v - 0x200).sort((a, b) => a - b);
  for (const o of patches) if (![0x30, 0x31, 0xf7].includes(image[o])) throw new Error(`vector byte at ${(o + 0x200).toString(16)} is ${image[o].toString(16)}`);
  const pt = Buffer.alloc(patches.length * 2);
  patches.forEach((o, i) => pt.writeUInt16LE(o, 2 * i));
  // The arena's size: the words at aPat1 (the cache's place, the size less
  // the cache) and aPat2 (the size), set by the loader.
  const a1 = need(s0, "APAT1") - 0x200;
  const a2 = need(s0, "APAT2") - 0x200;
  const cacheAt = image.readUInt16LE(a1);
  // The buffers at the arena's top, below the body, which the loader clears.
  const artop = need(s0, "ARTOP");
  if (image.readUInt16LE(a2) !== 4096) throw new Error("the arena's size is not at aPat2");
  // The relocation, checked: the body moved by the bitmap to the base the
  // loader chooses below B400h equals the body assembled at that base.
  const basePage = ((0xb400 - bodyLen - varLen) >> 8) & 0xff;
  const { bytes: bR } = await body(basePage - 2);
  for (let i = 0; i < bodyLen; i += 1) {
    const marked = (map[i >> 3] >> (7 - (i & 7))) & 1;
    if (((image[i] + (marked ? basePage - 2 : 0)) & 0xff) !== bR[i]) throw new Error(`relocation differs at ${(0x200 + i).toString(16)}`);
  }
  const stage = resolve(out, "loader");
  rmSync(stage, { recursive: true, force: true });
  mkdirSync(stage, { recursive: true });
  writeFileSync(resolve(stage, "patches.bin"), pt);
  writeFileSync(resolve(stage, "body.bin"), image);
  writeFileSync(resolve(stage, "bitmap.bin"), map);
  writeFileSync(resolve(stage, "sizes.asm"),
    `; Written by tools/build-tdb.mjs.\n\nBODYLEN EQU ${bodyLen}\nVARLEN EQU ${varLen}\nMAPLEN EQU ${map.length}\nARENA EQU 4096\nNPATCH EQU ${patches.length}\nAPAT1 EQU ${a1}\nAPAT2 EQU ${a2}\nCACHESZ EQU ${4096 - cacheAt}\nARTOP EQU ${artop}\n`);
  const loader = readFileSync(resolve(ROOT, "tdb/src/loader.asm"), "latin1") + "\n" + readFileSync(resolve(ROOT, "tdb/src/reloc.asm"), "latin1");
  writeFileSync(resolve(stage, "loader.asm"), loader);
  const { bytes: com } = await tas(stage, "loader.asm", "TDB.COM", true);
  return { patches: patches.length, bodyLen, varLen, resident: bodyLen + varLen, mapLen: map.length, relocs, comLen: com.length, com, symbols: s0 };
}

async function buildService(tecosPath) {
  if (!tecosPath) throw new Error("pass a TEC-OS checkout after --service");
  const { DHLEN, packSvc } = await import(pathToFileURL(resolve(tecosPath, "tools/lib/svc.mjs")));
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
  console.log(`TBG.SVC: ${file.length} bytes, ${image} resident`);
}

if (import.meta.url === `file://${process.argv[1]}`) {
  if (service) {
    await buildService(process.argv[svcArg + 1]);
    process.exit(0);
  }
  const r = await buildTdb();
  if (lcd) {
    console.log(`LCD prototype: ${r.com.length} bytes, ${r.resident} resident`);
    process.exit(0);
  }
  const path = resolve(ROOT, "build.json");
  const build = JSON.parse(readFileSync(path, "utf8"));
  const row = build.artifacts["TDB.COM"];
  const sha256 = createHash("sha256").update(r.com).digest("hex");
  if (process.argv.includes("--record")) {
    Object.assign(row, { bytes: r.com.length, sha256, resident: r.resident });
    writeFileSync(path, `${JSON.stringify(build, null, 2)}\n`);
  }
  const { com, symbols, ...figures } = r;
  console.log(JSON.stringify(figures, null, 1));
  if (r.com.length !== row.bytes || sha256 !== row.sha256 || r.resident !== row.resident) {
    console.error(`TDB.COM: ${r.com.length} bytes, ${sha256}, resident ${r.resident}; build.json has ${row.bytes}, ${row.sha256}, ${row.resident}`);
    process.exit(1);
  }
  // stdout is the figures alone, as JSON, for the tools that read them.
  console.error(`TDB.COM ${row.bytes} bytes, as build.json records`);
}
