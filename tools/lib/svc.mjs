// .SVC files. The source is assembled by TAS at 0100h and at 0200h, as a PRL
// is; the bytes that differ by exactly 1 are the fixups. The file is the image
// made for page 0, its header included, then the dependencies (least version,
// then an 8-byte name), then the relocation data.

import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { basename, dirname, relative, resolve } from "node:path";
import { DHLEN, FORMAT, hasExecRecord } from "./svc-format.mjs";
import { ORG_LINE, assembleAt, onDisk } from "./prl.mjs";

export { DHLEN, FORMAT, hasExecRecord, onDisk };
// $C000 and 0C000h. A decimal or binary form of an address isn't caught.
const ROM_ADDRESS = /\$[C-Fc-f][0-9A-Fa-f]{3}\b|\b0[C-Fc-f][0-9A-Fa-f]{3}[Hh]\b/;

/** Refuse a source naming a ROM address; only abi.inc may. */
export function checkInterfaces(text, name) {
  const code = text.split("\n").map((l) => l.replace(/;.*$/, "")).join("\n");
  const hit = ROM_ADDRESS.exec(code);
  if (hit) throw new Error(`${name} names the ROM address ${hit[0]}: only abi.inc's names may be used`);
}

export const encoders = {
  bitmap(fixups, n) {
    const b = new Uint8Array(Math.ceil(n / 8));
    for (const f of fixups) b[f >> 3] |= 0x80 >> (f & 7);
    return b;
  },
  offsets(fixups) {
    return Uint8Array.from(fixups.flatMap((f) => [f & 0xff, f >> 8]));
  },
  // The gap from each fixup to the next, the first from the byte before the
  // image; 255 is a gap and no fixup.
  delta(fixups) {
    const out = [];
    let at = -1;
    for (const f of fixups) {
      let gap = f - at;
      for (; gap >= 255; gap -= 255) out.push(255);
      out.push(gap);
      at = f;
    }
    return Uint8Array.from(out);
  },
};


/** %IF expression ... %ENDIF, nested, resolved from defs. */
function conditions(text, defs) {
  const on = [true];
  const out = [];
  for (const line of text.split("\n")) {
    const m = /^%IF\s+(.*)$/.exec(line);
    if (m) on.push(on.at(-1) && Boolean(new Function(...Object.keys(defs), `return ${m[1]}`)(...Object.values(defs))));
    else if (/^%ENDIF/.test(line)) on.pop();
    else if (on.at(-1)) out.push(line);
  }
  return out.join("\n");
}

/** Fixups of the two assemblies, as offsets from `skip`. */
export function fixupsOf(at0, at1, skip, name) {
  const fixups = [];
  for (let i = 0; i < at0.length; i += 1) {
    if (at0[i] === at1[i]) continue;
    if (((at0[i] + 1) & 0xff) !== at1[i]) throw new Error(`${name}: byte ${i} is not relocatable`);
    if (i < skip) throw new Error(`${name}: byte ${i} in the header is relocatable`);
    fixups.push(i - skip);
  }
  return fixups;
}

/** An %INCLUDE line below a source's ORG, whose file is copied in. */
const BELOW = /^%INCLUDE\s+"([^"]+)"\s*$/gm;

/** The files SOURCE includes below its ORG, and those they include: paths. */
export function includedFiles(source) {
  const out = [];
  const visit = (file, text) => {
    for (const [, p] of text.matchAll(BELOW)) {
      const path = onDisk(dirname(file), p);
      out.push(path);
      visit(path, readFileSync(path, "utf8"));
    }
  };
  const text = readFileSync(source, "utf8");
  visit(source, text.slice(Math.max(0, text.search(ORG_LINE))));
  return out;
}

/**
 * The .SVC for SOURCE. defs: %IF names, EQUs and strings for the source; deps:
 * [{ name, version }]; raw: EQUs naming ROM addresses, for variants that break
 * the interface rule on purpose; reloc: an encoder's name; relocatedEntry: let
 * an execution record's entry carry a fixup, for the test of the ROM's refusal.
 */
