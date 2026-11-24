// The fixed point of TAS.COM: build/tas/TAS.COM runs on a plain CP/M 2.2, the
// pinned Z80 core and the BDOS served here from a map of
// files, and assembles tas/src to NEW.COM, which CP/M rounds up to whole records.
// A byte that differs fails the build.

import { readFileSync, readdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const CORE = resolve(ROOT, "node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js");
const { createZ80Runtime } = await import(pathToFileURL(CORE));

const BDOS = 0xb806;
const RECORD = 128;

const fcbName = (mem, at) => {
  const text = (from, n) => String.fromCharCode(...mem.subarray(from, from + n)).trimEnd();
  const type = text(at + 9, 3);
  return type ? `${text(at + 1, 8)}.${type}` : text(at + 1, 8);
};

const setFcb = (mem, at, name) => {
  const [base, type] = name.split(".");
  mem[at] = 0;
  for (let i = 0; i < 8; i += 1) mem[at + 1 + i] = (base.charCodeAt(i) || 32);
  for (let i = 0; i < 3; i += 1) mem[at + 9 + i] = ((type ?? "").charCodeAt(i) || 32);
};

/** The file's bytes, filled with ^Z to a whole number of records. */
const padded = (bytes) => {
  const out = new Uint8Array(Math.ceil(bytes.length / RECORD) * RECORD).fill(0x1a);
  out.set(bytes);
  return out;
};

function run(com, args, files) {
  const io = { read: () => 0xff, write: () => {}, tick: () => {} };
  const rt = createZ80Runtime({ memory: new Uint8Array(0x10000), startAddress: 0x100 }, 0x100, io, {});
  const mem = rt.hardware.memory;
  mem.set(com, 0x100);
  mem[5] = 0xc3;
  mem[6] = BDOS & 0xff;
  mem[7] = BDOS >> 8;
  setFcb(mem, 0x5c, args[0]);
  setFcb(mem, 0x6c, args[1]);
  const place = new Map();
  const cpu = rt.cpu;
  let dma = 0x80;
  let console = "";
  const record = (at) => (mem[at + 33] | (mem[at + 34] << 8)) * RECORD;
  const put = (name, offset) => {
    let file = files.get(name);
    if (file.length < offset + RECORD) {
      const longer = new Uint8Array(offset + RECORD);
      longer.set(file);
      file = longer;
    }
    file.set(mem.subarray(dma, dma + RECORD), offset);
    files.set(name, file);
  };
  for (;;) {
    const pc = cpu.pc & 0xffff;
    if (pc === 0) return console;
    if (pc !== BDOS) {
      rt.step();
      continue;
    }
    const at = (cpu.d << 8) | cpu.e;
    const name = fcbName(mem, at);
    let result = 0;
    switch (cpu.c) {
      case 6: // TAS only uses direct console output, never input.
      case 2: console += String.fromCharCode(cpu.e); break;
      case 15: if (files.has(name)) place.set(name, 0); else result = 255; break;
      case 16: break;
      case 19: files.delete(name); break;
      case 20: {
        const file = padded(files.get(name));
        const offset = place.get(name) ?? 0;
        if (offset + RECORD > file.length) result = 1;
        else {
          mem.set(file.subarray(offset, offset + RECORD), dma);
          place.set(name, offset + RECORD);
        }
        break;
      }
      case 21: {
        const offset = files.get(name).length;
        put(name, offset);
        break;
      }
      case 22: files.set(name, new Uint8Array(0)); break;
      case 23: {
        const bytes = files.get(name);
        files.delete(name);
        files.set(fcbName(mem, at + 16), bytes);
        break;
      }
      case 26: dma = at; break;
      case 33: {
        const file = padded(files.get(name));
        const offset = record(at);
        place.set(name, offset);
        if (offset + RECORD > file.length) result = 1;
        else mem.set(file.subarray(offset, offset + RECORD), dma);
        break;
      }
      case 34: put(name, record(at)); break;
      default: throw new Error(`BDOS call ${cpu.c}`);
    }
    cpu.a = result;
    cpu.pc = mem[cpu.sp] | (mem[cpu.sp + 1] << 8);
    cpu.sp = (cpu.sp + 2) & 0xffff;
  }
}

const com = readFileSync(resolve(ROOT, "build/tas/TAS.COM"));
const dir = resolve(ROOT, "tas/src");
// Lowercase host filenames keep the existing uppercase CP/M FCB namespace.
const sources = readdirSync(dir).filter(n => /\.(asm|inc)$/i.test(n));
const files = new Map();
for (const n of sources) {
  const key = n.toUpperCase();
  if (files.has(key)) throw new Error(`CP/M source-name collision: ${n}`);
  files.set(key, new Uint8Array(readFileSync(join(dir, n))));
}
const said = run(com, ["TAS", "NEW.COM"], files);
const made = files.get("NEW.COM");
const whole = Math.ceil(com.length / RECORD) * RECORD;
const same = made && made.length === whole && Buffer.compare(Buffer.from(made.subarray(0, com.length)), com) === 0;
if (!same) throw new Error(`TAS.COM does not reproduce itself:\n${said}`);
console.log(`TAS.COM ${com.length} bytes, its own output byte for byte to the last record's end`);
