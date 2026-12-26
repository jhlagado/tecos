// Commander's tests: CMDR.COM built by TAS, cards for them
// and a machine with the 20 x 4 LCD and the matrix keyboard, keys pressed on
// the matrix, and counters for the SD card, the BDOS and the stack while TC
// runs.

import { getMatrixCombosForAscii } from "@jhlagado/debug80-runtime/platforms/tec1g/matrix-keymap";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { appendFileSync, existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { createContainer, parseContainer, volumePayload } from "../../tools/lib/container.mjs";
import { CpmVolume } from "../../tools/lib/cpmfs.mjs";
import { cmdrProgram } from "../../tools/lib/cmdr.mjs";
import { ROOT, TAS_KEY, boot, volume } from "./fixtures.mjs";

/** Commander, assembled once for each state of its sources and of TAS. */
async function commander() {
  const hash = createHash("sha256").update(TAS_KEY).update(readFileSync(resolve(ROOT, "src/abi.inc")));
  const src = resolve(ROOT, "apps/cmdr/src");
  for (const n of readdirSync(src).sort()) hash.update(n).update(readFileSync(resolve(src, n)));
  const out = resolve(ROOT, "build/test-programs", `cmdr-${hash.digest("hex").slice(0, 16)}.com`);
  if (!existsSync(`${out}.json`)) {
    const { bytes, symbols } = await cmdrProgram(ROOT);
    mkdirSync(resolve(ROOT, "build/test-programs"), { recursive: true });
    writeFileSync(out, bytes);
    writeFileSync(`${out}.json`, JSON.stringify(symbols));
  }
  return { bytes: readFileSync(out), symbols: JSON.parse(readFileSync(`${out}.json`, "utf8")) };
}

export const TC = await commander();
const S = TC.symbols;
export const tcSym = (name) => {
  const v = S[name.toUpperCase()];
  if (typeof v !== "number") throw new Error(`no TC symbol ${name}`);
  return v;
};

/** The editor's symbol NAME's address: its console wait is EDCONIN in TC's image. */
export const edSym = (name) => tcSym(name.toUpperCase() === "CONIN" ? "EDCONIN" : name);

// Matrix keys, numbered row * 8 + bit as Tecos numbers them.
export const KEY = {
  SHIFT: 0, CTRL: 1, FN: 2, UP: 3, DOWN: 4, LEFT: 5, RIGHT: 6,
  TAB: 9, ENTER: 10, ESC: 12, SPACE: 13, ONE: 0x14, YES: "y",
  RENAME: [0x15, 2], VIEW: [0x16, 2], EDIT: [0x17, 2], COPY: [0x18, 2],
  MOVE: [0x19, 2], DRIVE: [0x1a, 2], DEL: [0x1b, 2], INFO: [0x1c, 2], QUIT: [0x13, 2],
};

/** A card of VOLUMES ({ geometry, label, mount, files }) with CMDR.COM, or TC, on A:. */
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
  volume(image, "A").write("CMDR.COM", tc);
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

/** The LCD's four rows, with the Commander file and Help glyphs. */
export function rows(m) {
  const l = m.tec1g.state.lcdCtrl.lcd;
  const glyph = { 0: "↑", 1: "↓", 2: "+", 4: ">", 6: "*", 0x7e: "→", 0x7f: "←" };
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
export function enter(m, line = "CMDR") {
  m.typeMatrix(`${line}\r`);
  m.runUntil(() => m.pc === 0x100, 400_000_000, "TC's entry");
}

/** Run M until TC's first screen waits for a key. */
export const settle = (m) => m.runUntil(() => polling(m), 400_000_000, "TC's first key wait");

/** Type TC at M's prompt and run until its first screen waits for a key. */
export function launch(m, line = "CMDR") {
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

/**
 * KEYS pressed with modifier MOD held, as a person presses a chord: the keys
 * go up once Tecos has the last of them, MOD once TC has dispatched the key
 * and TC or the editor waits again, so every read of the modifier row on the
 * way sees MOD down. Then run until UNTIL.
 */
export function chord(m, mod, keys, until = waiting, budget = 400_000_000) {
  const kblast = m.sym("KBLAST"), key = keys[keys.length - 1];
  const set = (k, down) => m.tec1g.applyMatrixKey(k >> 3, k & 7, down);
  set(mod, true);
  for (const k of keys) set(k, true);
  m.runUntil(() => m.read(kblast) === key, 50_000_000, `chord ${keys}`);
  for (const k of keys) set(k, false);
  m.runUntil(() => m.pc === tcSym("DISPATCH"), budget, "TC's dispatch of the chord");
  m.runUntil(() => [tcSym("CONIN"), edSym("CONIN")].includes(m.pc), budget, "TC's next key wait");
  set(mod, false);
  m.runUntil(() => until(m), budget, `TC after chord ${keys}`);
  trace(m, `chord ${keys}`);
}

/**
 * Shift+Fn+4: Shift and Fn held, then 4. The ROM keeps Fn and 4, so the byte
 * stream is F4's, and Shift stays down until TC has read the modifier row.
 */
export const shiftF4 = (m, until = waiting, budget = 400_000_000) => chord(m, KEY.SHIFT, [KEY.FN, KEY.EDIT[0]], until, budget);

/** Press KEY on M's matrix with modifier MOD held, let both go, and run until TC waits again. */
/**
 * With TC_TRACE set to a file, one line per key the helpers press: the LCD's
 * 80 cells and its cursor, for comparing two builds key by key.
 */
const TRACE = process.env.TC_TRACE;
export function trace(m, what) {
  if (!TRACE) return;
  const cells = Buffer.from(m.tec1g.state.lcdCtrl.lcd.slice(0, 80)).toString("latin1");
  appendFileSync(TRACE, `${JSON.stringify({ what: String(what), cells, cursor: m.lcdCursor() })}\n`);
}

export function press(m, key, mod, until = polling, budget = 100_000_000) {
  if (Array.isArray(key)) [key, mod] = key;
  if (typeof key === "string") {
    m.typeMatrix(key);
    m.runUntil(() => until(m), budget, `TC after ${JSON.stringify(key)}`);
    return;
  }
  const kblast = m.sym("KBLAST");
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, true);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
  m.runUntil(() => m.read(kblast) === key, 50_000_000, `key ${key}`);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
  if (mod === KEY.CTRL && key === KEY.ENTER) held(m);
  if (mod !== undefined) m.tec1g.applyMatrixKey(mod >> 3, mod & 7, false);
  m.runUntil(() => until(m), budget, `TC after key ${key}`);
  trace(m, key);
}

/** Queue a held chord or a character for a command that can outlast a key press. */
export function queueKey(m, key) {
  if (Array.isArray(key)) m.enqueueKey(...key);
  else m.enqueueInput(key, "matrix");
}

/** Type TEXT on the matrix, then run until TC or the editor waits again, within BUDGET cycles. */
export function type(m, text, budget = 100_000_000) {
  m.typeMatrix(text, budget);
  m.runUntil(() => waiting(m), budget, `TC after ${JSON.stringify(text)}`);
  trace(m, text);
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
  trace(m, `^${ch}`);
}

/** Press KEY COUNT times. */
export function repeat(m, key, count, mod) {
  for (let i = 0; i < count; i += 1) press(m, key, mod);
}

/** F10, then run until the CCP's prompt is ready again. */
export function quit(m) {
  press(m, KEY.QUIT, undefined, () => m.ready(), 200_000_000);
}

// KE-479's lowered vector, shared with the editor's room checks.

export const GUARD = 0xa5;

/**
 * Enter TC on M with (0006h) lowered to CEILING, where a jump to the real
 * BDOS now sits, and every byte from TC's image end to 32 past its
 * workspace or the jump a guard but that jump. Returns the entry SP, the
 * return address, the trampoline's visits and the guarded bytes as set.
 */
export function lowered(m, ceiling, line = "CMDR") {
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
  press(m, key, mod, waiting, 4_000_000_000);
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

/** Note K's text in M's image: each ends at the byte with bit 7 set. */
const notes = (m, k) => {
  let at = tcSym("NOTES"), out = "";
  for (; k; k -= 1) while (m.read(at++) < 0x80);
  do out += String.fromCharCode(m.read(at) & 0x7f); while (m.read(at++) < 0x80);
  return out;
};

/** A row of the bottom line: a note, then any batch count at the right. */
export const noteRow = (text, count = "") => ` ${text.padEnd(10)}`.padEnd(20 - count.length) + count;

/** The same on M's display: a terminal keeps its last cell for the block. */
export const noteOn = (m, text, count) => (count && m.read(tcSym("TERM")) ? noteRow(text, `${count} `) : noteRow(text, count));

/** Bytes 0 to N-1 in a pattern that differs in every record and holds every value. */
export const data = (n, salt = 0) => Uint8Array.from({ length: n }, (_, i) => (i * 7 + (i >> 7) * 13 + salt) & 0xff);

/** Rename entry NAME's bytes on drive D directly in IMAGE's directory, e.g. to plant a ?. */
export function plant(image, d, name, raw) {
  const v = volume(image, d);
  const key = Buffer.from(raw, "latin1");
  for (const e of v.find(name).entries) v.entry(e.index).set(key, 1);
}

/** Panel N's record counts in listed order, from its table. */
function records(m, n) {
  const base = tcSym(n ? "PAN1" : "PAN0");
  const tab = m.read(base + tcSym("PTAB")) | (m.read(base + tcSym("PTAB") + 1) << 8);
  return names(m, n).map((_, i) => {
    const at = tab + 14 * i + 11;
    return m.read(at) | (m.read(at + 1) << 8) | (m.read(at + 2) << 16);
  });
}

/** Panel N's volume: on the LCD its marker, drive and label, on a terminal its drive, label and count in at most 18 cells. */
function volLabel(m, n, active, term) {
  const base = tcSym(n ? "PAN1" : "PAN0");
  const label = String.fromCharCode(...Array.from({ length: 11 }, (_, k) => m.read(base + tcSym("PLBL") + k))).trim();
  const count = term ? marks(m, n).length : 0;
  const name = `${String.fromCharCode(65 + m.read(base + tcSym("PDRV")))}:${label}`;
  return term ? `${name}${count ? ` (${count})` : ""}`.slice(0, 18) : `${active ? "→" : " "}${name}`;
}

/** Whether the cell at row R, column C of a terminal is reversed. */
const dark = (m, r, c) => {
  if (m.read(tcSym("SIZE") + 1) !== 8) return (m.cell(r, c) & 0x80) !== 0;
  // The GLCD's cells are 6 pixels wide and the last is clear in every glyph.
  const x = c * 6 + 5;
  return ((m.tec1g.state.display.glcdCtrl.glcd[r * 128 + (x >> 3)] >> (7 - (x & 7))) & 1) === 1;
};

/** Whether the block of work shows: the last cell of a terminal reversed, or the LCD's cursor in its last cell. */
export function block(m) {
  if (m.read(tcSym("TERM")) === 0) {
    const c = m.lcdCursor();
    return m.tec1g.state.lcdCtrl.lcdCursorOn && c.row === 3 && c.col === 19;
  }
  return dark(m, m.read(tcSym("SIZE") + 1) - 1, m.read(tcSym("SIZE")) - 1);
}

/** Row 0 of a terminal with every cell that is not reversed as a space: the active volume's label where it is. */
export function active0(m) {
  return Array.from(screen(m)[0].padEnd(m.read(tcSym("SIZE"))), (ch, c) => (dark(m, 0, c) ? (ch === " " ? "_" : ch) : " ")).join("").trimEnd();
}

/** What active0 should give for M's active panel. */
export function wantActive0(m) {
  const a = m.read(tcSym("ACTIVE")), at = columns(m), text = volLabel(m, a, true, true);
  const x = at.length === 2 ? at[a] + 2 : a ? 20 - text.length : 2;
  return " ".repeat(x) + text.replace(/ \(\d+\)?$/, "");
}

/** The key bar at each width of the VDP. The GLCD has none. */
const BAR = {
  32: "1H 2R 3V 4E 5C 6M 7V 8D 9I 0Q",
  40: "1He 2Re 3Vu 4Ed 5Cp 6Mv 7Vo 8De 9In 0Qt",
  80: `${" ".repeat(10)}1Help 2Rename 3View 4Edit 5Copy 6Move 7Vol 8Del 9Info 0Quit`,
};

/**
 * The browser's panel as M's display should show it, row by row with
 * trailing spaces trimmed. The LCD's four rows have its glyphs as rows()
 * names them, the cursor ">" and a mark "+", the volumes on the bottom row
 * when the orientation shows, or a note. A terminal has its volumes on row
 * 0 from column 2, then the files from the top, the cursor
 * ">" and a mark "*" in a column each and the name from column 2, and on the
 * bottom row the key bar, or alone there a note when one shows: NOTE, or the
 * one Shown names. A display of 40 columns or more shows both panels at
 * columns(m), "-" for the cursor of the one not active, each under its own
 * volume and a note under the active one.
 */
export function panelRows(m, note) {
  const active = m.read(tcSym("ACTIVE"));
  const shown = m.read(tcSym("SHOWN"));
  if (note === undefined && shown >= tcSym("NREAD")) note = noteRow(notes(m, shown));
  if (m.read(tcSym("TERM")) === 0) {
    const out = fileRows(m, active, 4), [left, right] = [0, 1].map((n) => volLabel(m, n, n === active, false));
    if (note !== undefined || shown === 1) out[3] = note ?? left + right.padStart(20 - left.length);
    return out.map((l) => l?.trimEnd());
  }
  const at = columns(m), page = m.read(tcSym("HEIGHT")) - 2;
  const label = (n) => volLabel(m, n, n === active, true);
  let rows;
  if (at.length === 1) {
    // Both volumes in 20 cells, the one not active cut when they do not fit.
    const left = `  ${label(0)}`, right = label(1), x = active ? 20 - right.length : Math.max(left.length, 20 - right.length);
    rows = [left.slice(0, x).padEnd(x) + right.slice(0, 20 - x), ...fileRows(m, active, page)];
  } else {
    const [l, r] = [0, 1].map((n) => [`  ${label(n)}`, ...fileRows(m, n, page, n === active ? ">" : "-")]);
    rows = l.map((t, i) => " ".repeat(at[0]) + t.padEnd(at[1] - at[0]) + r[i]);
  }
  rows.push(note === undefined ? BAR[m.read(tcSym("SIZE"))] ?? "" : " ".repeat(at[active] ?? at[0]) + note);
  return rows.map((l) => l.trimEnd());
}

/** The first column of each panel M's display shows, from its own width. */
export function columns(m) {
  if (m.read(tcSym("TERM")) === 0) return [0];
  return { 40: [0, 20], 80: [10, 50] }[m.read(m.sym("VWID"))] ?? [0];
}

/** Panel N's 20 columns of the screen's ROWS, trimmed at the right. */
export function pane(m, rows, n) {
  const at = columns(m), c = at[n] ?? at[0];
  return rows.map((l) => l.slice(c, c + 20).trimEnd());
}

/** COUNT rows of panel N's files, or its note in the first when it has none. */
function fileRows(m, n, count, pointer = ">") {
  const term = m.read(tcSym("TERM")) !== 0;
  const list = names(m, n), recs = records(m, n), marked = new Set(marks(m, n));
  const { cursor, top } = panel(m, n);
  const row = (i) => {
    if (i >= list.length) return "";
    const cur = i === cursor, mark = marked.has(i);
    const lead = term ? (cur ? pointer : " ") + (mark ? "*" : " ") : cur && mark ? "*" : cur ? ">" : mark ? "+" : " ";
    const r = recs[i];
    const size = r < 7813 ? String(r * 128) : `${Math.ceil(r / 8)}K`;
    return `${lead}${list[i]}`.padEnd(20 - size.length) + size;
  };
  const out = Array.from({ length: count }, (_, r) => row(top + r));
  if (!list.length) out[0] = noteRow(notes(m, m.read(tcSym(n ? "PAN1" : "PAN0") + tcSym("PSCN"))));
  return out;
}

/** M's screen: the LCD's rows, or the terminal's with no spaces at their ends. */
export function screen(m) {
  if (m.read(tcSym("TERM")) === 0) return rows(m).map((l) => l.trimEnd());
  const w = m.read(tcSym("SIZE")), h = m.read(tcSym("SIZE") + 1);
  return (h === 8 ? m.glcdScreen(w, h) : m.screen(w, h)).map((l) => l.trimEnd());
}

/**
 * Run F, an operation on files, and look at the screen as each file starts
 * and is deleted and at every 20th BDOS call until its result is ready. It must show the
 * panels as Commander has them and the files done without their marks. A
 * question stops the looking until the panels are drawn again. No block may
 * show before or after it. Returns whether the block shows, each time that
 * changes at a BDOS call, the cursor's file as each file starts and the
 * screens.
 */
export function atWork(m, f) {
  const step = m.step.bind(m);
  const [start, call, end, asked, drawn, del] = ["OPONE", "DOSCALL", "OPEND", "YESNO", "DRAW", "DSTDEL"].map(tcSym);
  const frames = [], files = [], shots = [];
  let on = false, done = false, n = 0, want;
  const look = () => {
    const now = screen(m);
    want ??= panelRows(m).map((l) => l.trimEnd());
    assert.deepEqual(now, want, "the panels while it works");
    if (shots.length < 9) shots.push(now);
  };
  m.step = () => {
    if (m.pc === start) {
      on = true;
      const a = m.read(tcSym("ACTIVE"));
      files.push(names(m, a)[panel(m, a).cursor]);
      look();
    } else if (m.pc === end) {
      on = false;
      done = true;
    } else if (m.pc === asked) on = false;
    else if (m.pc === drawn && !done) {
      on = files.length > 0;
      want = undefined;
    } else if (on && (m.pc === del || (m.pc === call && ++n % 20 === 0))) look();
    if (on && m.pc === call) {
      const b = block(m);
      if (frames.at(-1) !== b) frames.push(b);
    }
    return step();
  };
  assert.ok(!block(m), "no block before it");
  try {
    f();
  } finally {
    m.step = step;
  }
  assert.ok(files.length, "a file started");
  assert.ok(!block(m), "no block after it");
  return { frames, files, shots };
}
