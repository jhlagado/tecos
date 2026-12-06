#!/usr/bin/env node
// Runs Tecos on the host model and prints what the console showed, for the
// book's examples. It uses the same machine as the tests and the web page.
//
//   node tools/capture.mjs [options] [--] LINE...
//
// Each LINE is typed at the prompt followed by Return, and the run waits for
// the next prompt. A LINE of ^ and a letter, such as ^C, is that control key
// alone. "@key X" types X without Return and waits for the next prompt, for a
// program that stops on any key. "@press X" types X without Return and goes on
// as soon as the machine has taken it, waiting for nothing (KB-25), for a key in
// the middle of a line or of a program's input. "@start LINE" types LINE and Return and runs
// on for 50 million T-states without waiting for a prompt, for a program that
// runs until a key. "@run N" runs N million T-states. "@reset" presses the
// reset button, which keeps RAM and the card, and waits for the prompt.
// On a board with the matrix keyboard, "@fn D" presses Fn with digit D, F1 to
// F9 or, for 0, F10, and "@arrow KEYS" presses the matrix's arrow keys in turn,
// each of KEYS U, D, L or R; like "@press", each goes on once the machine has
// taken its keys. For a single press, a matrix key Tecos hasn't taken after
// a tenth of a second is let go, and the run continues for a quarter second.
// For a sequence of arrows, the fallback waits for a tenth of a second
// without a matrix scan.
//
// A listing that fills the screen stops at [more] and waits for a key, or on
// the LCD with the panel's blinking block on its last cell; the run stops
// there too, and the next LINE is "@key X" for the next screen or ^C to end
// the listing. The wait for a prompt ends at output ending in a
// drive letter, an optional volume label and >, so a program that prints such text without a prompt
// ends the wait early.
//
// Options:
//   --board serial   a serial terminal only: no VDP, GLCD or matrix
//                    keyboard (the default)
//   --board vdp      a VDP and the matrix keyboard, no GLCD: the starter
//                    card's VDP.SVC line makes the VDP the console at 40
//                    columns
//   --board both     a VDP, the GLCD and the matrix keyboard, as the web
//                    page has: the starter card's VDP.SVC line makes the
//                    VDP the console, its GLCD.SVC line gives way, and
//                    CON GLCD takes the GLCD, CON LCD the LCD
//   --board glcd     the GLCD and the matrix keyboard, no VDP: the starter
//                    card's GLCD.SVC line makes the GLCD the console
//   --board lcd      the matrix keyboard alone, no GLCD or VDP: the ROM's
//                    LCD console on the 20 x 4 LCD
//   --card PATH      the card image; dist/starter.img by default
//   --card none      no card in the socket
//   --rom PATH       the ROM; dist/tecos.rom by default
//   --lcd            print the 20 x 4 LCD's rows at the end
//   --screen         print the console display's text at the end: the
//                    VDP's, the GLCD's or the LCD's
//   --serial         print what left the serial port, not the console
//
// Run `npm run build && npm run media` first. Node.js 20 or later.
// The DS1302 starts at 1 November 2026, 12:00, so a run gives the same
// output on any host. The starter card holds TAS.COM and TED.COM by their pins
// (test/inputs.json), and the script prints the card's SHA-256 on stderr.

import { createHash } from "node:crypto";

import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { getMatrixCombosForAscii } from "@jhlagado/debug80-runtime/platforms/tec1g/matrix-keymap";
import { Machine, symbolsFromD8 } from "../host/machine.mjs";
import { fontBytes } from "./lib/font.mjs";

const ROOT = fileURLToPath(new URL("..", import.meta.url));
Machine.font = fontBytes(ROOT);

const args = process.argv.slice(2);
const opt = { board: "serial", card: resolve(ROOT, "dist/starter.img"), rom: resolve(ROOT, "dist/tecos.rom") };
const lines = [];
while (args.length) {
  const a = args.shift();
  if (a === "--") lines.push(...args.splice(0));
  else if (a === "--board" || a === "--card" || a === "--rom") opt[a.slice(2)] = args.shift();
  else if (a === "--lcd" || a === "--screen" || a === "--serial") opt[a.slice(2)] = true;
  else lines.push(a);
}

const boards = { serial: {}, vdp: { tms: true, matrix: true }, both: { tms: true, matrix: true, glcd: true }, glcd: { matrix: true, glcd: true }, lcd: { matrix: true } };
if (!boards[opt.board]) throw new Error(`--board ${opt.board}: serial, vdp, both, glcd or lcd`);
const rom = readFileSync(opt.rom);
const symbols = symbolsFromD8(JSON.parse(readFileSync(opt.rom.replace(/\.rom$/, ".d8.json"), "utf8")));
const sdImage = opt.card === "none" ? undefined : new Uint8Array(readFileSync(opt.card));
const sha = (bytes) => createHash("sha256").update(bytes).digest("hex");
if (sdImage) {
  process.stderr.write(`card ${opt.card}: SHA-256 ${sha(sdImage)}\n`);
}
const m = new Machine({ rom, symbols, sdImage, clock: new Date(2026, 10, 1, 12, 0, 0), ...boards[opt.board] });

