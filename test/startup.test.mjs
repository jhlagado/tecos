// A:STARTUP.CMD at cold boot: the ROM runs every line, with or without
// SHELL.SVC, the keypad's skip, and a card with VDP.SVC on boards with and
// without a VDP. The lines with no shell are tested at the end. Emulator
// evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve } from "node:path";
import { makeSvc } from "../tools/lib/svc.mjs";
import { SHELL_COM } from "./lib/transient.mjs";
import { Machine } from "./lib/machine.mjs";
import { ABI, GLCD_SVC, VDP_SVC, MARKS, ROOT, SHELL_SVC, TEST_CLOCK, marked, program, romFor, standardCard, startupFile, volume } from "./lib/fixtures.mjs";

/** A machine at reset with FILES on A:; with SHELL, SHELL.SVC there and first in STARTUP.CMD. */
function start(files, { key = false, shell = false, rom, ...opts } = {}) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("HELLO.TXT", Buffer.from("hello\r\n\x1a", "latin1"));
  for (const [name, bytes] of Object.entries({ ...MARKS, ...files })) a.write(name, bytes);
  if (shell) {
    a.write("SHELL.SVC", SHELL_SVC);
    a.write("STARTUP.CMD", Buffer.concat([Buffer.from("SHELL.SVC\r\n", "latin1"), Buffer.from(files["STARTUP.CMD"] ?? "\x1a")]));
  }
  if (rom) {
    const m = new Machine({ ...rom, sdImage: image, clock: TEST_CLOCK, ...opts });
    if (key) m.tec1g.applyKeySilent(0x01, true);
    return m;
  }
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, ...opts });
  if (key) m.tec1g.applyKeySilent(0x01, true);
  return m;
}
// A listing of one name from the bare prompt, by SHELL.COM's DIR run by name, and its row.
const LIST = "A:SHELL.COM DIR /W HELLO.TXT";
const LISTED = /\r\n\r\nHELLO\.TXT\r\n/;
const prompt = (m, max = 400_000_000) => m.runUntil(() => m.ready() && /[A-P](:\S*)?>$/.test(m.text(0)), max, "a usable prompt");

test("each line runs, echoed, and a failing one prints its message; a warm boot doesn't run the file", () => {
  const m = start({ "STARTUP.CMD": startupFile("NOSUCH", "", "TYPE 3", "TYPE HELLO.TXT") }, { shell: true });
  prompt(m);
  const text = m.text(0);
  assert.match(text, /A(:\S*)?>NOSUCH\r\r\nNOSUCH\?/);
  assert.match(text, /A(:\S*)?>TYPE HELLO.TXT\r\r\n/);
  assert.equal(marked(m), 3);
  const mark = m.output.length;
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.waitingForInput() && /[A-P](:\S*)?>$/.test(m.text(mark)), 200_000_000, "warm boot");
  assert.doesNotMatch(m.text(mark), /TYPE/);
});

