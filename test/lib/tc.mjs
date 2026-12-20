// Tec Commander's tests: TC.COM built by TAS, cards for them
// and a machine with the 20 x 4 LCD and the matrix keyboard, keys pressed on
// the matrix, and counters for the SD card, the BDOS and the stack while TC
// runs.

import { getMatrixCombosForAscii } from "@jhlagado/debug80-runtime/platforms/tec1g/matrix-keymap";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { createContainer, parseContainer, volumePayload } from "../../tools/lib/container.mjs";
import { CpmVolume } from "../../tools/lib/cpmfs.mjs";
import { tcBuild } from "../../tools/tc.mjs";
import { ROOT, boot, volume } from "./fixtures.mjs";

export const TC = await tcBuild();
const S = TC.symbols;
export const tcSym = (name) => {
  const v = S[name.toUpperCase()];
  if (typeof v !== "number") throw new Error(`no TC symbol ${name}`);
  return v;
};

/** The editor's symbol NAME's address: its console wait is EDCONIN in TC's image. */
export const edSym = (name) => tcSym(name.toUpperCase() === "CONIN" ? "EDCONIN" : name);

// Matrix keys, numbered row * 8 + bit as Tecos numbers them.
export const KEY = { SHIFT: 0, CTRL: 1, FN: 2, UP: 3, DOWN: 4, LEFT: 5, RIGHT: 6, TAB: 9, ENTER: 10, ESC: 12, SPACE: 13, ONE: 0x14, VIEW: "v", EDIT: "e", RENAME: "r", COPY: "c", MOVE: "m", DRIVE: "d", DEL: "\b", QUIT: "q", YES: "y" };

/** A card of VOLUMES ({ geometry, label, mount, files }) with TC.COM, or TC, on A:. */
export function tcCard(volumes, tc = TC.bytes) {
  const image = createContainer(volumes.map(({ files, ...v }) => v));
  for (const v of volumes) {
    if (!v.mount || v.mount === "-") continue;
    const disk = volume(image, v.mount);
    for (const [name, spec] of Object.entries(v.files ?? {})) {
      const { bytes, system = false, readOnly = false } = spec instanceof Uint8Array ? { bytes: spec } : spec;
      disk.write(name, bytes, { system, readOnly });
    }
  }
  volume(image, "A").write("TC.COM", tc);
  return image;
}

/**
 * TEXT as a CP/M text file: lines ended by EOL, then 1Ah and PAD to the
 * record's end. eof: false leaves out the 1Ah and pads with PAD.
 */
export function textFile(text, { eol = "\r\n", eof = true, pad = 0 } = {}) {
  const body = Buffer.from(text.replace(/\n/g, eol) + (eof ? "\x1a" : ""), "latin1");
  const out = new Uint8Array(Math.ceil(body.length / 128) * 128).fill(pad);
  out.set(body);
  return out;
}

/** The text TC passes the editor for a file's BYTES: up to the first 1Ah. */
export const body = (bytes) => {
  const eof = bytes.indexOf(0x1a);
  return Buffer.from(eof < 0 ? bytes : bytes.subarray(0, eof)).toString("latin1");
};

/** File NAME's records from the first volume of the starter card (dist/starter.img) that has it. */
let starterCard;
export function starter(name) {
  starterCard ??= readFileSync(resolve(ROOT, "dist/starter.img"));
  for (const v of parseContainer(starterCard).volumes) {
    const disk = new CpmVolume(volumePayload(starterCard, v), v.g);
    if (disk.list().some((f) => f.name === name)) return Uint8Array.from(disk.read(name));
  }
  throw new Error(`no ${name} on the starter card`);
}

/** N bytes of a file's data. */
export const bytes = (n, v = 0x41) => new Uint8Array(n).fill(v);

/** A machine booted on IMAGE with the LCD as its console and the matrix. */
export const tcMachine = (image) => boot(image, { matrix: true });

/** The LCD's four rows, with +, > and * for the file glyphs and → for the A00 arrow. */
export function rows(m) {
  const l = m.tec1g.state.lcdCtrl.lcd;
  const glyph = { 2: "+", 4: ">", 6: "*", 0x7e: "→" };
  return [0, 1, 2, 3].map((r) => Array.from(l.slice(r * 20, r * 20 + 20), (c) => glyph[c] ?? String.fromCharCode(c)).join(""));
}

/** The LCD controller's CGRAM, 64 bytes. */
export const cgram = (m) => Array.from(m.tec1g.state.lcdCtrl.lcdCgram);

