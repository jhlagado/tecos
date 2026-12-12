// GLCD.SVC's console (KD-488; the ROM's GLCD console before it, KD-485, and
// GLCD.SVC before that): over the stack census's workload and CONOUT.COM, the
// ST7920's graphics RAM equals what b025dbb's driver in EXPAND 1 drew
// (test/glcd-screens.json); GLCD.SVC takes its four pages below the shell; a
// program on the CCP stack can call the BIOS's CONOUT within the declared
// caller-stack space; UNLOAD takes the shell and GLCD.SVC and gives the console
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
import { callTimes, runLine } from "./lib/call-time.mjs";
import { GLCD_SYMBOLS, ROOT, TEST_CLOCK, program, romFor, standardCard, volume, withDisplay, withShell } from "./lib/fixtures.mjs";

const referenceBytes = readFileSync(resolve(ROOT, "test/glcd-screens.json"));
assert.equal(createHash("sha256").update(referenceBytes).digest("hex"),"70929e904a126ff020c33043f151522038cc79b973809073ecfca9d33f405ff4","the historical command list and oracle, with the DIR, PUT, navigation and editing screens retaken");
const REF = JSON.parse(referenceBytes);
const PROGRAMS = ["probe", "term", "insdel", "region", "flip", "vidmode", "conout", "fill", "put"];
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);

