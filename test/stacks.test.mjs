// Stack high-water marks from reset, under the heaviest workloads in the
// suite, on the serial console, the ROM's LCD console, the VDP (VDP.SVC) and
// the GLCD (GLCD.SVC) with the matrix keyboard, on the serial console logged
// on B:, written behind, on the diagnostic console without a card, serial and
// on a VDP and matrix board, whose console is the ROM's LCD, on the CCP's
// deepest paths: CON VDP and CON GLCD loading their services on a board with
// both displays, whose console is the ROM's LCD, and CON VDP on a GLCD board,
// whose INIT refuses, and with A:'s
// pending block written at each flush point, logged on B: and logged on A:, the card taking writes and refusing them. Every memory write
// is watched; the lowest address written in each stack (other than by an
// LDIR, which clears the workspace) gives its depth. A keypad NMI is pressed
// whenever SP reaches a new low in a stack while 0066h holds RETN. Tecos
// writes no handler there, so none is taken; a ROM with one would have
// each depth include the NMI's frame. Emulator evidence; the figures go to
// build/stack-census.json.

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { Machine } from "./lib/machine.mjs";
import { createContainer } from "../tools/lib/container.mjs";
import { GLCD_SVC, SHELL_SVC, VDP_SVC, ROOT, TEST_CLOCK, program, romFor, service, startupFile, volume, withDisplay, withShell } from "./lib/fixtures.mjs";
import { run, watch } from "./lib/census.mjs";
import { ks53Census, mon3Svc } from "./lib/mon3.mjs";
import { flushRun } from "./lib/coalesce.mjs";
import { packSvc } from "../tools/lib/svc.mjs";

// Price the loader separately from a service callback. The image and
// relocation list cross records, while INIT/REMOVE use no extra stack.
function loaderBaseline() {
  const bytes = new Uint8Array(513);
  bytes[0] = 0x44;
  bytes[3] = 1;
  bytes.set([0xaf, 0x21, 0, 0, 0xc9, 0xb7, 0xc9], 25);
  return packSvc(bytes, { INIT: 0x119, REMOVE: 0x11e },
    Array.from({ length: 220 }, (_, i) => i + 40)).file;
}

const PROGRAMS = ["probe", "term", "insdel", "region", "flip", "vidmode", "dirty", "put"];
const COMMANDS = [
  "PROBE\r",
  "TERM\r",
  "TERM S\r",
  "INSDEL\r",
  "REGION\r",
  "FLIP\r",
  "VIDMODE\r",
  "COPY DATA.BIN B:DATA.CPY\r",
  "DIR B:\r",
  "PUT 4 S.COM\r",
  "TYPE S.COM\r",
  "ERA S.COM\r",
  "TYPE LINES.TXT\r",
  "ABC\b\bXYZ\x05Q\r", // the line editor: backspace, then the matrix's Left (^E on serial, ignored) and an insert
  "\x03",
  "PUT 1 C:X.COM\r", // a BDOS error on the read-only C:, then a key
  "DIR E:\r",
  "E:\r",
];

// Logged on B:, so that B: is written behind: its lines written inside BIOS
// WRITE at each directory write, and by warm boot after DIRTY leaves a file
// unclosed.
const WRITE_BEHIND = ["B:\r", "PUT 4 S.COM\r", "COPY A:DATA.BIN DATA.CP2\r", "DIRTY\r", "A:\r"];

async function consoleRun(opts, { wb = false } = {}) {
  const { rom, symbols } = romFor();
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
    { geometry: "G1M", label: "ARCHIVE", mount: "C", readOnly: true },
  ]);
  const a = volume(image, "A");
  for (const n of PROGRAMS) a.write(`${n.toUpperCase()}.COM`, (await program(n)).bytes);
  a.write("DATA.BIN", new Uint8Array(20000).map((_, i) => i & 0xff));
  a.write("LINES.TXT", Buffer.from(Array.from({ length: 30 }, (_, i) => `line ${i + 1}\r\n`).join("") + "\x1a", "latin1"));
  // COPY and the paged TYPE are the shell's: it holds the prompt, and on a
  // VDP board runs CON VDP 40 after its own line, loading VDP.SVC; with
  // DISPLAY glcd, GLCD.SVC.
  withShell(image, ...(opts.tms && opts.matrix ? ["CON VDP 40"] : []));
  withDisplay(image, { tms: false, matrix: false, ...opts });
  delete opts.display;
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, highCapacity: true, tms: false, matrix: false, ...opts });
  const depths = watch(m);
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  const conmod = m.read(m.sym("CONMOD"));
  const display = m.consoleDisplay();
  for (const line of [...COMMANDS, ...(wb ? WRITE_BEHIND : [])]) run(m, line);
  assert.deepEqual(m.violations, []);
  return { ...depths(), conmod, display };
}