export async function makeSvc(source, { defs = {}, deps = [], raw = {}, work, reloc = "delta", relocatedEntry = false }) {
  let text = readFileSync(source, "utf8");
  // Distribution TAS sees plain SHELL source. Activate development lines
  // before checking interfaces and expanding their includes.
  if (defs.V_LIVE !== undefined && basename(source).toLowerCase() === "shell.asm") text = text.replace(/^;LIVE /gm, "");
  checkInterfaces(text, basename(source));
  mkdirSync(work, { recursive: true });
  const equ = [...Object.entries(defs), ...Object.entries(raw)].filter(([k, v]) => k.length <= 8 && !k.startsWith("V_") && typeof v === "number");
  const prelude = equ.map(([k, v]) => `${k.padEnd(8)}EQU     ${v}\n`).join("");
  const tag = createHash("sha256").update(JSON.stringify(defs)).digest("hex").slice(0, 12);
  // The copy keeps the source's own name, which TAS takes as a CP/M name.
  const copyDir = resolve(work, `${basename(source, ".asm")}-${tag}`);
  const copy = resolve(copyDir, basename(source));
  // The %IF and string definitions are applied here: TAS takes none from its
  // command line.
  let body = conditions(text, defs);
  for (const [k, v] of Object.entries(defs)) if (typeof v === "string") body = body.replaceAll(k, v);
  // A file included above the ORG, such as abi.inc, stays an %INCLUDE with
  // its path moved; one below it, such as the font placed last, is copied in.
  const org = body.search(ORG_LINE);
  // An included file may include others; each is held to the interface rule
  // and takes the same %IF and string definitions as the source.
  const inside = (p, dir) => {
    const path = onDisk(dir, p);
    const t = readFileSync(path, "utf8");
    checkInterfaces(t, basename(path));
    let b = conditions(t, defs);
    for (const [k, v] of Object.entries(defs)) if (typeof v === "string") b = b.replaceAll(k, v);
    return b.replace(BELOW, (_, q) => inside(q, dirname(path)));
  };
  body = body.slice(0, org).replace(/^(%INCLUDE\s+")([^"]+)"/gm, (_, head, p) => `${head}${relative(copyDir, onDisk(dirname(source), p))}"`) + prelude + body.slice(org).replace(BELOW, (_, p) => inside(p, dirname(source)));
  mkdirSync(copyDir, { recursive: true });
  writeFileSync(copy, body);
  const { bytes: at1, symbols } = await assembleAt(copy, 0x100, work);
  const { bytes: at2 } = await assembleAt(copy, 0x200, work);
  if (symbols.INIT === undefined || symbols.REMOVE === undefined) throw new Error(`${source}: INIT and REMOVE required`);
  if (symbols.OVBASE !== undefined) return packShell(at1, at2, symbols, basename(source), { deps, reloc, relocatedEntry });
  if (at1.length !== at2.length) throw new Error(`${source}: the two assemblies differ in length`);
  const fixups = fixupsOf(at1, at2, DHLEN, basename(source));
  // The image for page 0: each fixup's byte one less than at 0100h.
  const at0 = Uint8Array.from(at1);
  for (const f of fixups) at0[f + DHLEN] -= 1;
  return packSvc(at0, symbols, fixups, { deps, reloc, relocatedEntry });
}

/** The offset in the image of an execution record's entry word: "EX", version 1, a state byte, then the word. */
export const EXENTRY = 4;

export function packSvc(at0, symbols, fixups, { deps = [], reloc = "delta", relocatedEntry = false } = {}) {
  if (!relocatedEntry && hasExecRecord(at0) && (fixups.includes(EXENTRY) || fixups.includes(EXENTRY + 1))) {
    throw new Error("the execution record's entry is relocated: write it as an offset from the header");
  }
  let previous = -1;
  for (const offset of fixups) {
    if (!Number.isInteger(offset) || offset <= previous || offset >= at0.length - DHLEN) {
      throw new Error("relocation offset outside the service body or unordered");
    }
    previous = offset;
  }
  const data = encoders[reloc](fixups, at0.length - DHLEN);
  for (const d of deps) if (d.name.length > 8) throw new Error(`${d.name}: a dependency's name is at most 8 bytes`);
  const list = Uint8Array.from(deps.flatMap((d) => [d.version, ...Buffer.from(d.name.padEnd(8), "latin1")]));
  const file = new Uint8Array(at0.length + list.length + data.length);
  file.set(at0);
  file.set(list, at0.length);
  file.set(data, at0.length + list.length);
  file[1] = FORMAT;
  file[2] = deps.length;
  const put = (at, v) => {
    file[at] = v & 0xff;
    file[at + 1] = v >> 8;
  };
  put(4, symbols.REMOVE - 0x100);
  put(6, at0.length);
  put(10, data.length);
  put(15, symbols.INIT - 0x100);
  const offsets = Object.fromEntries(Object.entries(symbols).map(([k, v]) => [k, v - 0x100]));
  return { file, symbols: offsets, image: at0.length, fixups, data };
}