const LIMIT = 800_000_000;
const KEY_WAIT = 400_000;
const KEY_SETTLE = 1_000_000;
function finishKeys(line, waitForScan = false) {
  while (m.pending?.length) {
    const head = m.pending[0];
    m.pumpInput();
    const started = m.cycles;
    const expired = () => {
      if (head.via !== "matrix") return false;
      const last = waitForScan ? Math.max(started, m.lastMatrixScan ?? started) : started;
      return m.cycles - last >= KEY_WAIT;
    };
    m.runUntil(() => {
      m.pumpInput();
      return m.pending[0] !== head || expired();
    }, LIMIT, line);
    if (m.pending[0] !== head) continue;
    if (head.down && !head.up) {
      m.tec1g.applyMatrixKey(head.combo.row, head.combo.col, false);
      if (head.mod !== undefined) m.tec1g.applyMatrixKey(0, head.mod, false);
    }
    m.pending.shift();
    const after = m.cycles + KEY_SETTLE;
    m.runUntil(() => m.cycles >= after, LIMIT, line);
  }
}
const atPrompt = (from) => () => {
  m.pumpInput();
  if (m.pending?.length) return false;
  if (m.paging(from)) return true;
  return m.ready() && /(?:^|\r\n)\d*[A-P](?::[^\r\n>]*)?>$/.test(m.text(from));
};
// A card that won't mount stops at the diagnostic prompt instead, "R retry> "
// since KS36b dropped the header's dump (KE-172).
const atDiag = () => {
  m.pumpInput();
  return m.waitingForInput() && /retry> $/.test(m.text(0)) && !(m.pending?.length);
};
const settled = () => (sdImage ? atPrompt(0)() : false) || atDiag();
m.runUntil(settled, LIMIT, "the first prompt");

for (const line of lines) {
  const from = m.output.length;
  const via = m.videoConsole() ? "matrix" : "serial";
  const diag = atDiag();
  const wait = () => m.runUntil(diag ? () => m.output.length > from && atDiag() || atPrompt(from)() : atPrompt(from), LIMIT, `the prompt after ${line}`);
  if (line === "@reset") {
    m.reset();
    const at = m.output.length;
    m.runUntil(() => (atPrompt(at)() || atDiag()), LIMIT, "the prompt after reset");
  } else if (line.startsWith("@run ")) {
    const end = m.cycles + Number(line.slice(5)) * 1_000_000;
    m.runUntil(() => m.cycles >= end, LIMIT, line);
  } else if (line.startsWith("@start ")) {
    m.enqueueInput(`${line.slice(7)}\r`, via);
    m.runUntil(() => (m.pumpInput(), !m.pending?.length), LIMIT, line);
    const end = m.cycles + 50_000_000;
    m.runUntil(() => m.cycles >= end, LIMIT, line);
  } else if (/^@fn \d$/.test(line) || /^@arrow [UDLR]+$/.test(line)) {
    if (!m.videoConsole()) throw new Error(`${line}: the matrix keyboard needs --board vdp, both, glcd or lcd`);
    if (line.startsWith("@fn ")) {
      const c = getMatrixCombosForAscii(line.charCodeAt(4)).find((x) => !x.modifier && !x.capsLock);
      m.enqueueKey(c.row * 8 + c.col, 2); // Fn is matrix key 2.
    } else {
      for (const k of line.slice(7)) m.enqueueKey({ U: 3, D: 4, L: 5, R: 6 }[k]);
    }
    finishKeys(line, line.startsWith("@arrow ") && line.length > 8);
  } else if (line.startsWith("@press ")) {
    m.enqueueInput(line.slice(7), via);
    finishKeys(line);
  } else if (line.startsWith("@key ")) {
    m.enqueueInput(line.slice(5), via);
    wait();
  } else if (/^\^[A-Z]$/.test(line)) {
    m.enqueueInput(String.fromCharCode(line.charCodeAt(1) - 64), via);
    wait();
  } else if (diag) {
    m.enqueueInput(line, via);
    wait();
  } else {
    m.enqueueInput(`${line}\r`, via);
    wait();
  }
}

const text = opt.serial ? m.serialText(0) : m.text(0);
// A lone CR returns to the start of the line, as on a terminal: what follows
// it overwrites what was there, so [more] and its erasure leave nothing.
const shown = text
  .split("\r\n")
  .join("\n")
  .split("\n")
  .map((line) =>
    line.split("\r").reduce((cells, part) => {
      const out = cells.split("");
      for (let i = 0; i < part.length; i += 1) out[i] = part[i];
      return out.join("");
    }, ""),
  )
  .join("\n");
process.stdout.write(shown.replace(/^\n/, ""));
process.stdout.write("\n");
if (opt.lcd) {
  const lcd = m.tec1g.state.lcdCtrl.lcd;
  console.log("--- LCD");
  for (let r = 0; r < 4; r += 1) console.log(String.fromCharCode(...lcd.slice(r * 20, r * 20 + 20)).trimEnd());
}
if (opt.screen) {
  console.log("--- screen");
  // The VDP's columns are the ROM's console's, at VDWID, which CON CRT 40
  // or 32 sets (KE-189); 0 without a VDP.
  const on = m.consoleDisplay();
  const rows = on === "lcd" ? m.lcdScreen() : on === "glcd" ? m.glcdScreen() : m.screen(m.read(m.sym("VWID")) || 80);
  console.log(rows.map((r) => r.trimEnd()).join("\n").replace(/\n+$/, ""));
}