/** A line such as CON VDP loading VDP.SVC, on a card with the display's files. */
async function deepPaths(lines, opts = { tms: true, matrix: true, glcd: true }, { files = {} } = {}) {
  const { rom, symbols } = romFor();
  const image = createContainer([{ geometry: "G1M", label: "SYSTEM", mount: "A" }]);
  const a = volume(image, "A");
  a.write("VDP.SVC", VDP_SVC);
  a.write("GLCD.SVC", GLCD_SVC);
  for (const [name, bytes] of Object.entries(files)) a.write(name, bytes);
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, highCapacity: true, tms: false, matrix: false, ...opts });
  const depths = watch(m);
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  for (const line of lines) (Array.isArray(line) ? run(m, ...line) : run(m, line));
  assert.deepEqual(m.violations, []);
  const row3 = String.fromCharCode(...m.tec1g.state.lcdCtrl.lcd.slice(60, 80)).trimEnd();
  return { ...depths(), conmod: m.read(m.sym("CONMOD")), row3, display: m.consoleDisplay() };
}

/** Bare CD's descriptor, changed-selection and failed-prerequisite paths. */
function recoveryRun(refusing = false) {
  const { rom, symbols } = romFor();
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G1M", label: "GAMES" },
  ], { drives: 4 });
  const main = symbols.get("MAINLOOP");
  volume(image, "A").write("WR.COM", Uint8Array.from([
    0x11, 0x5c, 0x00, 0x0e, 22, 0xcd, 0x05, 0x00, 0x06, 32,
    0xc5, 0x11, 0x5c, 0x00, 0x0e, 21, 0xcd, 0x05, 0x00, 0xc1, 0x10, 0xf4,
    0xc3, main & 0xff, main >> 8,
  ]));
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, glcd: false });
  const depths = watch(m);
  m.runUntil(() => m.ready(), 200_000_000, "bare recovery prompt");
  run(m, "CD ?\r");
  if (refusing) {
    m.mark = m.output.length;
    m.type("WR W.DAT\r");
    m.runUntil(() => m.pc === main, 400_000_000, "WR's direct return");
    m.sd.commitWrite = () => {
      m.sd.writeState = null;
      m.sd.pendingResponse = [0x0d, 0xff];
      m.sd.delayBytes = 1;
    };
    m.runUntil(() => m.ready() && /\r\nA:SYSTEM>$/.test(m.text(m.mark)), 400_000_000, "pending-write refusal prompt");
  }
  run(m, "CD D:GAMES\r");
  const result = m.read(m.sym("PRGCODE")) | (m.read(m.sym("PRGCODE") + 1) << 8);
  assert.equal(result, refusing ? 0xff00 : 0);
  assert.equal(m.read(m.sym("DRVIDX") + 3), refusing ? 0 : 2);
  assert.match(m.text(m.mark), refusing ? /CD FAILED/ : /D:GAMES/);
  run(m, "CD D:\r");
  run(m, "CD A:SYSTEM\r");
  assert.deepEqual(m.violations, []);
  return depths();
}

/**
 * Chained lines under the shell: pieces split at ! and &,
 * an & piece after a failure, a BDOS error and ^C that drop the rest, and
 * function 47 from a program, its line holding ! and &.
 */