/**
 * A service with an overlay, as SHELL.SVC: the source's second ORG, at
 * OVBASE, starts code assembled for that fixed address in the TPA and ended
 * by OVEND. AT1 and AT2 are the flat images at 0100h and 0200h and SYMBOLS
 * the first's. The resident part, to IMGEND, is packed as any service. The
 * overlay goes at the back of the file, from record OVREC: its bytes, the
 * resident references in it marked by a list after them, a gap of 1 to 254
 * from the byte before OVBASE or from the last marked, 255 moving on 254,
 * 0 ending it. Each marked byte, the high byte of a resident address, is
 * one less than at 0100h, so the shell adds its page. Its first three bytes
 * take the stamp and the records; the resident's OVREC and OVSTMP the
 * record and the same stamp.
 */
export function packShell(at1, at2, symbols, name, opts = {}) {
  const base = symbols.OVBASE, imgEnd = symbols.IMGEND - 0x100, ovEnd = symbols.OVEND;
  if (symbols.OVEND === undefined || symbols.OVREC === undefined || symbols.OVSTMP === undefined || symbols.OVHDR !== base) {
    throw new Error(`${name}: an overlay needs OVHDR at OVBASE, OVEND, OVREC and OVSTMP`);
  }
  const res1 = at1.subarray(0, imgEnd), res2 = at2.subarray(0, imgEnd);
  const ov1 = at1.subarray(base - 0x100, ovEnd - 0x100), ov2 = at2.subarray(base - 0x200, ovEnd - 0x200);
  if (at1.length !== ovEnd - 0x100 || at2.length !== ovEnd - 0x200) throw new Error(`${name}: bytes after OVEND`);
  if (at1.subarray(imgEnd, base - 0x100).some((b) => b !== 0)) throw new Error(`${name}: bytes between IMGEND and OVBASE`);
  const fixups = fixupsOf(res1, res2, DHLEN, name);
  // The resident part never calls or jumps to an overlay label: the overlay
  // is there only while one of its commands runs.
  const ovLabels = new Map(Object.entries(symbols).filter(([, v]) => v > base + 2 && v < ovEnd).map(([k, v]) => [v, k]));
  const branch = new Set([0xc3, 0xcd, 0xc2, 0xca, 0xd2, 0xda, 0xe2, 0xea, 0xf2, 0xfa, 0xc4, 0xcc, 0xd4, 0xdc, 0xe4, 0xec, 0xf4, 0xfc]);
  for (let i = DHLEN; i + 2 < res1.length; i += 1) {
    const to = res1[i + 1] | res1[i + 2] << 8;
    // A fixed overlay target is identical at both resident origins. A
    // relocated operand containing an opcode byte is not such a branch.
    const fixed = res1[i] === res2[i] && res1[i + 1] === res2[i + 1] && res1[i + 2] === res2[i + 2];
    if (branch.has(res1[i]) && fixed && ovLabels.has(to)) throw new Error(`${name}: the resident part branches to the overlay's ${ovLabels.get(to)} at ${(i + 0x100).toString(16)}h`);
  }
  const at0 = Uint8Array.from(res1);
  for (const f of fixups) at0[f + DHLEN] -= 1;
  const marks = fixupsOf(ov1, ov2, 3, `${name} overlay`).map((f) => f + 3);
  const ov0 = Uint8Array.from(ov1);
  for (const f of marks) ov0[f] -= 1;
  const list = [];
  let at = -1;
  for (const f of marks) {
    let gap = f - at;
    for (; gap > 254; gap -= 254) list.push(255);
    list.push(gap);
    at = f;
  }
  list.push(0);
  const block = new Uint8Array(ov0.length + list.length);
  block.set(ov0);
  block.set(list, ov0.length);
  const records = Math.ceil(block.length / 128);
  if (records > 255) throw new Error(`${name}: the overlay is over 255 records`);
  let stamp = createHash("sha256").update(block.subarray(3)).digest().readUInt16LE(0) || 1;
  block[0] = stamp & 0xff;
  block[1] = stamp >> 8;
  block[2] = records;
  const first = packSvc(at0, symbols, fixups, opts);
  const record = Math.ceil(first.file.length / 128);
  const put = (img, at, v) => {
    img[at] = v & 0xff;
    img[at + 1] = v >> 8;
  };
  put(at0, symbols.OVREC - 0x100, record);
  put(at0, symbols.OVSTMP - 0x100, stamp);
  const packed = packSvc(at0, symbols, fixups, opts);
  const file = new Uint8Array(record * 128 + block.length);
  file.set(packed.file);
  file.set(block, record * 128);
  return { ...packed, file, overlay: { base, bytes: ov0.length, list: list.length, record, records, stamp, marks } };
}