test("a file with no lines, and no file, reach the prompt; a file over one record runs every line", () => {
  prompt(start({ "STARTUP.CMD": new Uint8Array(0) }));
  prompt(start({}));
  const m = start({ "STARTUP.CMD": Buffer.from("ECHO #1\r\n".repeat(60) + "ECHO #2\r\n\x1a", "latin1") });
  prompt(m);
  assert.equal((m.text(0).match(/^#1\r$/gm) ?? []).length, 60, "with no shell, the ROM runs every line");
  assert.equal(marked(m), 2);
});

test("a key held through reset skips the file: a hanging INIT reaches a prompt, and with no key it hangs", async () => {
  const defs = { VECAT: 8, FLAGS: 1, XTRA: 0, STKB: 0, STKI: 0, STKC: 0, DEPTH: 0, HOOKAT: 10, CHAINB: 1, HDRNAME: '"HANG    "', RECNAME: '"HANG    "', RECVER: 1 };
  for (const v of ["V_FAIL", "V_PROBE", "V_LOAD", "V_UNL", "V_GLVEC", "V_HOOK", "V_HOOKFL", "V_VEC", "V_VECX", "V_VECFL", "V_CHI", "V_CHR", "V_CHN", "V_WB", "V_REMWB", "V_STK", "V_DEP", "V_WILD", "V_LINK", "V_CYCLE", "V_TABLE", "V_NONE", "V_REFUSE", "V_LATE", "V_END", "V_CHAIN", "V_REMWIN", "V_LONG", "V_TWO"]) defs[v] = 0;
  defs.V_HANG = 1;
  const { file } = await makeSvc(resolve(ROOT, "test/programs/svcdemo.asm"), { defs, work: resolve(ROOT, "build/svc") });
  const files = { "HANG.SVC": file, "STARTUP.CMD": startupFile("HANG.SVC") };
  const held = start(files, { key: true });
  prompt(held);
  assert.equal(held.read(held.sym("SVCHEAD")), 0);
  const free = start(files);
  assert.throws(() => prompt(free, 60_000_000));
  assert.ok(free.pc < 0xc000, "in the service");
});

// Both entry paths execute the same position-independent input poll.
const keyBoot = await makeSvc(resolve(ROOT, "test/programs/keyboot.asm"), { work: resolve(ROOT, "build/svc") });
const keyBootCom = keyBoot.file.subarray(keyBoot.symbols.INIT, keyBoot.symbols.REMOVE);
const wordAt = (m, at) => m.read(at) | m.read(at + 1) << 8;

function promptInput(m) {
  const wait = m.sym(m.videoConsole() ? "CINMX" : "CINLP");
  m.runUntil(() => m.ready() && m.pc === wait, 100_000_000, "the prompt waiting for another key");
}

for (const [entry, matrix, cold] of [
  ["startup service", false, false],
  ["startup service", true, false],
  ["COM", false, false],
  ["COM", false, true],
]) {
  test(`${entry} with a buffered ${matrix ? "matrix" : "serial"} key at ${cold ? "cold reset" : "warm boot"}`, () => {
    const service = entry === "startup service";
    const files = service
      ? { "KEYBOOT.SVC": keyBoot.file, "STARTUP.CMD": startupFile("KEYBOOT.SVC") }
      : { "KEYBOOT.COM": keyBootCom };
    const m = start(files, { matrix, tms: matrix });
    if (!service) {
      promptInput(m);
      m.type("keyboot\r");
    }
    m.runUntil(() => m.pc === m.sym("FNSTAT"), 100_000_000, "KEYBOOT's BDOS 11 poll");
    const committedTop = wordAt(m, m.sym("PZTOP"));
    if (service) {
      assert.notEqual(m.read(m.sym("SVCBSY")), 0);
      assert.ok(wordAt(m, 6) < committedTop, "the service is staged for INIT");
    }
    if (matrix) {
      m.tec1g.applyMatrixKey(0, 0, true); // Shift+B
      m.tec1g.applyMatrixKey(4, 5, true);
    } else {
      m.tec1g.queueSerial([0x42]);
    }
    m.runUntil(() => m.pc === 0, 100_000_000, "the guest's jump to page zero");
    assert.equal(m.read(m.sym("PENDING")), 1);
    assert.equal(m.read(m.sym("PENDCHR")), 0x42);
    if (matrix) {
      m.tec1g.applyMatrixKey(4, 5, false);
      m.tec1g.applyMatrixKey(0, 0, false);
    }
    if (cold) m.reset();
    promptInput(m);
    assert.equal(wordAt(m, 6), committedTop);
    assert.equal(m.read(m.sym("SVCBSY")), 0);
    assert.equal(m.read(m.sym("SVCHEAD")), 0);
    assert.equal(m.read(m.sym("PENDING")), 0);
    assert.equal(m.read(m.sym("CMDLEN")), cold ? 0 : 1);
    if (cold) assert.equal(m.read(m.sym("PENDCHR")), 0);
    if (!cold) {
      assert.equal(m.read(m.sym("CMDBUF") + 2), 0x42);
      m.type(":\r");
      promptInput(m);
      assert.equal(m.read(4) & 15, 1, "the buffered B completed the drive command");
      assert.equal(m.read(m.sym("CMDLEN")), 0, "the key was consumed once");
    }
    assert.deepEqual(m.violations, []);
  });
}

test("a warm boot with no buffered key leaves the new command line empty", () => {
  const m = start({ "CLEAN.COM": Uint8Array.of(0xc9) });
  promptInput(m);
  m.type("clean\r");
  m.runUntil(() => m.pc === 0x100, 100_000_000, "CLEAN.COM entry");
  assert.equal(m.read(m.sym("PENDING")), 0);
  promptInput(m);
  assert.equal(m.read(m.sym("CMDLEN")), 0);
  assert.deepEqual(m.violations, []);
});

for (const [name, opts, lines, said, mode, why] of [
  ["no VDP", { matrix: true, glcd: false }, ["VDP.SVC"], false, 3, "quietly, the device absent (KD-173), the ROM's LCD console kept"],
  ["no matrix keyboard", { tms: true }, ["VDP.SVC"], true, 0, "saying so"],
  ["GLCD.SVC's console", { tms: true, matrix: true, glcd: true, shell: true }, ["GLCD.SVC", "VDP.SVC"], false, 3, "quietly, the GLCD's UC1: in effect (KD-488)"],
]) {
  test(`a machine with ${name} refuses VDP.SVC from the file, ${why}, and the prompt follows`, () => {
    const m = start({ "VDP.SVC": VDP_SVC, "GLCD.SVC": GLCD_SVC, "STARTUP.CMD": startupFile(...lines) }, opts);
    prompt(m);
    assert.equal(/VDP\.SVC\?/.test(m.text(0)), said);
    assert.equal(m.read(m.sym("SVCRC")), 1, "INIT ran and refused");
    assert.equal(m.read(m.sym("VDVEC") + 1), 0, "no VDP table");
    if (!opts.shell) assert.equal(m.read(m.sym("SVCHEAD")), 0);
    assert.equal(m.read(3) & 3, mode, mode ? "UC1:" : "TTY:");
    if (opts.glcd) assert.equal(m.consoleDisplay(), "glcd");
  });
}

test("a quiet line for an absent device is followed by an & piece that runs, and the same line typed says NAME? (KD-173)", () => {
  const m = start({ "VDP.SVC": VDP_SVC, "STARTUP.CMD": startupFile("VDP.SVC &TYPE 3") }, { matrix: true, glcd: false, shell: true });
  prompt(m);
  assert.doesNotMatch(m.text(0), /VDP\.SVC\?/);
  assert.equal(marked(m), 3, "the & piece ran: the code stayed 0");
  assert.match(m.command("VDP.SVC"), /VDP\.SVC\?/, "typed: said");
  m.command("TYPE 0");
  assert.match(m.command("VDP.SVC &TYPE 5"), /VDP\.SVC\?/);
  assert.equal(marked(m), 0, "typed: a failure, so its & piece goes");
});

test("on a serial board, with no VDP console, a width from the file is quiet and its & piece runs; typed, it says the width? (KE-191)", () => {
  const m = start({ "STARTUP.CMD": startupFile("CON VDP 32 &TYPE 3", "CON CRT 40") }, { shell: true });
  prompt(m);
  assert.doesNotMatch(m.text(0), /\d\d\?/, "nothing said at boot");
  assert.equal(marked(m), 3, "the & piece ran: the code stayed 0");
  assert.equal(m.read(3) & 3, 0, "TTY: kept");
  assert.match(m.command("CON VDP 32"), /\r\n32\?\r\n/, "typed: refused");
  m.command("TYPE 0");
  assert.match(m.command("CON CRT 40 &TYPE 5"), /\r\n40\?\r\n/);
  assert.equal(marked(m), 0, "typed: a failure, so its & piece goes");
});

test("a line from the file whose service fails for another cause, or has no file, still says so, and its & piece goes", async () => {
  const defs = { VECAT: 8, FLAGS: 1, XTRA: 0, STKB: 0, STKI: 0, STKC: 0, DEPTH: 0, HOOKAT: 10, CHAINB: 1, HDRNAME: '"FAIL    "', RECNAME: '"FAIL    "', RECVER: 1 };
  for (const v of ["V_PROBE", "V_LOAD", "V_UNL", "V_GLVEC", "V_HOOK", "V_HOOKFL", "V_VEC", "V_VECX", "V_VECFL", "V_CHI", "V_CHR", "V_CHN", "V_WB", "V_REMWB", "V_STK", "V_DEP", "V_WILD", "V_LINK", "V_CYCLE", "V_TABLE", "V_NONE", "V_REFUSE", "V_LATE", "V_END", "V_CHAIN", "V_REMWIN", "V_LONG", "V_TWO", "V_HANG"]) defs[v] = 0;
  defs.V_FAIL = 1;
  const { file } = await makeSvc(resolve(ROOT, "test/programs/svcdemo.asm"), { defs, work: resolve(ROOT, "build/svc") });
  for (const line of ["FAIL.SVC", "NONE.SVC"]) {
    const m = start({ "FAIL.SVC": file, "STARTUP.CMD": startupFile(`${line} &TYPE 3`) }, { shell: true });
    prompt(m);
    assert.match(m.text(0), new RegExp(`${line.replace(".", "\\.")}\\?`), line);
    assert.equal(marked(m), 0, `${line}: the & piece went`);
  }
});

test("a line from the file whose INIT succeeds with A = TN_ENODV and whose record is refused says so, and its & piece goes (KE-192)", async () => {
  const defs = { VECAT: 8, FLAGS: 1, XTRA: 0, STKB: 0, STKI: 0, STKC: 0, DEPTH: 0, HOOKAT: 10, CHAINB: 1, HDRNAME: '"WILD    "', RECNAME: '"WILD    "', RECVER: 1 };
  for (const v of ["V_FAIL", "V_PROBE", "V_LOAD", "V_UNL", "V_GLVEC", "V_HOOK", "V_HOOKFL", "V_VEC", "V_VECX", "V_VECFL", "V_CHI", "V_CHR", "V_CHN", "V_WB", "V_REMWB", "V_STK", "V_DEP", "V_LINK", "V_CYCLE", "V_TABLE", "V_NONE", "V_REFUSE", "V_LATE", "V_END", "V_CHAIN", "V_REMWIN", "V_LONG", "V_TWO", "V_HANG"]) defs[v] = 0;
  defs.V_WILD = 1;
  const { file } = await makeSvc(resolve(ROOT, "test/programs/svcdemo.asm"), { defs, work: resolve(ROOT, "build/svc") });
  const m = start({ "WILD.SVC": file, "STARTUP.CMD": startupFile("WILD.SVC &TYPE 3") }, { shell: true });
  prompt(m);
  assert.equal(m.read(m.sym("SVCRC")), 1, "the record refused, REMOVE ran: nothing left");
  assert.notEqual(m.read(m.sym("SVCRA")), ABI.TN_ENODV, "no INIT failure to report");
  assert.match(m.text(0), /WILD\.SVC\?/);
  assert.equal(marked(m), 0, "the & piece went");
});

const SAY = (await program("say")).bytes;
const raw = (text) => Buffer.from(text, "latin1");

test("a file of exactly 128 bytes runs its last byte, and reads no further", () => {
  const m = start({ "STARTUP.CMD": raw("\r".repeat(120) + "ECHO #13") });
  prompt(m);
  assert.equal(marked(m), 13);
});

test("^Z and a zero each end the file", () => {
  for (const end of ["\x1a", "\0"]) {
    const m = start({ "STARTUP.CMD": raw(`\r\n${end}ECHO #4\r\n`) });
    prompt(m);
    assert.equal(marked(m), 0, `${JSON.stringify(end)} before any line: none runs`);
    const s = start({ "STARTUP.CMD": raw(`TYPE 3\r\n${end}\r\nTYPE 4\r\n`) }, { shell: true });
    prompt(s);
    assert.equal(marked(s), 3, `${JSON.stringify(end)}: the shell reads no further`);
  }
});

test("the DMA address is the default's after the read, with a file and without", () => {
  for (const files of [{}, { "STARTUP.CMD": raw("\x1a") }]) {
    const m = start(files);
    prompt(m);
    assert.equal(m.read(m.sym("CURDMA")) | (m.read(m.sym("CURDMA") + 1) << 8), 0x80);
  }
});

test("a read that returns an error starts nothing, whatever the record holds", () => {
  const m = start({ "STARTUP.CMD": new Uint8Array(0) });
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === m.sym("STBOOT")) [..."ECHO #5\r\n"].forEach((c, i) => m.write(m.sym("LOADBUF") + i, c.charCodeAt(0)));
    return step();
  };
  prompt(m);
  assert.equal(marked(m), 0);
});

test("NAME.SVX selects neither a COM nor a service: the type must be exact", () => {
  const m = start({ "SAY.COM": SAY });
  prompt(m);
  assert.match(m.command("SAY.SVX"), /SAY\.SVX\?/);
  assert.equal(m.read(m.sym("SVCHEAD")), 0, "no service installed");
});

test("a reset clears the position, so the file runs again", () => {
  const m = start({ "STARTUP.CMD": startupFile("TYPE 3") });
  prompt(m);
  m.reset();
  const from = m.output.length;
  m.runUntil(() => m.ready() && /[A-P](:\S*)?>$/.test(m.text(from)), 400_000_000, "the prompt after reset");
  assert.match(m.text(from), /A(:\S*)?>TYPE 3/);
});

/** Each line's output and BDOS calls from MLSKIP, where the CCP takes it, to the next MLREAD. */
function trace(m) {
  const rows = [];
  let row = null;
  const step = m.step.bind(m);
  m.step = () => {
    const pc = m.pc;
    if (pc === m.sym("MLSKIP")) {
      row = { from: m.output.length, calls: [] };
      rows.push(row);
    }
    if (pc === m.sym("MLREAD") && row) {
      row.output = m.text(row.from);
      delete row.from;
      row = null;
    }
    if (pc === 5 && row) {
      const c = m.cpu.cpu;
      const de = (c.d << 8) | c.e;
      if (c.c === 9) {
        let s = "";
        for (let a = de; m.read(a) !== 0x24; a += 1) s += String.fromCharCode(m.read(a));
        row.calls.push([9, s]);
      } else row.calls.push([c.c, [10, 26].includes(c.c) || (c.c >= 15 && c.c <= 23) ? de : c.e]);
    }
    return step();
  };
  return rows;
}

for (const [name, lines] of [
  ["a built-in then a line", ["TYPE HELLO.TXT", "DIR"]],
  ["a program's warm boot then a line", ["SAY", "DIR"]],
  ["a failing line then a line", ["NOSUCH", "DIR"]],
  ["TYPE 3 then a line", ["TYPE 3", "DIR"]],
]) {
  // Typed, a name with no COM is tried as NAME.CMD in SFCB; a script's
  // line opens no script (no nesting), so that one open is the difference.
  test(`lines from the file equal the same lines typed: ${name}`, () => {
    const f = start({ "SAY.COM": SAY, "STARTUP.CMD": startupFile(...lines) }, { shell: true });
    const fromFile = trace(f);
    prompt(f);
    fromFile.shift(); // SHELL.SVC's own line
    const t = start({ "SAY.COM": SAY, "STARTUP.CMD": raw("\x1a") }, { shell: true });
    prompt(t);
    const byHand = trace(t);
    for (const line of lines) t.command(line);
    const sfcb = t.sym("SFCB");
    for (const r of byHand) r.calls = r.calls.filter(([c, de]) => !(c === 15 && de === sfcb));
    const upper = (rows) => rows.map((r) => ({ ...r, output: r.output.toUpperCase() }));
    assert.deepEqual(upper(fromFile), upper(byHand));
  });
}

/** A machine whose A:STARTUP.CMD record reads as a bad sector, run through up to 12 error keys. */
function unreadable(rom) {
  const m = start({ "STARTUP.CMD": startupFile("NEVERRUN"), "SHELL.COM": SHELL_COM }, rom ? { rom } : {});
  const lba = Math.floor(Buffer.from(m.sdImage.buffer, m.sdImage.byteOffset, m.sdImage.length).indexOf("NEVERRUN") / 512);
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === m.sym("SDREAD")) {
      const a = m.sym("SDLBA");
      if ((m.read(a) | (m.read(a + 1) << 8) | (m.read(a + 2) << 16)) === lba) m.cpu.cpu.pc = m.sym("SDRCMD");
    }
    return step();
  };
  for (let i = 0; i < 12 && !(m.ready() && /[A-P](:\S*)?>$/.test(m.text(0))); i += 1) {
    const end = m.cycles + 20_000_000;
    m.runUntil(() => m.cycles >= end || (m.ready() && /[A-P](:\S*)?>$/.test(m.text(0))), 40_000_000, "the error's key");
    if (m.waitingForInput() && !/[A-P](:\S*)?>$/.test(m.text(0))) m.type("\r");
  }
  return m;
}

