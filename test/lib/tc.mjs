// Tec Commander's tests: TC.COM and TCEDIT.OVL built by TAS, cards for them
// and a machine with the 20 x 4 LCD and the matrix keyboard, keys pressed on
// the matrix, and counters for the SD card, the BDOS and the stack while TC
// runs.

import { createContainer } from "../../tools/lib/container.mjs";
import { tcBuild } from "../../tools/tc.mjs";
import { boot, volume } from "./fixtures.mjs";

export const TC = await tcBuild();
const S = TC.symbols;
export const tcSym = (name) => {
  const v = S[name.toUpperCase()];
  if (typeof v !== "number") throw new Error(`no TC symbol ${name}`);
  return v;
};

/** TCEDIT.OVL's padded bytes, and its symbol NAME's address. */
export const OVL = TC.overlay.bytes;
export const ovSym = (name) => {
  const v = TC.overlay.symbols[name.toUpperCase()];
  if (typeof v !== "number") throw new Error(`no TCEDIT symbol ${name}`);
  return v;
};

// Matrix keys, numbered row * 8 + bit as Tecos numbers them.
export const KEY = { SHIFT: 0, CTRL: 1, FN: 2, UP: 3, DOWN: 4, LEFT: 5, RIGHT: 6, TAB: 9, ENTER: 10, ESC: 12, SPACE: 13, F10: 0x13, F3: 0x16, F4: 0x17 };

/** A card of VOLUMES ({ geometry, label, mount, files }) with TC.COM on A:. */
export function tcCard(volumes) {
  const image = createContainer(volumes.map(({ files, ...v }) => v));
  for (const v of volumes) {
    if (!v.mount || v.mount === "-") continue;
    const disk = volume(image, v.mount);
    for (const [name, spec] of Object.entries(v.files ?? {})) {
      const { bytes, system = false } = spec instanceof Uint8Array ? { bytes: spec } : spec;
      disk.write(name, bytes, { system });
    }
  }
  volume(image, "A").write("TC.COM", TC.bytes);
  return image;
}

/** N bytes of a file's data. */
export const bytes = (n, v = 0x41) => new Uint8Array(n).fill(v);

/** A machine booted on IMAGE with the LCD as its console and the matrix. */
export const tcMachine = (image) => boot(image, { matrix: true });

/** The LCD's four rows, the three marker glyphs as + (mark), > (pointer) and * (both). */
export function rows(m) {
  const l = m.tec1g.state.lcdCtrl.lcd;
  const glyph = { 2: "+", 4: ">", 6: "*" };
  return [0, 1, 2, 3].map((r) => Array.from(l.slice(r * 20, r * 20 + 20), (c) => glyph[c] ?? String.fromCharCode(c)).join(""));
}

/** The LCD controller's CGRAM, 64 bytes. */
export const cgram = (m) => Array.from(m.tec1g.state.lcdCtrl.lcdCgram);

/**
 * Count what M does while F runs: SD block reads and writes, BDOS calls by
 * function, cycles, and TC's lowest stack pointer anywhere in its workspace
 * below its stack's top, so an overflow out of the stack shows.
 */
export function measure(m, f) {
  const sdRead = m.sym("SDREAD"), sdWrite = m.sym("SDWRITE");
  const bdos = m.read(6) | (m.read(7) << 8);
  const lo = tcSym("IMAGEEND"), hi = tcSym("STKTOP");
  const t = { reads: 0, writes: 0, bdos: {}, cycles: 0, sp: hi };
  const step = m.step.bind(m);
  const start = m.cycles;
  m.step = () => {
    const pc = m.pc;
    if (pc === sdRead) t.reads += 1;
    else if (pc === sdWrite) t.writes += 1;
    else if (pc === bdos) t.bdos[m.cpu.cpu.c] = (t.bdos[m.cpu.cpu.c] ?? 0) + 1;
    const sp = m.cpu.cpu.sp;
    if (sp >= lo && sp < t.sp) t.sp = sp;
    return step();
  };
  try {
    f();
  } finally {
    m.step = step;
  }
  t.cycles = m.cycles - start;
  return t;
}

/** True while TC waits for a key with every earlier key handled. */
const polling = (m) => m.pc === tcSym("CONIN") && m.read(m.sym("KBLAST")) === 0xff;

/** True while TC or the overlay waits for a key with every earlier key handled. */
export const waiting = (m) => (m.pc === tcSym("CONIN") || m.pc === ovSym("CONIN")) && m.read(m.sym("KBLAST")) === 0xff;

/** True while the overlay waits for a key. */
export const inOverlay = (m) => m.pc === ovSym("CONIN");