async function chainRun() {
  const { rom, symbols } = romFor();
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
    { geometry: "G1M", label: "ARCHIVE", mount: "C", readOnly: true },
  ]);
  const a = volume(image, "A");
  for (const n of ["probe", "line", "put"]) a.write(`${n.toUpperCase()}.COM`, (await program(n)).bytes);
  a.write("CHAIN.COM", Uint8Array.from([...(await program("chain")).bytes, ...Buffer.from("PROBE!DIR B: &DIR\0", "latin1")]));
  a.write("LINES.TXT", Buffer.from(Array.from({ length: 30 }, (_, i) => `line ${i + 1}\r\n`).join("") + "\x1a", "latin1"));
  withShell(image);
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, highCapacity: true });
  const depths = watch(m);
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  for (const line of ["PROBE!DIR!CON\r", "ERA NOSUCH.X &DIR!DIR\r", "CHAIN!PROBE\r", "PUT 1 C:X.COM!PROBE\r", "LINE!PROBE\r", "\x03"]) run(m, line);
  assert.deepEqual(m.violations, []);
  assert.equal(m.read(m.sym("CHPOS")), 0);
  return depths();
}

/** A recognised reset with a remapped A:, through RSLCAP and RESEL, watched from the reset on. */
async function resetRun() {
  const { rom, symbols } = romFor();
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
    { geometry: "G1M", label: "ALT", mount: "-" },
  ]);
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, highCapacity: true });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  [0x06, 0, 0x0e, 9, 0x1e, 2, 0xcd, m.sym("TEC_SVC") & 0xff, m.sym("TEC_SVC") >> 8, 0x18, 0xfe].forEach((v, i) => m.write(0x60 + i, v));
  const { pc, sp } = m.cpu.cpu;
  Object.assign(m.cpu.cpu, { pc: 0x60, sp: 0x100 });
  m.runUntil(() => m.pc === 0x69, 80_000_000, "the mount");
  Object.assign(m.cpu.cpu, { pc, sp });
  const depths = watch(m);
  const from = m.output.length;
  m.reset();
  m.expect(/A(:\S*)?>$/, { from, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the prompt after the reset");
  assert.equal(m.read(m.sym("DRVIDX")), 3, "the reset kept the selection");
  return depths();
}

/**
 * The diagnostic console without a card: H, R to retry, H. On a VDP and
 * matrix board, the ROM's LCD console, with KEYS enough H presses that it
 * scrolls.
 */
function diagnosticRun(opts = {}, keys = ["H", "R", "H"]) {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, clock: TEST_CLOCK, ...opts });
  const depths = watch(m);
  m.expect(/R retry> $/, { from: 0, maxCycles: 200_000_000 });
  for (const key of keys) {
    m.mark = m.output.length;
    if (opts.matrix) m.typeMatrix(key);
    else m.type(key);
    m.expect(/R retry> $/, { maxCycles: 200_000_000 });
  }
  return { ...depths({ pattern: false }), lines: m.text().split("\r\n").length, conmod: m.read(m.sym("CONMOD")), display: m.consoleDisplay() };
}