test("an unreadable file reaches a prompt, and what it held doesn't run", () => {
  const m = unreadable();
  assert.ok(m.ready() && /[A-P](:\S*)?>$/.test(m.text(0)));
  assert.equal((m.text(0).match(/Bad Sector/g) ?? []).length, 1, "the error closes the script: the warm boot reads it no more");
  assert.doesNotMatch(m.text(0), /NEVERRUN/);
  assert.match(m.command(LIST), LISTED);
});

test("mutant: SCRGET that leaves the script open through its read reports the bad sector at every warm boot", () => {
  const { rom, symbols } = romFor();
  const bytes = Uint8Array.from(rom);
  const sopen = symbols.get("SOPEN");
  const at = symbols.get("SCRGET") - 0xc000;
  let n = 0;
  for (let i = at; i < at + 64; i += 1) {
    if (bytes[i] === 0xaf && bytes[i + 1] === 0x32 && (bytes[i + 2] | (bytes[i + 3] << 8)) === sopen && bytes[i + 4] === 0xcd) {
      bytes.fill(0, i + 1, i + 4); // XOR A kept, LD (SOPEN),A gone
      n += 1;
    }
  }
  assert.equal(n, 1);
  const m = unreadable({ rom: bytes, symbols });
  assert.ok((m.text(0).match(/Bad Sector/g) ?? []).length > 1);
});