/**
 * Count what M does while F runs: SD block reads and writes, BDOS calls by
 * function, cycles, TC's lowest stack pointer anywhere in its workspace
 * below its stack's top, so an overflow out of the stack shows, and the
 * editor's lowest in its own stack or the 32 bytes below it.
 */
export function measure(m, f) {
  const sdRead = m.sym("SDREAD"), sdWrite = m.sym("SDWRITE");
  const bdos = m.read(6) | (m.read(7) << 8);
  const lo = tcSym("IMAGEEND"), hi = tcSym("STKTOP");
  const olo = edSym("STKLO"), ohi = edSym("STACK");
  const t = { reads: 0, writes: 0, bdos: {}, cycles: 0, sp: hi, edSp: ohi };
  const step = m.step.bind(m);
  const start = m.cycles;
  m.step = () => {
    const pc = m.pc;
    if (pc === sdRead) t.reads += 1;
    else if (pc === sdWrite) t.writes += 1;
    else if (pc === bdos) t.bdos[m.cpu.cpu.c] = (t.bdos[m.cpu.cpu.c] ?? 0) + 1;
    const sp = m.cpu.cpu.sp;
    if (sp >= olo - 32 && sp <= ohi) t.edSp = Math.min(t.edSp, sp);
    else if (sp >= lo && sp < t.sp) t.sp = sp;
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

/** True while TC or the editor waits for a key with every earlier key handled. */
export const waiting = (m) => (m.pc === tcSym("CONIN") || m.pc === edSym("CONIN")) && m.read(m.sym("KBLAST")) === 0xff;

/** True while the editor waits for a key. */
export const inEditor = (m) => m.pc === edSym("CONIN");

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

/** Run M until TC has read the matrix's modifier row for the key just pressed. */
export function held(m) {
  const at = tcSym("MODON");
  m.runUntil(() => m.pc === at, 50_000_000, "TC's read of the modifier row");
  for (let i = 0; i < 4000; i += 1) m.step();
}

/** Press KEY on M's matrix with modifier MOD held, let both go, and run until TC waits again. */
export function press(m, key, mod, until = polling) {
  if (typeof key === "string") {
    m.typeMatrix(key);
    m.runUntil(() => until(m), 100_000_000, `TC after ${JSON.stringify(key)}`);
    return;
  }
  const kblast = m.sym("KBLAST");
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, true);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
  m.runUntil(() => m.read(kblast) === key, 50_000_000, `key ${key}`);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
  if (mod === KEY.CTRL && key >= KEY.UP && key <= KEY.RIGHT) held(m); // TC reads Ctrl from the matrix when it takes the arrow
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, false);
  m.runUntil(() => until(m), 100_000_000, `TC after key ${key}`);
}

/** Type TEXT on the matrix, then run until TC or the editor waits again, within BUDGET cycles. */
export function type(m, text, budget = 100_000_000) {
  m.typeMatrix(text, budget);
  m.runUntil(() => waiting(m), budget, `TC after ${JSON.stringify(text)}`);
}

/**
 * The card's block writes from here on, refused from the Nth (0 first) as
 * the card refuses them: each logged by its 512-byte block, with heal().
 */
export function cardWrites(m, from = Infinity) {
  const sd = m.sd;
  const commit = sd.commitWrite.bind(sd);
  const t = { blocks: [], refused: 0, heal: () => (sd.commitWrite = commit) };
  sd.commitWrite = () => {
    const n = t.blocks.push(sd.writeState.start / 512) - 1;
    if (n < from) return commit();
    t.refused += 1;
    sd.writeState = null;
    sd.pendingResponse = [0x0d, 0xff];
    sd.delayBytes = 1;
  };
  return t;
}

/** Ctrl with the letter CH, until the editor or TC waits. */
export function ctrl(m, ch, budget = 2_000_000_000) {
  const c = getMatrixCombosForAscii(ch.charCodeAt(0)).find((k) => k.modifier === undefined);
  const k = c.row * 8 + c.col, kblast = m.sym("KBLAST");
  m.tec1g.applyMatrixKey(0, KEY.CTRL, true);
  m.tec1g.applyMatrixKey(c.row, c.col, true);
  m.runUntil(() => m.read(kblast) === k, 50_000_000, `Ctrl-${ch}`);
  m.tec1g.applyMatrixKey(c.row, c.col, false);
  m.tec1g.applyMatrixKey(0, KEY.CTRL, false);
  m.runUntil(() => waiting(m), budget, `the editor after Ctrl-${ch}`);
}