test("each stack keeps a quarter of its reservation free, and every STKGUARD byte survives the deepest built-in and error paths", { timeout: 1_800_000 }, async () => {
  const runs = {
    serial: await consoleRun({}),
    vdp: await consoleRun({ tms: true, matrix: true }),
    lcd: await consoleRun({ matrix: true, glcd: false }),
    glcd: await consoleRun({ matrix: true, glcd: true, display: "glcd" }),
    writeBehind: await consoleRun({}, { wb: true }),
    diagnostics: diagnosticRun(),
    diagnosticsLcd: diagnosticRun({ tms: true, matrix: true }, [..."HHHHHHHHHHHHHHHHHHHHHHHHHHHHHH", "R", "H"]),
    conVdp: await deepPaths(["CON VDP\r"]),
    conGlcd: await deepPaths(["CON GLCD\r", "DIR\r", "CON LCD\r", "DIR\r", "CON GLCD\r"]),
    conVdpGlcd: await deepPaths(["CON VDP\r"], { matrix: true, glcd: true }),
    vdpSvc: await deepPaths(["CON VDP\r", "DIR\r", "CON VDP 40\r", "DIR\r", "CON VDP 32\r", "DIR\r", "CON VDP 80\r"]),
    recognisedReset: await resetRun(),
    romRecovery: recoveryRun(),
    romRecoveryRefusing: recoveryRun(true),
    chained: await chainRun(),
    serialPlain: await deepPaths(["BASE.SVC\r", "UNLOAD\r", "TYPE STARTUP.CMD\r", "DIR\r", "CON\r"], {}, { files: { "BASE.SVC": loaderBaseline() } }),
    resident: await deepPaths(["RES.SVC\r", "TYPE STARTUP.CMD\r", "DIR\r", "CON\r"], {}, { files: { "RES.SVC": await service("res") } }),
    // The ROM's scripts: STARTUP.CMD's lines at boot, then a NAME.CMD typed
    // bare and under SHELL.SVC, through TN_SCRPT, with a comment, a failing
    // line and lines of pieces.
    scripts: await deepPaths(["S\r", "SHELL.SVC\r", "S\r", "T\r"], {}, { files: {
      "STARTUP.CMD": startupFile("SHELL.SVC", "ECHO boot", "DIR", "CON"),
      "S.CMD": Buffer.from("ECHO one\r\n; a comment\r\nDIR\r\nNOSUCH\r\nCON\r\n\x1a", "latin1"),
      "T.CMD": Buffer.from("ECHO a!DIR &CON\r\nNOSUCH &DIR!CON\r\n\x1a", "latin1"),
      "SHELL.SVC": SHELL_SVC,
    } }),
    // Enter-on-install: install and entry, re-entry, a never-ready install
    // removed, and UNLOAD; and MON3.SVC resident, then unloaded.
    ks53: await ks53Census(),
    mon3: await deepPaths([["MON3.SVC\r", /MON3>$/], "EXIT\r", "TYPE STARTUP.CMD\r", "DIR\r", "CON\r", "UNLOAD\r"], {}, { files: { "MON3.SVC": (await mon3Svc()).file } }),
    // Dirty work before each public entry, on both logged drives. Accepting
    // writes cross an extent; refused attempts retain their actual position.
    flushWriting: flushRun("writing"),
    flushRefusing: flushRun("refusing"),
    flushWritingLogged: flushRun("writing", undefined, { logged: "A" }),
    flushRefusingLogged: flushRun("refusing", undefined, { logged: "A" }),
  };
  console.log(JSON.stringify(Object.fromEntries(Object.entries(runs).map(([k, r]) => [k, { bdos: r.bdos.deepest, bios: r.bios.deepest, ccp: r.ccp.deepest, worker: r.worker.deepest, display: r.display }]))));
  assert.equal(runs.vdp.display, "vdp", "the vdp run is on the VDP, CRT:");
  assert.equal(runs.lcd.display, "lcd", "the lcd run is on the ROM's LCD, UC1:");
  assert.equal(runs.diagnosticsLcd.display, "lcd", "the DIAG run on a VDP and matrix board is on the ROM's LCD console, UC1:");
  assert.ok(runs.diagnosticsLcd.lines > 30, "and scrolls its 4 rows");
  assert.equal(runs.glcd.display, "glcd", "the glcd run is on GLCD.SVC's console, UC1:");
  assert.equal(runs.conVdp.display, "vdp", "both displays, CON VDP took the VDP");
  assert.equal(runs.conGlcd.display, "glcd", "both displays, CON GLCD took the GLCD");
  assert.equal(runs.conVdpGlcd.display, "lcd", "no VDP: VDP.SVC's INIT refused and the LCD kept the console");
  assert.equal(runs.vdpSvc.display, "vdp", "CON VDP 80 left the VDP the console");
  for (const [k, more] of [["bdos", 2], ["bios", 0], ["ccp", 0]]) {
    assert.ok(runs.resident[k].deepest <= runs.serialPlain[k].deepest + more, `RES.SVC declares ${more} on the ${k} stack`);
  }
  for (const [k, more] of [["bdos", 0], ["bios", 0], ["ccp", 0]]) {
    assert.ok(runs.mon3[k].deepest <= runs.serialPlain[k].deepest + more, `MON3.SVC declares ${more} on the ${k} stack`);
  }
  const census = Object.fromEntries(
    ["bdos", "ccp", "bios", "worker"].map((k) => [k, { reserved: runs.serial[k].reserved, deepest: Math.max(...Object.values(runs).map((r) => r[k].deepest)) }]),
  );
  census.runs = runs;
  census.workload =
    "From reset: PROBE, TERM, TERM S, INSDEL, REGION, FLIP, VIDMODE, COPY of 20000 bytes A: to B:, DIR, PUT, TYPE, ERA, a paged TYPE, the line editor, ^C, a BDOS error on a read-only drive, a select error; on the serial console, the VDP (VDP.SVC at 40 columns), the ROM's LCD console and GLCD.SVC's GLCD; on the serial console logged on B:, written behind, adding a PUT and a COPY to B: and a file left unclosed for warm boot to write; the diagnostic console without a card, on serial and on a VDP and matrix board, on the ROM's LCD console, scrolling; CON VDP loading VDP.SVC on a board with both displays, and on an LCD board, where its INIT refuses; CON GLCD loading GLCD.SVC on a board with both displays, then CON LCD and CON GLCD again; VDP.SVC through CON VDP, CON VDP 40, 32 and 80; a recognised reset with a remapped A:; STARTUP.CMD's lines at boot and a NAME.CMD typed bare and under SHELL.SVC, with a comment, a failing line and lines of pieces; bare CD query, changed selection and failed-prerequisite paths; lines of pieces under SHELL.SVC, typed and from function 47, with an & piece after a failure, a BDOS error and ^C; enter-on-install installing, re-entering and removing a never-ready install; and MON3.SVC resident and unloaded; dirty work on A: before each public entry for BDOS 1, 6 input, 10 and 11, a BIOS CONIN, BDOS 17 and 48, MOUNT, a B: write and the next block, logged on B: and on A:; accepting runs prove an extent crossing, while refusal runs retain actual write statuses and positions. COPY and the paged TYPE run under SHELL.SVC. An NMI at each new depth where 0066h holds RETN.";
  mkdirSync(resolve(ROOT, "build"), { recursive: true });
  writeFileSync(resolve(ROOT, "build/stack-census.json"), JSON.stringify(census, null, 2) + "\n");
  console.log(JSON.stringify(census));
  for (const k of ["bdos", "ccp", "bios"]) {
    const { reserved, deepest } = census[k];
    assert.ok((reserved - deepest) * 4 >= reserved, `${k} used ${deepest} of ${reserved}, less than a quarter left`);
  }
  // A service's limit is counted from the base, the deepest use with no resident, so the base and
  // the limit together keep a quarter of each stack free (KE-173). SVCLIM is BDOS, BIOS, CCP.
  const { rom, symbols } = romFor();
  const lim = Object.fromEntries(["bdos", "bios", "ccp"].map((k, i) => [k, rom[symbols.get("SVCLIM") - 0xc000 + i]]));
  // The runs with no service resident: VDP.SVC's and GLCD.SVC's runs are not
  // among them, but the ROM's LCD console is.
  const bare = ["serial", "lcd", "writeBehind", "diagnostics", "diagnosticsLcd", "recognisedReset", "romRecovery", "romRecoveryRefusing", "chained", "serialPlain", "flushWriting", "flushRefusing", "flushWritingLogged", "flushRefusingLogged"];
  for (const k of ["bdos", "ccp", "bios"]) {
    const base = Math.max(...bare.map((r) => runs[r][k].deepest));
    const { reserved } = census[k];
    assert.ok((base + lim[k] + 2) * 4 <= reserved * 3, `${k}: the base ${base}, services' limit ${lim[k]} and two-byte NMI reserve take more than three quarters of ${reserved}`);
  }
  assert.ok((census.worker.deepest + 12 + 2) * 4 <= census.worker.reserved * 3, "worker base, BIOS-hook allowance and NMI return reserve keep a quarter free");
  // docs/services.md's stack table states these figures: it must say what this census measures.
  const doc = readFileSync(resolve(ROOT, "docs/services.md"), "utf8");
  for (const [k, name] of [["bdos", "BDOS"], ["bios", "BIOS"], ["ccp", "CCP"]]) {
    const base = Math.max(...bare.map((r) => runs[r][k].deepest));
    const row = `| ${name} | ${census[k].reserved} | ${base} | ${census[k].deepest} | ${lim[k]} |`;
    assert.ok(doc.includes(row), `docs/services.md's stack table has no row ${row}`);
  }
});

test("RES.SVC declares the word MYCO pushes on the BDOS's stack", async () => {
  const bytes = await service("res");
  assert.deepEqual([...bytes.subarray(12, 15)], [2, 0, 0]);
});