// LD HL,(0001h) / DEC HL x3 / JP (HL): BIOS function 0, cold boot, by the warm boot vector.
const COLDBOOT = Uint8Array.from([0x2a, 0x01, 0x00, 0x2b, 0x2b, 0x2b, 0xe9]);

test("a file that cold boots the machine runs for ever, and the skip breaks it", () => {
  const files = { "RESET.COM": COLDBOOT, "STARTUP.CMD": startupFile("RESET"), "SHELL.COM": SHELL_COM };
  const m = start(files);
  let resets = 0;
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === m.sym("COLD")) resets += 1;
    return step();
  };
  m.runUntil(() => resets >= 4, 400_000_000, "four resets");
  const held = start(files, { key: true });
  prompt(held);
  assert.match(held.command(LIST), LISTED);
});

test("a startup file whose program jumps to C000h warm boots once, as a program's run into the ROM does (B1), and the prompt comes back", () => {
  const m = start({ "JUMP.COM": Uint8Array.from([0xc3, 0x00, 0xc0]), "STARTUP.CMD": startupFile("JUMP") });
  let colds = 0;
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === m.sym("COLD")) colds += 1;
    return step();
  };
  prompt(m);
  assert.equal(colds, 1, "the first cold boot only");
  assert.equal((m.text(0).match(/Tecos /g) ?? []).length, 1, "one banner");
  assert.match(m.text(0), /A(:\S*)?>JUMP\r\n\r\nA(:\S*)?>$/, "a script's line is echoed with one CR");
});

