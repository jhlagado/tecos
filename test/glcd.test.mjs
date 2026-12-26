// GLCD.SVC's console (KD-488; the ROM's GLCD console before it, KD-485, and
// GLCD.SVC before that): over the stack census's workload and CONOUT.COM, the
// ST7920's graphics RAM equals what b025dbb's driver in EXPAND 1 drew
// (test/glcd-screens.json); GLCD.SVC takes its four pages below the stub; a
// program on the CCP stack can call the BIOS's CONOUT within the declared
// caller-stack space; UNLOAD takes GLCD.SVC and gives the console
// back to the ROM's LCD. Emulator evidence.
// The screens that show a write to a read-only volume were retaken: it came to say R/O.
// Every screen was retaken when the shell's prompt came to name the drive's
// volume and its DIR to list sizes; the commands are the same.
// The two screens that show DIR B:'s rows were retaken when DIR came to print
// the name and type together; the other eighteen are as they were.
// When SAVE left the ROM, PUT.COM took its place in the two commands that
// write a file, and the five screens after PUT 4 S.COM, TYPE S.COM, ERA S.COM,
// PUT 1 C:X.COM and DIR E: were retaken; the other fifteen are as they were.
// The three editing screens were retaken when buffered input began ignoring
// navigation. Matrix 05h and 03h mean left and up, not Ctrl-E and Ctrl-C.
// Their old screens included the cursor corruption. The other seventeen stay.
// Up recalls history; Down restores empty input before its pixel capture.
// When the ROM's editor came to move the cursor with Left and to drop ^U and
// ^R, the editing line became ABC, two backspaces, XYZ, Left and Q, which
// makes AXYQZ, and its screen, its recall's and PUT 1 C:X.COM's, which still
// shows it, were retaken; the other seventeen stay.
// KS48 keeps this historical oracle on its original-font input. Only the
// historical pixel workload serves the original font's rows at FNTGLY, the
// ROM's one reader of its packed font. So this oracle checks the driver
// against the font contract; hwsvc.test.mjs covers the ROM's unpacker.
// Other GLCD tests and Compact
// alias/rendering tests use the unmodified production ROM.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { Machine } from "./lib/machine.mjs";
import { lineCount, linePos, lineText } from "./lib/line.mjs";
import {substituteHistoricalFont} from "./lib/historical-font.mjs";
import { ROOT, TEST_CLOCK, program, romFor, standardCard, volume, withDisplay } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";

const referenceBytes = readFileSync(resolve(ROOT, "test/glcd-screens.json"));
assert.equal(createHash("sha256").update(referenceBytes).digest("hex"),"70929e904a126ff020c33043f151522038cc79b973809073ecfca9d33f405ff4","the historical command list and oracle, with the DIR, PUT, navigation and editing screens retaken");
const PROGRAMS = ["probe", "term", "insdel", "region", "flip", "vidmode", "conout", "fill", "put"];
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);

async function card() {
  const image = standardCard([{ geometry: "G2M", label: "ARCHIVE", mount: "C", readOnly: true }]);
  const a = volume(image, "A");
  for (const n of PROGRAMS) a.write(`${n.toUpperCase()}.COM`, (await program(n)).bytes);
  a.write("DATA.BIN", new Uint8Array(20000).map((_, i) => i & 0xff));
  a.write("LINES.TXT", Buffer.from(Array.from({ length: 30 }, (_, i) => `line ${i + 1}\r\n`).join("") + "\x1a", "latin1"));
  // The shell, as on the starter card: the workload's COPY and [more] are its.
  // withDisplay adds GLCD.SVC and its line after the shell's.
  return withDisplay(withTransient(image), { matrix: true, display: "glcd" });
}

/** A GLCD board at its first prompt on GLCD.SVC's console; or, with matrix
 *  false, a serial board on the same card, where GLCD.SVC passes quietly. */
async function board({ matrix = true, historicalFont = false } = {}) {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: await card(), clock: TEST_CLOCK, matrix, glcd: true });
  if (historicalFont) m.glyphCalls = substituteHistoricalFont(m, readFileSync(resolve(ROOT, "format/font-original.bin")));
  m.historicalFont = historicalFont;
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready() && (!matrix || m.consoleDisplay() === "glcd"), 400_000_000, "the first input request");
  return m;
}

/** The address of GLCD.SVC's symbol NAME on M, from the page its table is in. */

/** Settle at character input, after echo and its incidental status polls. */
function heldInput(m) {
  const first = m.sym("CINMX"), last = m.sym("CINME");
  m.runUntil(() => m.pc >= first && m.pc < last, 50_000_000, "buffered character input");
}

