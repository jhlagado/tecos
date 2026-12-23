// Shared machine, card, LCD, digit, service and mutant helpers for ROM,
// execution-record and MON3.SVC tests.

import assert from "node:assert/strict";
import { resolve } from "node:path";
import { makeSvc } from "../../tools/lib/svc.mjs";
import { Machine } from "./machine.mjs";
import { VDP_SVC, ROOT, TEST_CLOCK, romFor, standardCard, volume, withDisplay } from "./fixtures.mjs";
import { run as censusRun, watch } from "./census.mjs";

/** test/programs/svcexec.asm's file with OVER's definitions: a test service with an execution record. */
export async function execFile(over = {}) {
  const defs = { V_NRDY: 0, V_NODEV: 0, V_KEEP: 0, FLAGS: 1, RECVER: 1, ENTER: 1, HDRNAME: '"X       "', ...over };
  return (await makeSvc(resolve(ROOT, "test/programs/svcexec.asm"), { defs, work: resolve(ROOT, "build/svc") })).file;
}

/** MON-3's hex digit for a segment code, or -1. */
const SEGMENTS = [0xeb, 0x28, 0xcd, 0xad, 0x2e, 0xa7, 0xe7, 0x29, 0xef, 0x2f, 0x6f, 0xe6, 0xc3, 0xec, 0xc7, 0x47];
const hexOf = (code) => SEGMENTS.indexOf(code);

/** The six digit latches, rightmost first, as HELLO3 shows them: { count, key, raw }. */
export function hello3Digits(digits) {
  const d = digits.map(hexOf);
  return { count: (d[5] << 12) | (d[4] << 8) | (d[3] << 4) | d[2], key: (d[1] << 4) | d[0], raw: digits.map((x) => x.toString(16).padStart(2, "0")).join(" ") };
}

/** A starter-layout card with FILES ({ name: bytes }) on A:. */
export function card(files = {}, image = standardCard()) {
  const a = volume(image, "A");
  for (const [name, bytes] of Object.entries(files)) a.write(name, bytes);
  return image;
}

/**
 * A machine at its first prompt, with ROM and SYMBOLS in place of the build's
 * when given. DISPLAY as withDisplay's: "glcd" puts GLCD.SVC on the card and
 * fits the GLCD, and the prompt waited for is then GLCD.SVC's. OPTS as
 * Machine's.
 */
export function machine(image, { rom, symbols, tms = false, matrix = false, width = 80, display, glcd = display === "glcd", ...opts } = {}) {
  const built = romFor();
  if (image) withDisplay(image, { tms, matrix, width, display });
  const m = new Machine({ rom: rom ?? built.rom, symbols: symbols ?? built.symbols, sdImage: image, tms, matrix, glcd, clock: TEST_CLOCK, ...opts });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 400_000_000 });
  m.runUntil(() => m.ready() && (display !== "glcd" || !matrix || m.consoleDisplay() === "glcd"), 400_000_000, "the first prompt");
  // Speaker edges: changes of bit 7 in writes to port 01h.
  m.edges = 0;
  let last = 0;
  const write = m.tec1g.ioHandlers.write;
  m.tec1g.ioHandlers.write = (port, value) => {
    if ((port & 0xff) === 0x01) {
      const bit = value & 0x80;
      if (bit !== last) {
        m.edges += 1;
        last = bit;
      }
    }
    return write(port, value);
  };
  return m;
}

export const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
export const bytesAt = (m, a, n) => Array.from({ length: n }, (_, i) => m.read(a + i));
/** The BDOS 108 return code. */
export const code = (m) => word(m, m.sym("PRGCODE"));
/** The four LCD rows, each 20 characters. */
export const lcdRows = (m) => [0, 1, 2, 3].map((r) => String.fromCharCode(...m.tec1g.state.lcdCtrl.lcd.slice(r * 20, r * 20 + 20)));
export const digitsOf = (m) => hello3Digits(m.tec1g.state.display.digits);
/** The warm-boot entry's target: the word after the JP that 0001h points to. */
export const warmTarget = (m) => word(m, word(m, 1) + 1);