// --- The ROM's startup lines, with no shell ---------------------------------

test("SH4 every line", () => {
  const m = start({ "STARTUP.CMD": startupFile("ECHO #3", "ECHO #5") });
  prompt(m);
  assert.equal(marked(m), 5, "every line runs");
  assert.match(m.text(0), /A(:\S*)?>ECHO #3\r\n#3\r\nA(:\S*)?>ECHO #5\r/);
});

test("SH4 blank and comment", () => {
  const m = start({ "STARTUP.CMD": startupFile("; the boot file", "", "ECHO #4", "ECHO #6") });
  prompt(m);
  assert.equal(marked(m), 6, "empty and ; lines are passed over");
  assert.match(m.text(0), /^#4\r$/m);
  assert.doesNotMatch(m.text(0), /the boot file/, "and not echoed");
  const c = start({ "STARTUP.CMD": raw("; a comment, and nothing after it\r\n\x1a") });
  prompt(c);
  assert.doesNotMatch(c.text(0), /\?/, "a last line that is a comment runs nothing");
});

test("SH4 127", () => {
  const line = `ECHO ${"X".repeat(122)}YY`; // 129 characters
  const m = start({ "STARTUP.CMD": raw(`${line}\r\nECHO #2\r\n`) });
  prompt(m);
  assert.match(m.text(0), new RegExp(`A(:\\S*)?>${line.slice(0, 127)}\\r\\n${line.slice(5, 127)}\\r`), "the first 127 characters");
  assert.equal(marked(m), 2, "the rest of the long line is read past");
  const r = start({ "STARTUP.CMD": raw(`${"\r\n".repeat(60)}ECHO #7`) });
  prompt(r);
  assert.equal(marked(r), 7, "the record's end ends an unended line");
});

test("RIG5 a 127-character startup line is echoed from CMDTXT whole, and later root calls own their returns", () => {
  const line = 'HOLD' + ' '.repeat(123);
  const m = start({ 'STARTUP.CMD': raw(line + '\r\n'), 'HOLD.COM': Uint8Array.of(0x18, 0xfe) });
  m.runUntil(() => m.pc === m.sym('SCRLINE'), 400_000_000, 'startup line entry');
  assert.equal(m.read(m.sym('HKDEP')), 0);
  assert.equal(m.read(m.sym('HKBUSY')), 0);
  const bootDrive = m.read(m.sym('BOOTDRV'));
  m.runUntil(() => m.pc === m.sym('PUTZ'), 20_000_000, 'startup echo entry');
  assert.equal(m.read(m.sym('CMDTXT') + 127), 0, 'zero-ended after 127 characters');
  assert.equal(m.read(m.sym('CMDTXT') + 126), 0x20);
  assert.equal(m.read(m.sym('BOOTDRV')), bootDrive);
  m.runUntil(() => m.pc === 0x100, 400_000_000, 'startup transient entered');
  assert.ok(m.text(0).includes(line + '\r'), 'all 127 characters echoed');
  assert.equal(m.read(m.sym('HKDEP')), 0, 'echo has released its BDOS context');
  const call = (at, target, regs) => {
    [0xcd, target & 255, target >> 8, 0x18, 0xfe].forEach((b, i) => m.write(at + i, b));
    Object.assign(m.cpu.cpu, { pc: at, sp: 0x6000 }, regs);
    m.runUntil(() => m.pc === at + 3, 20_000_000, 'later root API return');
    assert.equal(m.cpu.cpu.sp, 0x6000);
    assert.equal(m.read(m.sym('APIRTPC')) | m.read(m.sym('APIRTPC') + 1) << 8, at + 3);
    assert.equal(m.read(m.sym('HKDEP')), 0);
    assert.equal(m.read(m.sym('HKBUSY')), 0);
  };
  call(0x3000, m.sym('TEC_SVC'), { c: ABI.TN_INFO });
  call(0x3100, m.sym('RAMBIOS') + 30, { b: 0, c: 3 });
  assert.equal(m.read(m.sym('BOOTDRV')), bootDrive);
  assert.deepEqual(m.violations, []);
});

test("SH4 skip", () => {
  const m = start({ "STARTUP.CMD": startupFile("ECHO #3") }, { key: true });
  prompt(m);
  assert.equal(marked(m), 0, "a key held through reset skips the line");
});

test("SH4 warm boot", () => {
  const m = start({ "STARTUP.CMD": startupFile("ECHO #3") });
  prompt(m);
  assert.equal(marked(m), 3);
  m.command("ECHO #0");
  const mark = m.output.length;
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.ready() && /[A-P](:\S*)?>$/.test(m.text(mark)), 200_000_000, "warm boot");
  assert.equal(marked(m), 0, "never at a warm boot");
});

test("SH4 quiet paths", () => {
  const m = start({ "VDP.SVC": VDP_SVC, "STARTUP.CMD": startupFile("VDP.SVC") }, { matrix: true, glcd: false });
  prompt(m);
  assert.doesNotMatch(m.text(0), /VDP\.SVC\?/, "the line keeps the quiet paths");
  const p = start({ "STARTUP.CMD": startupFile("CON VDP 32") });
  prompt(p);
  assert.doesNotMatch(p.text(0), /32\?/);
});

test("SH4 mutant: SCRLINE without the comment skip refuses a first ; line at boot", () => {
  const { rom, symbols } = romFor();
  const bytes = Uint8Array.from(rom);
  const at = symbols.get("SCRLINE") - 0xc000;
  let n = 0;
  for (let i = at; i < at + 96; i += 1) if (bytes[i] === 0xee && bytes[i + 1] === 0x3b) [(bytes[i + 1] = 0xff), (n += 1)]; // XOR ';'
  assert.equal(n, 1);
  const m = start({ "STARTUP.CMD": startupFile("; the boot file", "ECHO #4") }, { rom: { rom: bytes, symbols } });
  prompt(m);
  assert.match(m.text(0), /;\?/);
  assert.equal(marked(m), 4, "the next line still runs");
});