/** Left moves the cursor back one byte and changes neither the line nor its count. */
function leftArrow(m, key) {
  heldInput(m);
  const state = () => ({ count: lineCount(m), text: lineText(m), pos: linePos(m), col: m.read(m.sym("VCOL")) });
  const before = state();
  m.type(key);
  heldInput(m);
  assert.deepEqual(state(), { ...before, pos: before.pos - 1, col: before.col - 1 }, "Left: the cursor back one");
}

/** Type a line and run to the prompt, answering [more] or an error's key. */
function run(m, line) {
  m.glcdWorkloadCommand = line;
  m.mark = m.output.length;
  if (line === "ABC\b\bXYZ\x05Q\r") {
    m.type("ABC\b\bXYZ");
    leftArrow(m, "\x05"); // the matrix's Left
    m.type("Q\r");
  } else if (line === "\x03") {
    heldInput(m);
    const position = [m.read(m.sym("VROW")), m.read(m.sym("VCOL"))];
    m.type(line); heldInput(m);
    assert.equal(lineText(m), "AXYQZ", "up recalls the preceding command, Q put in before Z");
    m.type("\x04"); heldInput(m);
    assert.equal(lineText(m), "", "down passes the newest history entry");
    assert.deepEqual([m.read(m.sym("VROW")), m.read(m.sym("VCOL"))], position);
    return;
  } else m.type(line);
  const prompt = /\r\n[A-P](:\S*)?>$/;
  let seen = -1;
  for (let i = 0; i < 400; i += 1) {
    const end = m.cycles + 20_000_000;
    m.runUntil(() => m.cycles >= end || (m.waitingForInput() && prompt.test(m.text(m.mark))), 30_000_000, line);
    const t = m.text(m.mark);
    if (prompt.test(t) && m.waitingForInput()) return;
    if (m.output.length === seen && m.waitingForInput()) m.type(/\[more\]$/.test(t) ? " " : "\r");
    seen = m.output.length;
  }
  throw new Error(`no prompt after ${JSON.stringify(line)}`);
}

/**
 * The deepest BIOS CONOUT call made by a program (its return address in the
 * TPA): the caller's SP before the CALL less the lowest SP during it, so the
 * return address counts. And the lowest address written in the BDOS stack.
 */

 // production input for TPA/CONOUT-stack readings

test("UNLOAD takes GLCD.SVC and gives the console back to the ROM's LCD, the TPA back to the stub, and output then reaches the LCD", async () => {
  const m = await board();
  run(m, "CONOUT\r");
  m.mark = m.output.length;
  m.type("UNLOAD\r");
  m.runUntil(() => m.waitingForInput() && m.read(m.sym("SVCHEAD")) === 0 && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 50_000_000, "the prompt after UNLOAD");
  assert.equal(word(m, 6), word(m, m.sym("STUBAD")), "nothing resident");
  assert.deepEqual([m.read(3) & 3, m.read(m.sym("CONMOD")), word(m, m.sym("GLVEC")), m.consoleDisplay()], [3, 3, 0, "lcd"], "the LCD the console, UC1:");
  const s0 = m.serialText().length;
  m.mark = m.output.length;
  m.type("FILL\r"); // HALT over the freed pages, then a line through the BDOS
  m.runUntil(() => m.text(m.mark).includes("FILLED") && m.waitingForInput(), 60_000_000, "FILL's line");
  assert.ok(m.lcdScreen().some((row) => row.includes("FILLED")), "on the LCD");
  assert.equal(m.serialText().slice(s0), "", "and not on serial");
  assert.deepEqual(m.violations, []);
});

test("a GLCD that stops coming ready is sent nothing: GLCC and GLCDW drop a byte once the busy flag never clears (KE-198)", async () => {
  const m = await board();
  const hw = m.cpu.hardware;
  const { ioRead, ioWrite } = hw;
  const glcdPort = (port) => (port & 0xff) === 0x07 || (port & 0xff) === 0x87;
  let stuck = false;
  let sent = 0;
  hw.ioRead = (port) => (stuck && glcdPort(port) ? 0xff : ioRead(port));
  hw.ioWrite = (port, value) => {
    if (glcdPort(port)) sent += 1;
    return ioWrite(port, value);
  };
  run(m, "\r");
  assert.ok(sent > 0, "a ready GLCD is sent the prompt");
  stuck = true;
  sent = 0;
  run(m, "\r");
  assert.equal(sent, 0, "a GLCD stuck busy is sent no byte");
  assert.deepEqual(m.violations, []);
});

