#!/usr/bin/env node
// TAS.COM on the host: the Z80 core with a plain CP/M 2.2 BDOS served from the
// files of one folder, so that a source builds on the host.
//
//   node tools/tas.mjs DIR ROOT [OUT] [--com TAS.COM] [--to DIR] [--incbin]
//
// DIR holds the sources, ROOT is the root file in it, OUT the output's name
// (ROOT's stem and .COM by default). The outputs and the debug file go to --to,
// DIR by default. TAS.COM is dist/TAS.COM unless --com names another. A name
// that isn't 8.3 is given a CP/M name for the run, as T7's edit83 row does
// (editor-buffer.asm to BUFFER.ASM), and every %INCLUDE of it follows. TAS
// refuses INCBIN by design: --incbin expands each into DB lines first, a host
// extension that changes no byte. The host removes CP/M record padding and
// keeps the relocation list at the end of a service. Exit 1 if TAS
// fails, as FF00h says.
//
// As a module: assemble({ dir, root, out, com, incbin }) gives { bytes, dbg,
// console, code, names, seconds, tstates }.

import { readFileSync, readdirSync, statSync, writeFileSync, mkdirSync } from "node:fs";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const CORE = resolve(ROOT, "node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js");
const BDOS = 0xb806;
const RECORD = 128;
const LIMIT = 4_000_000_000;

const fcbName = (mem, at) => {
  const text = (from, n) => String.fromCharCode(...mem.subarray(from, from + n).map((c) => c & 0x7f)).trimEnd();
  const type = text(at + 9, 3);
  return type ? `${text(at + 1, 8)}.${type}` : text(at + 1, 8);
};

const setFcb = (mem, at, name) => {
  const [base, type] = (name ?? "").split(".");
  mem[at] = 0;
  for (let i = 0; i < 8; i += 1) mem[at + 1 + i] = base.charCodeAt(i) || 32;
  for (let i = 0; i < 3; i += 1) mem[at + 9 + i] = (type ?? "").charCodeAt(i) || 32;
};

const padded = (bytes) => {
  const out = new Uint8Array(Math.ceil(bytes.length / RECORD) * RECORD).fill(0x1a);
  out.set(bytes);
  return out;
};

/** CP/M names for a folder's files: 8.3 kept, others mapped, collisions numbered. */
export function cpmNames(names) {
  const map = new Map(), used = new Set(), hostNames = new Set();
  const fits = (n) => /^[A-Z0-9$_-]{1,8}(\.[A-Z0-9$_-]{1,3})?$/i.test(n);
  // Includes match without regard to case. Reserve every existing 8.3 name
  // before assigning aliases, including names that sort after a long name.
  for (const n of names) {
    const folded = n.toUpperCase();
    if (hostNames.has(folded)) throw new Error(`ambiguous CP/M source name: ${n}`);
    hostNames.add(folded);
    if (fits(n)) used.add(folded);
  }
  for (const n of [...names].sort()) {
    let want = n.toUpperCase();
    if (!fits(n)) {
      const dot = n.lastIndexOf(".");
      const type = (dot > 0 ? n.slice(dot + 1) : "").slice(0, 3).toUpperCase();
      const stem = (dot > 0 ? n.slice(0, dot) : n).replace(/^editor-/, "").replace(/[^A-Za-z0-9]/g, "").toUpperCase();
      want = `${stem.slice(0, 8)}${type ? `.${type}` : ""}`;
      for (let k = 1; used.has(want); k += 1) want = `${stem.slice(0, 8 - String(k).length)}${k}${type ? `.${type}` : ""}`;
    }
    used.add(want);
    map.set(n, want);
  }
  return map;
}

