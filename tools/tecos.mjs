// The TEC-OS binding: the pinned Debug80 TEC-1G model running the pinned
// TEC-OS ROM with a card image built here. Every gate that is measured on the
// machine is measured through this module.
//
// A run reports its console output, its T-states, and how many of them were
// spent in TEC-OS (any PC at B400h or above: BDOS, BIOS, CCP) and, among
// those, in the SD block routines, with the block reads and writes counted. A profile hook attributes every T-state to the program
// routine that was running, or that made the BDOS call in progress.
//
// The pinned TEC-OS tree is extracted by tools/prepare.mjs into build/tec-os
// at the commit pins.json names; the ROM is refused unless its SHA-256 is the
// pinned one.

import { createHash } from "node:crypto";
import { existsSync, readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

export const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
export const PINS = JSON.parse(readFileSync(resolve(ROOT, "pins.json"), "utf8"));
export const TECOS = resolve(ROOT, "build/tec-os");

if (!existsSync(resolve(TECOS, "host/machine.mjs"))) {
  throw new Error(`${TECOS} missing: run node tools/prepare.mjs`);
}

const { Machine, symbolsFromD8 } = await import(resolve(TECOS, "host/machine.mjs"));
const { createContainer, parseContainer, findVolume, volumePayload } = await import(resolve(TECOS, "tools/lib/container.mjs"));
const { CpmVolume } = await import(resolve(TECOS, "tools/lib/cpmfs.mjs"));

export const CPU_HZ = 4_000_000;
export const seconds = (cycles) => cycles / CPU_HZ;
export const sha256 = (bytes) => createHash("sha256").update(bytes).digest("hex");

/** Refuse any ROM but the pinned one. */
export function verifyRom(bytes) {
  const want = PINS.tecos.rom.sha256;
  const got = sha256(bytes);
  if (got !== want) throw new Error(`TEC-OS ROM ${got} is not the pinned ${want}`);
  return bytes;
}

let romCache;
/** The pinned debug80-profile ROM and its symbols, checked against pins.json. */
export function rom() {
  if (romCache) return romCache;
  const dir = resolve(TECOS, "build/debug80");
  const bytes = verifyRom(readFileSync(resolve(dir, "tecos.rom")));
  romCache = { rom: bytes, symbols: symbolsFromD8(JSON.parse(readFileSync(resolve(dir, "tecos.d8.json"), "utf8"))) };
  return romCache;
}

/** A card as TEC-OS's own tests make it: A is G1M SYSTEM, B is G8M WORK.
 *  `files` maps a CP/M name to bytes; names ending in .ASM, .TXT or .LST are
 *  written as text (padded with ^Z). */
export function card(files = {}, { drive = "A" } = {}) {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
  ]);
  const v = volume(image, drive);
  for (const [name, bytes] of Object.entries(files)) {
    v.write(name, new Uint8Array(bytes), { text: isText(name) });
  }
  return image;
}

const isText = (name) => /\.(ASM|TXT|LST|SYM|HEX|INC)$/i.test(name);

export function volume(image, drive = "A") {
  const info = parseContainer(image);
  return new CpmVolume(volumePayload(image, findVolume(info, drive)), findVolume(info, drive).g, { readOnly: false });
}

/** Read a file from the card; null when it is not there. */
export function readFile(image, name, { drive = "A", text } = {}) {
  const v = volume(image, drive);
  if (!v.find(name.toUpperCase())) return null;
  return Buffer.from(v.read(name.toUpperCase(), { text: text ?? isText(name) }));
}

export function listFiles(image, drive = "A") {
  return volume(image, drive).list().map((e) => e.name ?? e);
}

/**
 * A booted machine with counters. Options: console (serial, the default, or
 * "tms" for the PICO9918 with the matrix keyboard), ramFill.
 */
export function boot(image, { console: con = "serial", ramFill = 0 } = {}) {
  const { rom: bytes, symbols } = rom();
  const video = con === "tms";
  const m = new Machine({ rom: bytes, symbols, sdImage: image, ramFill, highCapacity: true, tms: video, matrix: video });
  instrument(m);
  m.bootText = m.expect(/A>$/, { from: 0, maxCycles: 80_000_000 });
  m.runUntil(() => m.waitingForInput(), 10_000_000, "the first input request");
  m.counters.reset();
  return m;
}

// The ROM routines whose time is charged to the disk: the SD block read and
// write, entered by CALL and left by RET.
const DISK_ENTRIES = ["SDREAD", "SDWRITE"];