/**
 * The services installed, newest first, as SERVICES lists them: each header's
 * name and its pages, up to the next owner or the stub's page. Read from the
 * owner list, since SERVICES is the shell's and a bare machine has none.
 */
export function services(m) {
  const out = [];
  const stub = m.read(m.sym("STUBAD") + 1);
  for (let p = m.read(m.sym("SVCHEAD")); p; p = m.read((p << 8) + 8)) {
    const name = String.fromCharCode(...Array.from({ length: 8 }, (_, i) => m.read((p << 8) + 17 + i) & 0x7f)).replaceAll(" ", "");
    out.push(`${name} ${(m.read((p << 8) + 8) || stub) - p}`);
  }
  return out;
}

export const PROMPT = /\r\n\d*[A-P](:\S*)?>$/;
const MON3 = /MON3>$/;

/** Type LINE and run to the CCP's prompt: the text printed. */
export function line(m, text, { maxCycles = 400_000_000 } = {}) {
  const from = m.output.length;
  m.mark = from;
  m.type(`${text}\r`);
  // The CCP's prompt counts once a chained line has no piece left.
  const chpos = m.sym("CHPOS");
  m.runUntil(() => m.waitingForInput() && (MON3.test(m.text(from)) || (PROMPT.test(m.text(from)) && m.read(chpos) === 0)), maxCycles, `a prompt after ${text}`);
  const out = m.text(from);
  return { out, mon3: MON3.test(out) };
}

/** Run M to PC, at most MAX cycles. */
export const runTo = (m, pc, max = 50_000_000) => m.runUntil(() => m.pc === pc, max, `pc ${pc.toString(16)}`);
/** Run M for N cycles. */
export function runFor(m, n) {
  const end = m.cycles + n;
  m.runUntil(() => m.cycles >= end, n + 1_000_000, `${n} cycles`);
}

/**
 * The index in BYTES, from FROM and within SPAN, where PATTERN stands: a
 * number matches itself and null any byte. It must stand there once.
 */
export function find(bytes, from, pattern, span = 256) {
  const hits = [];
  for (let i = from; i + pattern.length <= Math.min(bytes.length, from + span); i += 1) if (pattern.every((p, k) => p === null || bytes[i + k] === p)) hits.push(i);
  assert.equal(hits.length, 1, `pattern ${pattern.map((p) => (p === null ? "??" : p.toString(16))).join(" ")} found ${hits.length} times`);
  return hits[0];
}

/** The build's ROM with EDIT(bytes, at) applied, at(NAME) being a symbol's index: { rom, symbols }. */
export function romMutant(edit) {
  const { rom, symbols } = romFor();
  const bytes = Uint8Array.from(rom);
  edit(bytes, (name) => symbols.get(name) - 0xc000);
  return { rom: bytes, symbols };
}

/** A program of BYTES as a one-record .BIN. */
export const bin = (...bytes) => Uint8Array.from(bytes.flat());

export { VDP_SVC };

/**
 * The enter-on-install lines of the stack census, on the serial console:
 * installing and entering with an old /E tail, re-entry, UNLOAD, a
 * never-ready install removed, and EXRMV removal at warm boot. The census's
 * depths: { bdos, ccp, bios }.
 */
export async function ks53Census() {
  const { rom, symbols } = romFor();
  const image = card({ "X.SVC": await execFile(), "NRDY.SVC": await execFile({ V_NRDY: 1 }), "EVICT.SVC": await execFile({ HDRNAME: '"EVICT   "' }) });
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, highCapacity: true });
  const depths = watch(m);
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  for (const [l] of [["X.SVC /E\r"], ["X.SVC\r"], ["UNLOAD\r"], ["NRDY.SVC\r"], ["EVICT.SVC R\r"]]) censusRun(m, l);
  assert.deepEqual(m.violations, []);
  return depths();
}