async function card() {
  const image = standardCard([{ geometry: "G1M", label: "ARCHIVE", mount: "C", readOnly: true }]);
  const a = volume(image, "A");
  for (const n of PROGRAMS) a.write(`${n.toUpperCase()}.COM`, (await program(n)).bytes);
  a.write("DATA.BIN", new Uint8Array(20000).map((_, i) => i & 0xff));
  a.write("LINES.TXT", Buffer.from(Array.from({ length: 30 }, (_, i) => `line ${i + 1}\r\n`).join("") + "\x1a", "latin1"));
  // The shell, as on the starter card: the workload's COPY and [more] are its.
  // withDisplay adds GLCD.SVC and its line after the shell's.
  return withDisplay(withShell(image), { matrix: true, display: "glcd" });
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
function glcdSym(m, name) {
  const table = word(m, m.sym("GLVEC"));
  assert.equal(table & 0xff, GLCD_SYMBOLS.VTAB, "GLCD.SVC's table where its build put it");
  return (table & 0xff00) + GLCD_SYMBOLS[name];
}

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
function watch(m) {
  const entry = word(m, 1) + 9, privateEntry = m.sym("BCONOUT");
  assert.equal(entry, m.sym("RAMBIOS") + 12, "the program's live CONOUT table slot");
  assert.equal(m.read(entry), 0xc3, "the BIOS slot remains an actual jump");
  const [base, top] = [m.sym("STKBASE"), m.sym("STKTOP")];
  const [ccpBase, ccpTop] = [m.sym("CSTKBAS"), m.sym("CSTKTOP")];
  const apiRet = m.symbols.get("HKAPIRET"), nativeWrapper = m.symbols.get("HKBI4");
  if (nativeWrapper !== undefined) {
    const enter = m.sym("HKBENTER");
    if (privateEntry === nativeWrapper + 3) {
      assert.deepEqual(Array.from({ length: 3 }, (_, i) => m.read(nativeWrapper + i)), [0xcd, enter & 255, enter >> 8], "the native entry falls straight into the functional handler");
    } else {
      assert.deepEqual(Array.from({ length: 6 }, (_, i) => m.read(nativeWrapper + i)), [0xcd, enter & 255, enter >> 8, 0xc3, privateEntry & 255, privateEntry >> 8], "the historical native wrapper is bound to this map");
    }
  }
  let program = 0, bdosLow = top, active = null, legacyActive = null;
  const calls = [], legacy = { entries: 0, completed: 0, program: 0 };
  let entries = 0;
  const step = m.step.bind(m);
  m.step = () => {
    const r = step(), pc = m.pc, sp = m.cpu.cpu.sp & 0xffff;
    // Preserve the former private-body observer as a separately reported
    // control; its zero result cannot stand in for real caller samples.
    if (!legacyActive && pc === privateEntry && word(m, sp) < 0x8000) {
      legacy.entries++;
      legacyActive = { sp0: sp, ret: word(m, sp), min: sp };
    } else if (legacyActive) {
      legacyActive.min = Math.min(legacyActive.min, sp);
      if (pc === legacyActive.ret && sp === legacyActive.sp0 + 2) {
        legacy.completed++; legacy.program = Math.max(legacy.program, legacyActive.sp0 + 2 - legacyActive.min); legacyActive = null;
      }
    }
    if (!active && pc === entry && word(m, sp) >= 0x100 && word(m, sp) < 0x8000) {
      assert.ok(m.classicBankIn);
      const depth = m.symbols.has("HKDEP") ? m.read(m.sym("HKDEP")) : null;
      const busy = m.symbols.has("HKBUSY") ? m.read(m.sym("HKBUSY")) : null;
      const target = word(m, entry + 1);
      active = { command: m.glcdWorkloadCommand, sp0: sp, ret: word(m, sp), min: sp, depth, busy, target, root: target === nativeWrapper && depth === 0 && busy === 0, privateVisits: [], wrapped: false, apiReturned: false, onCcpStack: sp >= ccpBase && sp < ccpTop };
      entries++;
    } else if (active) {
      active.min = Math.min(active.min, sp);
      if (pc === privateEntry && active.root) {
        assert.ok(m.classicBankIn);
        const visit = { sp, returnPC: word(m, sp), savedCaller: word(m, m.sym("APIRTPC")), depth: m.read(m.sym("HKDEP")), busy: m.read(m.sym("HKBUSY")) };
        visit.functional = sp === active.sp0 && visit.returnPC === apiRet;
        active.privateVisits.push(visit);
        if (visit.functional) {
          active.handlerReturn = visit.returnPC; active.savedCaller = visit.savedCaller;
          assert.equal(active.savedCaller, active.ret);
          assert.deepEqual([visit.depth, visit.busy], [1, 0]);
          active.wrapped = true;
        }
      }
      if (pc === apiRet && active.root) {
        assert.ok(m.classicBankIn); assert.equal(sp, active.sp0 + 2);
        assert.equal(word(m, m.sym("APIRTPC")), active.ret); active.apiReturned = true;
      }
      if (pc === active.ret && sp === active.sp0 + 2) {
        assert.ok(m.classicBankIn);
        if (active.root) {
          assert.ok(active.wrapped && active.apiReturned);
          assert.deepEqual([m.read(m.sym("HKDEP")), m.read(m.sym("HKBUSY"))], [0, 0]);
          assert.equal(word(m, active.sp0), active.ret, "the original caller return slot is restored");
        }
        if (active.onCcpStack) assert.ok(active.min >= ccpBase, "the actual caller never descends below its CCP stack allocation");
        active.used = active.sp0 + 2 - active.min;
        program = Math.max(program, active.used); calls.push(active); active = null;
      }
    }
    return r;
  };
  const write = m.cpu.hardware.memWrite;
  m.cpu.hardware.memWrite = (addr, value) => {
    const pc = m.cpu.cpu.pc;
    const ldir = (m.read(pc) === 0xed && m.read(pc + 1) === 0xb0) || (m.read(pc - 1) === 0xed && m.read(pc) === 0xb0);
    if (!ldir && addr >= base && addr < top) bdosLow = Math.min(bdosLow, addr);
    write(addr, value);
  };
  return () => ({ program, entries, completed: calls.length, active: active !== null, calls, legacy, bdos: { reserved: top - base, deepest: top - bdosLow } });
}

async function workloadRun({ historicalFont = false } = {}) {
  const m = await board({ historicalFont });
  const depths = watch(m);
  const bdosVector = word(m, 6);
  const screens = REF.screens.map(({ line }) => {
    run(m, line);
    const gdram = createHash("sha256").update(Uint8Array.from(m.tec1g.state.display.glcdCtrl.glcd)).digest("hex").slice(0, 16);
    return { line, gdram };
  });
  return { m, bdosVector, screens, depths: depths() };
}

const workload = workloadRun(); // production input for TPA/CONOUT-stack readings

test("GLCD.SVC's console draws every screen of the workload as the driver did, byte for byte", { timeout: 1_800_000 }, async () => {
  const {rom:selected}=romFor(),before=Buffer.from(selected);
  const original=readFileSync(resolve(ROOT,"format/font-original.bin")),probe={sym:()=>0,cpu:{cpu:{}}};
  assert.throws(()=>substituteHistoricalFont(probe,undefined),/original font required/);
  const wrongOriginal=Buffer.from(original);wrongOriginal[0]^=8;
  assert.throws(()=>substituteHistoricalFont(probe,wrongOriginal),/original font identity/);
  assert.throws(()=>substituteHistoricalFont(probe,original.subarray(0,384)),/original font size/);
  const { m, screens } = await workloadRun({ historicalFont: true });
  assert.equal(m.historicalFont, true);
  assert.ok(m.glyphCalls() > 0, "the GLCD's glyphs came from the original font");
  assert.deepEqual(Buffer.from(romFor().rom), before, "the production ROM unchanged");
  assert.deepEqual(screens, REF.screens, `historical-font input: the ST7920's graphics RAM against ${REF.from}'s driver`);
  assert.deepEqual(m.violations, []);
});

test("on a GLCD board GLCD.SVC takes four pages below the shell, and on a serial board none", { timeout: 1_800_000 }, async () => {
  const { m, bdosVector } = await workload;
  assert.equal(m.historicalFont, false, "TPA reading uses production font");
  // The five-page shell (eight before KD-494, nine before ABI 6.2, eleven
  // before ABI 5.6) below the stub's page, and GLCD.SVC's four below it: none
  // while the GLCD's console was the ROM's (KD-485), four again since it left
  // (KD-488).
  const stub = word(m, m.sym("STUBAD"));
  assert.equal(bdosVector, ((stub >> 8) - 5 - 4) << 8);
  assert.equal(bdosVector + 0x400, word(await board({ matrix: false }), 6), "the same card on a serial board, GLCD.SVC refused quietly");
});

test("a program on the CCP stack calls CONOUT directly in what the stack leaves it, CCPSTN less the return word, and the BDOS stack keeps a quarter free", { timeout: 1_800_000 }, async (t) => {
  const { m, depths } = await workload;
  assert.equal(m.historicalFont, false, "CONOUT stack reading uses production font");
  const free = m.sym("CSTKTOP") - 2 - m.sym("CSTKBAS");
  assert.equal(free, m.sym("CCPSTN") - 2, "the stack is CCPSTN, less the return word");
  assert.ok(depths.entries > 0); assert.equal(depths.completed, depths.entries); assert.equal(depths.active, false);
  assert.ok(depths.calls.some(c => c.command?.trim().toUpperCase() === "CONOUT" && c.onCcpStack && c.root && c.wrapped && c.apiReturned), "CONOUT.COM makes a real root call on the CCP stack");
  assert.ok(depths.program > 0 && depths.program <= free, `CONOUT took ${depths.program} bytes of a program's ${free}`);
  t.diagnostic(JSON.stringify(depths));
  const { reserved, deepest } = depths.bdos;
  assert.ok((reserved - deepest) * 4 >= reserved, `the BDOS stack used ${deepest} of ${reserved}`);
});

test("UNLOAD takes the shell and GLCD.SVC and gives the console back to the ROM's LCD, the TPA back to the stub, and output then reaches the LCD", async () => {
  const m = await board();
  run(m, "CONOUT\r");
  for (const left of [m.read(m.sym("GLVEC") + 1) + 4, 0]) { // GLCD.SVC first, the lowest, then the shell
    m.mark = m.output.length;
    m.type("UNLOAD\r");
    m.runUntil(() => m.waitingForInput() && m.read(m.sym("SVCHEAD")) === (left & 0xff) && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 50_000_000, "the prompt after UNLOAD");
  }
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

// FL-11, FL-12 and FL-14 (Origo KD-436): GLCD.SVC drew a word's glyphs at a
// time through TN_GLYPH; the ROM's GLCD console (KD-485) drew them through
// FNTGLY, and was held to the same times; GLCD.SVC again (KD-488) keeps that
// console's code and draws through TN_GLYPH. At 782b007, from the table: a
// character 34,354 T, a row of text 174,161 T.
test("GLCD.SVC's console's time: a character no slower than from the table, a row within 210,000 T, a row of 21 # within 215,000", { timeout: 1_800_000 }, async (t) => {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("LINES.TXT", Buffer.from(Array.from({ length: 30 }, (_, i) => `line ${i + 1} of the text file\r\n`).join("") + "\x1a", "latin1"));
  a.write("HASH.TXT", Buffer.from(Array.from({ length: 12 }, () => `${"#".repeat(21)}\r\n`).join("") + "\x1a", "latin1"));
  withDisplay(withShell(image), { matrix: true, display: "glcd" }); // TYPE is the shell's
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, matrix: true, glcd: true });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready() && m.consoleDisplay() === "glcd", 200_000_000, "the first input request");
  assert.equal(m.read(m.sym("CONMOD")), 3, "GLCD.SVC's console");
  const [putAt, rowAt] = [glcdSym(m, "GLCPUT"), glcdSym(m, "GLCROW")];
  const put = callTimes(m, () => putAt);
  const row = callTimes(m, () => rowAt);
  runLine(m, "TYPE LINES.TXT");
  const mean = put.reduce((x, y) => x + y, 0) / put.length;
  assert.ok(put.length > 700 && mean <= 34_354, `${put.length} characters, mean ${Math.round(mean)} T`);
  assert.ok(row.length > 390 && Math.max(...row) <= 210_000, `${row.length} rows of text, at most ${Math.max(...row)} T`);
  t.diagnostic(`measured: ${row.length} rows of text, at most ${Math.max(...row)} T`);
  row.length = 0;
  runLine(m, "TYPE HASH.TXT");
  t.diagnostic(`measured: rows of 21 #, at most ${Math.max(...row)} T`);
  assert.ok(row.length > 0 && Math.max(...row) <= 215_000, `rows of #, at most ${Math.max(...row)} T`);
  t.diagnostic(`measured: ${put.length} characters, mean ${Math.round(mean)} T`);
});