/** Type LINE at M's prompt and run until TC's first instruction. */
export function enter(m, line = "TC") {
  m.typeMatrix(`${line}\r`);
  m.runUntil(() => m.pc === 0x100, 400_000_000, "TC's entry");
}

/** Run M until TC's first screen waits for a key. */
export const settle = (m) => m.runUntil(() => polling(m), 400_000_000, "TC's first key wait");

/** Type TC at M's prompt and run until its first screen waits for a key. */
export function launch(m, line = "TC") {
  enter(m, line);
  settle(m);
}

/** Count M's visits to the addresses named; stop() ends the count. */
export function visits(m, names) {
  const at = new Map(names.map((n) => [typeof n === "number" ? n : m.sym(n), n]));
  const seen = Object.fromEntries(names.map((n) => [n, 0]));
  const step = m.step.bind(m);
  m.step = () => {
    const n = at.get(m.pc);
    if (n !== undefined) seen[n] += 1;
    return step();
  };
  return { seen, stop: () => (m.step = step) };
}

/**
 * Make the card reject block reads (CMD17) with R1 40h, a parameter error,
 * whenever WHEN(n) is true for the nth read since the call. Returns the
 * reads seen, the rejections and heal() to stop rejecting.
 */
export function failReads(m, when) {
  const sd = m.sd;
  const handle = sd.handleCommand.bind(sd);
  const t = { reads: 0, failed: 0, heal: () => (sd.handleCommand = handle) };
  sd.handleCommand = (c) => {
    if (c.cmd !== 17) return handle(c);
    t.reads += 1;
    if (!when(t.reads)) return handle(c);
    t.failed += 1;
    sd.pendingResponse = [0x40];
    sd.delayBytes = 1;
  };
  return t;
}

/** Press KEY on M's matrix with modifier MOD held, let both go, and run until TC waits again. */
export function press(m, key, mod, until = polling) {
  const kblast = m.sym("KBLAST");
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, true);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
  m.runUntil(() => m.read(kblast) === key, 50_000_000, `key ${key}`);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, false);
  m.runUntil(() => until(m), 100_000_000, `TC after key ${key}`);
}

/** Type TEXT on the matrix, then run until TC or the overlay waits again. */
export function type(m, text) {
  m.typeMatrix(text);
  m.runUntil(() => waiting(m), 100_000_000, `TC after ${JSON.stringify(text)}`);
}

/** Press KEY COUNT times. */
export function repeat(m, key, count, mod) {
  for (let i = 0; i < count; i += 1) press(m, key, mod);
}

/** F10, then run until the CCP's prompt is ready again. */
export function quit(m) {
  const kblast = m.sym("KBLAST");
  m.tec1g.applyMatrixKey(0, KEY.FN, true);
  m.tec1g.applyMatrixKey(KEY.F10 >> 3, KEY.F10 & 7, true);
  m.runUntil(() => m.read(kblast) === KEY.F10, 50_000_000, "F10");
  m.tec1g.applyMatrixKey(KEY.F10 >> 3, KEY.F10 & 7, false);
  m.tec1g.applyMatrixKey(0, KEY.FN, false);
  m.runUntil(() => m.ready(), 200_000_000, "the prompt after TC");
}

// KE-479's lowered vector, shared with the overlay's room checks.

export const GUARD = 0xa5;

/**
 * Enter TC on M with (0006h) lowered to CEILING, where a jump to the real
 * BDOS now sits, and every byte from TC's image end to 32 past its
 * workspace or the jump a guard but that jump. Returns the entry SP, the
 * return address, the trampoline's visits and the guarded bytes as set.
 */
export function lowered(m, ceiling, line = "TC") {
  enter(m, line);
  const bdos = m.read(6) | (m.read(7) << 8);
  const end = tcSym("IMAGEEND"), top = Math.max(tcSym("WSEND"), ceiling + 3) + 32;
  for (let a = end; a < top; a += 1) m.write(a, GUARD);
  [0xc3, bdos & 0xff, bdos >> 8].forEach((b, i) => m.write(ceiling + i, b));
  m.write(6, ceiling & 0xff);
  m.write(7, ceiling >> 8);
  const sp = m.cpu.cpu.sp;
  const back = m.read(sp) | (m.read(sp + 1) << 8);
  const snap = () => Array.from({ length: top - 0x100 }, (_, i) => m.read(0x100 + i));
  return { sp, back, top, before: snap(), snap, via: visits(m, [ceiling]) };
}

/** Run M until TC returns to its caller, with the caller's SP back. */
export const returned = (m, e) => m.runUntil(() => m.pc === e.back && m.cpu.cpu.sp === e.sp + 2, 5_000_000, "TC's return");