/** A source's text with its %INCLUDE names mapped and, with incbin, INCBIN as DB lines. */
function rewrite(text, map, dir, incbin) {
  const lower = new Map([...map].map(([k, v]) => [k.toLowerCase(), v]));
  let out = text.replace(/^(\s*%INCLUDE\s+")([^"]+)(")/gim, (all, a, n, b) => (lower.has(n.toLowerCase()) ? `${a}${lower.get(n.toLowerCase())}${b}` : all));
  if (incbin) {
    out = out.replace(/^([^;\n]*?)\bINCBIN\s+"([^"]+)"\s*(?:,\s*[^;\r\n]*)?([^\r\n]*)$/gim, (all, head, n) => {
      const bytes = readFileSync(join(dir, n));
      const lines = [];
      for (let i = 0; i < bytes.length; i += 16) lines.push(`\tDB\t${[...bytes.subarray(i, i + 16)].join(",")}`);
      return `${head.replace(/\s+$/, "")}\n${lines.join("\n")}`;
    });
  }
  return out;
}

export async function assemble({ dir, root, out, com = resolve(ROOT, "dist/TAS.COM"), incbin = false,
  initialFiles = {}, readOnly = [], failWrite = () => false, failRead = () => false }) {
  const { createZ80Runtime } = await import(pathToFileURL(CORE).href);
  const names = readdirSync(dir).filter((n) => statSync(join(dir, n)).isFile() && /\.(asm|inc|bin)$/i.test(n));
  const map = cpmNames(names);
  const files = new Map();
  for (const n of names) {
    const raw = readFileSync(join(dir, n));
    files.set(map.get(n), /\.bin$/i.test(n) ? new Uint8Array(raw) : new Uint8Array(Buffer.from(rewrite(raw.toString("latin1"), map, dir, incbin), "latin1")));
  }
  for (const [name, bytes] of Object.entries(initialFiles)) files.set(name.toUpperCase(), new Uint8Array(bytes));
  const protectedFiles = new Set(readOnly.map(n => n.toUpperCase()));
  const rootName = map.get(names.find((n) => n.toLowerCase() === root.toLowerCase()));
  if (!rootName) throw new Error(`${root} is not in ${dir}`);
  const stem = rootName.replace(/\.ASM$/i, "");
  const output = (out ?? `${stem}.COM`).toUpperCase();
  const io = { read: () => 0xff, write: () => {}, tick: () => {} };
  const rt = createZ80Runtime({ memory: new Uint8Array(0x10000), startAddress: 0x100 }, 0x100, io, {});
  const mem = rt.hardware.memory, cpu = rt.cpu;
  mem.set(readFileSync(com), 0x100);
  mem[5] = 0xc3; mem[6] = BDOS & 0xff; mem[7] = BDOS >> 8;
  setFcb(mem, 0x5c, stem);
  setFcb(mem, 0x6c, output);
  const tail = ` ${stem} ${output}`;
  mem[0x80] = tail.length;
  mem.set(Buffer.from(tail, "latin1"), 0x81);
  const place = new Map();
  let dma = 0x80, text = "", code = 0, tstates = 0;
  const record = (at) => (mem[at + 33] | (mem[at + 34] << 8)) * RECORD;
  const put = (name, offset) => {
    let file = files.get(name) ?? new Uint8Array(0);
    if (file.length < offset + RECORD) { const longer = new Uint8Array(offset + RECORD); longer.set(file); file = longer; }
    file.set(mem.subarray(dma, dma + RECORD), offset);
    files.set(name, file);
  };
  const t0 = process.hrtime.bigint();
  for (;;) {
    const pc = cpu.pc & 0xffff;
    if (pc === 0) break;
    if (pc !== BDOS) {
      const r = rt.step();
      tstates += r?.cycles ?? 0;
      if (tstates > LIMIT) throw new Error(`TAS ran past ${LIMIT} T-states`);
      continue;
    }
    const at = (cpu.d << 8) | cpu.e;
    const name = fcbName(mem, at);
    let result = 0;
    switch (cpu.c) {
      case 6: // TAS only uses direct console output, never input.
      case 2: text += String.fromCharCode(cpu.e); break;
      case 9: { let p = at; while (mem[p] !== 36) text += String.fromCharCode(mem[p++]); break; }
      case 12: result = 0x22; break;
      case 15:
        if (files.has(name)) {
          place.set(name, 0);
          if (protectedFiles.has(name)) mem[at + 9] |= 0x80;
        } else result = 255;
        break;
      case 16: break;
      case 19: files.delete(name); break;
      case 20: {
        const file = padded(files.get(name) ?? new Uint8Array(0));
        const offset = place.get(name) ?? 0;
        if (failRead({ name, offset }) || offset + RECORD > file.length) result = 1;
        else { mem.set(file.subarray(offset, offset + RECORD), dma); place.set(name, offset + RECORD); }
        break;
      }
      case 21:
        if (failWrite({ name, offset: (files.get(name) ?? []).length })) result = 1;
        else put(name, (files.get(name) ?? []).length);
        break;
      case 22: files.set(name, new Uint8Array(0)); break;
      case 23: { const bytes = files.get(name); files.delete(name); files.set(fcbName(mem, at + 16), bytes); break; }
      case 25: result = 0; break;
      case 26: dma = at; break;
      case 33: {
        const file = padded(files.get(name) ?? new Uint8Array(0));
        const offset = record(at);
        place.set(name, offset);
        if (failRead({ name, offset }) || offset + RECORD > file.length) result = 1;
        else mem.set(file.subarray(offset, offset + RECORD), dma);
        break;
      }
      case 34:
        if (failWrite({ name, offset: record(at) })) result = 1;
        else put(name, record(at));
        break;
      case 108: if (at !== 0xffff) code = at; break;
      default: throw new Error(`BDOS call ${cpu.c}`);
    }
    cpu.a = result; cpu.l = result; cpu.h = 0;
    cpu.pc = mem[cpu.sp] | (mem[cpu.sp + 1] << 8);
    cpu.sp = (cpu.sp + 2) & 0xffff;
  }
  const seconds = Number(process.hrtime.bigint() - t0) / 1e9;
  const dbg = files.get(`${stem}.TBG`) ?? null;
  let bytes = files.get(output) ?? null;
  // CP/M keeps whole records. A flat image occupies the interval in the
  // debug header. TAS records that interval before appending SVC relocations.
  if (bytes && output.endsWith(".HEX")) {
    const sub = bytes.indexOf(0x1a);
    if (sub >= 0) bytes = bytes.subarray(0, sub);
  } else if (bytes?.length && dbg && dbg.length >= RECORD) {
    const head = dbg.subarray(dbg.length - RECORD);
    const origin = head[6] | (head[7] << 8);
    const end = (head[8] | (head[9] << 8)) || 0x10000;
    const relocations = output.endsWith(".SVC") ? bytes[10] | (bytes[11] << 8) : 0;
    const length = end - origin + relocations;
    if (String.fromCharCode(...head.subarray(0, 4)) === "TDBG" && length >= 0 && length <= bytes.length) {
      bytes = bytes.subarray(0, length);
    }
  }
  return { bytes, dbg, output, console: text, code, names: map, files, seconds, tstates };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const argv = process.argv.slice(2);
  const opt = (k) => { const i = argv.indexOf(k); if (i < 0) return null; const v = argv[i + 1]; argv.splice(i, 2); return v; };
  const flag = (k) => { const i = argv.indexOf(k); if (i < 0) return false; argv.splice(i, 1); return true; };
  const com = opt("--com"), to = opt("--to"), incbin = flag("--incbin");
  const [dir, root, out] = argv;
  if (!dir || !root) { console.error("usage: node tools/tas.mjs DIR ROOT [OUT] [--com TAS.COM] [--to DIR] [--incbin]"); process.exit(64); }
  const r = await assemble({ dir: resolve(dir), root, out, ...(com ? { com: resolve(com) } : {}), incbin });
  process.stdout.write(r.console.replace(/\r/g, ""));
  const dest = resolve(to ?? dir);
  mkdirSync(dest, { recursive: true });
  if (r.bytes) writeFileSync(join(dest, r.output), r.bytes);
  if (r.dbg) writeFileSync(join(dest, basename(r.output).replace(/\.[^.]*$/, ".TBG")), r.dbg);
  console.error(`tas.mjs: ${r.output}, ${r.bytes?.length ?? 0} bytes, ${(r.tstates / 1e6).toFixed(1)} million T-states, ${r.seconds.toFixed(2)} s`);
  process.exit(r.code === 0xff00 || !r.bytes ? 1 : 0);
}