function instrument(m) {
  const cpu = () => m.cpu.cpu;
  const bdos = m.sym("BDOSSTB"); // B406h, the BDOS entry the TPA sees
  const diskEntry = new Set(DISK_ENTRIES.map((n) => m.sym(n)));
  const sdRead = m.sym("SDREAD");
  const c = {
    reset() {
      this.cycles = 0;
      this.osCycles = 0;
      this.diskCycles = 0;
      this.blockReads = 0;
      this.blockWrites = 0;
      this.bdosCalls = 0;
    },
  };
  c.reset();
  m.counters = c;
  // Nesting state: a BDOS call is open from B406h until the CPU returns to
  // the caller's return address with the caller's SP; a disk call likewise.
  // The CCP reaches the BDOS inside the ROM, so only the program's own calls
  // are counted as BDOS calls; time is charged by PC.
  let bdosRet = -1;
  let bdosSp = -1;
  let diskRet = -1;
  let diskSp = -1;
  m.profile = null; // set by profile(): { owner: Uint16Array(65536), self, bdos, disk }
  let current = 0; // routine index of the last TPA instruction
  const inner = m.step.bind(m);
  m.step = function step() {
    const r = cpu();
    const pc = r.pc & 0xffff;
    if (bdosRet < 0 && pc === bdos) {
      bdosSp = (r.sp + 2) & 0xffff;
      bdosRet = m.read(r.sp) | (m.read(r.sp + 1) << 8);
      c.bdosCalls += 1;
    } else if (bdosRet >= 0 && pc === bdosRet && (r.sp & 0xffff) === bdosSp) {
      bdosRet = -1;
    }
    if (diskRet < 0 && diskEntry.has(pc)) {
      diskSp = (r.sp + 2) & 0xffff;
      diskRet = m.read(r.sp) | (m.read(r.sp + 1) << 8);
      if (pc === sdRead) c.blockReads += 1;
      else c.blockWrites += 1;
    } else if (diskRet >= 0 && pc === diskRet && (r.sp & 0xffff) === diskSp) {
      diskRet = -1;
    }
    const before = m.cycles;
    const result = inner();
    const n = m.cycles - before;
    c.cycles += n;
    if (pc >= 0xb400) c.osCycles += n;
    if (diskRet >= 0) c.diskCycles += n;
    const p = m.profile;
    if (p) {
      if (pc < 0xb400) current = p.owner[pc];
      if (diskRet >= 0) p.disk[current] += n;
      else if (pc >= 0xb400) p.bdos[current] += n;
      else p.self[current] += n;
    }
    return result;
  };
}

/** Snapshot of the counters, as figures. */
export function figures(m) {
  const c = m.counters;
  return {
    cycles: c.cycles,
    seconds: +seconds(c.cycles).toFixed(3),
    osCycles: c.osCycles,
    diskCycles: c.diskCycles,
    cpuCycles: c.cycles - c.osCycles,
    blockReads: c.blockReads,
    blockWrites: c.blockWrites,
    bdosCalls: c.bdosCalls,
  };
}

/**
 * Type a command line at the CCP and run until the next prompt. Returns the
 * console output and the figures for the command alone. Throws when the
 * prompt does not come back within maxCycles, and when the run wrote to ROM.
 */
export function run(m, line, { maxCycles = 4_000_000_000, prompt } = {}) {
  m.counters.reset();
  const violations = m.violations.length;
  const output = m.command(line, { maxCycles, ...(prompt ? { prompt } : {}) });
  if (m.violations.length > violations) {
    const v = m.violations.slice(violations, violations + 4);
    throw new Error(`${line}: ${m.violations.length - violations} memory violations, first ${JSON.stringify(v)}`);
  }
  return { output, ...figures(m) };
}

/**
 * Attribute T-states to routines. `routines` is a list of { name, start, end }
 * spans in the TPA (end exclusive); anything else is charged to "(other)".
 * Returns a function that reads the profile as rows.
 */
export function profile(m, routines) {
  const names = ["(other)", ...routines.map((r) => r.name)];
  const owner = new Uint16Array(0x10000);
  routines.forEach((r, i) => owner.fill(i + 1, r.start, r.end));
  const zero = () => new Float64Array(names.length);
  m.profile = { owner, self: zero(), bdos: zero(), disk: zero() };
  return () => {
    const p = m.profile;
    return names
      .map((name, i) => ({ name, cpu: p.self[i], bdos: p.bdos[i], disk: p.disk[i], total: p.self[i] + p.bdos[i] + p.disk[i] }))
      .filter((r) => r.total > 0)
      .sort((a, b) => b.total - a.total);
  };
}