/** Press KEY COUNT times. */
export function repeat(m, key, count, mod) {
  for (let i = 0; i < count; i += 1) press(m, key, mod);
}

/** Q, then run until the CCP's prompt is ready again. */
export function quit(m) {
  m.typeMatrix(KEY.QUIT);
  m.runUntil(() => m.ready(), 200_000_000, "the prompt after TC");
}

// KE-479's lowered vector, shared with the editor's room checks.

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

// KG-TC4C: the file operation keys and panel state, shared by the operation tests.

/** Like press, with room for a long operation. */
export function hit(m, key, mod) {
  if (typeof key === "string") {
    m.typeMatrix(key);
    m.runUntil(() => waiting(m), 4_000_000_000, `TC after ${JSON.stringify(key)}`);
    return;
  }
  const kblast = m.sym("KBLAST");
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, true);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
  m.runUntil(() => m.read(kblast) === key, 50_000_000, `key ${key}`);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
  if (mod === KEY.CTRL && key >= KEY.UP && key <= KEY.RIGHT) held(m); // TC reads Ctrl from the matrix when it takes the arrow
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, false);
  m.runUntil(() => waiting(m), 4_000_000_000, `TC after key ${key}`);
}

/** Panel N's marked file numbers, from its 64-byte map. */
export function marks(m, n) {
  const at = tcSym(n ? "MRK1" : "MRK0"), out = [];
  for (let i = 0; i < 512; i += 1) if (m.read(at + (i >> 3)) & (1 << (i & 7))) out.push(i);
  return out;
}

/** Panel N's cursor and top row. */
export function panel(m, n) {
  const base = tcSym(n ? "PAN1" : "PAN0");
  const w = (o) => m.read(base + o) | (m.read(base + o + 1) << 8);
  return { cursor: w(tcSym("PCUR")), top: w(tcSym("PTOP")) };
}

/** Panel N's file names in listed order. */
export function names(m, n) {
  const base = tcSym(n ? "PAN1" : "PAN0");
  const count = m.read(base + tcSym("PCNT")) | (m.read(base + tcSym("PCNT") + 1) << 8);
  const tab = m.read(base + tcSym("PTAB")) | (m.read(base + tcSym("PTAB") + 1) << 8);
  return Array.from({ length: count }, (_, i) => {
    const raw = String.fromCharCode(...Array.from({ length: 11 }, (_, k) => m.read(tab + 14 * i + k)));
    const ext = raw.slice(8).trim();
    return raw.slice(0, 8).trim() + (ext ? `.${ext}` : "");
  });
}

/** Panel N's marked file names and the name under its cursor. */
export const state = (m, n) => ({ marks: marks(m, n).map((i) => names(m, n)[i]), cursor: names(m, n)[panel(m, n).cursor] });

/** Drive D's files on the host, each name with its bytes. */
export function filesOf(image, d) {
  const v = volume(image, d);
  return Object.fromEntries(v.list().map((f) => [f.name, Buffer.from(v.read(f.name))]));
}

/** Reset M, run to the prompt and start TC again. */
export function reboot(m) {
  m.reset();
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
  launch(m);
}

/** Before TC starts on M, protect drive D (0 A:) with BDOS 28, then select A: again. */
export function protect(m, d) {
  enter(m);
  const code = [0x1e, d, 0x0e, 14, 0xcd, 5, 0, 0x0e, 28, 0xcd, 5, 0, 0x1e, 0, 0x0e, 14, 0xcd, 5, 0, 0xc3, 0, 1];
  code.forEach((v, i) => m.write(0x80 + i, v));
  m.cpu.cpu.pc = 0x80;
  settle(m);
}

/** A row of the bottom line: a note, then any batch count at the right. */
export const noteRow = (text, count = "") => ` ${text.padEnd(10)}`.padEnd(20 - count.length) + count;

/** Bytes 0 to N-1 in a pattern that differs in every record and holds every value. */
export const data = (n, salt = 0) => Uint8Array.from({ length: n }, (_, i) => (i * 7 + (i >> 7) * 13 + salt) & 0xff);

/** Rename entry NAME's bytes on drive D directly in IMAGE's directory, e.g. to plant a ?. */
export function plant(image, d, name, raw) {
  const v = volume(image, d);
  const key = Buffer.from(raw, "latin1");
  for (const e of v.find(name).entries) v.entry(e.index).set(key, 1);
}
