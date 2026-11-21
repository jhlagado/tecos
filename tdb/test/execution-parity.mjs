// Compare debugger execution with the same COM run directly.
// Usage: node tdb/test/execution-parity.mjs ../tec-os [--service | path/to/TDB.COM]
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const [tecosPath, mode] = process.argv.slice(2);
const resident = mode === "--service";
const tdbPath = resident ? "build/tbg/TBG.SVC" : mode ?? "build/tdb/TDB.COM";
assert.ok(tecosPath, "pass a TEC-OS test checkout");
const fromTecos = (path) => pathToFileURL(resolve(tecosPath, path));
const { card, machine, runFor, runTo } = await import(fromTecos("test/lib/mon3.mjs"));
const { romFor } = await import(fromTecos("test/lib/fixtures.mjs"));
const tdb = readFileSync(tdbPath);
const fixture = Buffer.from([
  0x21, 0x34, 0x12, 0xaf, 0xe5, 0xcd, 0x10, 0x01, // LD, XOR, PUSH, CALL
  0xd1, 0x3c, 0x20, 0x02, 0, 0, 0xc9, 0,         // POP, INC, JR NZ, RET
  0xcd, 0x15, 0x01, 0xc9, 0, 0x2c, 0xc9,          // nested CALL, INC L, RET
]);
const name = resident ? "TBG.SVC" : "TDB.COM";
const board = resident ? { tms: true, matrix: true } : {};
const normal = machine(card({ "STEP.COM": fixture }), board);
const debug = machine(card({ "STEP.COM": fixture, [name]: tdb }), board);

function waitPrompt(m, from, prompt = /\r\n>$/) {
  m.runUntil(() => m.waitingForInput() && prompt.test(m.text(from)),
    45_000_000, "console prompt");
  return m.text(from);
}

function command(m, text, prompt) {
  const from = m.output.length;
  m.type(text + "\r");
  return waitPrompt(m, from, prompt);
}

function lcdRow(row) {
  const start = row * 20;
  return String.fromCharCode(...debug.tec1g.state.lcdCtrl.lcd.slice(start, start + 20));
}

function waitLcd(pc) {
  const address = pc.toString(16).toUpperCase().padStart(4, "0");
  debug.runUntil(() => lcdRow(0).startsWith("PC: " + address),
    45_000_000, `LCD PC ${address}`);
  runFor(debug, 50_000);
}

function key(row, column) {
  debug.tec1g.applyMatrixKey(row, column, true);
  runFor(debug, 100_000);
  debug.tec1g.applyMatrixKey(row, column, false);
}

let stack;
if (resident) {
  debug.type("TBG.SVC STEP\r");
  waitLcd(0x100);
  stack = Number.parseInt(lcdRow(1).slice(4, 8), 16);
} else {
  const launch = command(debug, "TDB STEP");
  stack = Number.parseInt(launch.match(/PC=0100 .*SP=([0-9A-F]{4})/)[1], 16);
}
normal.type("STEP\r");
runTo(normal, 0x100);
// The CCP and debugger supply different caller frames. Use the same
// stack address and compare program-owned bytes below the caller frame.
const outerReturn = [normal.read(normal.cpu.cpu.sp), normal.read(normal.cpu.cpu.sp + 1)];
normal.cpu.cpu.sp = stack;
outerReturn.forEach((value, offset) => normal.write(stack + offset, value));

function state(m) {
  const c = m.cpu.cpu;
  const liveStack = Array.from({ length: stack - c.sp }, (_, i) => m.read(c.sp + i));
  return { pc: m.pc, sp: c.sp, a: c.a, f: { ...c.flags },
    d: c.d, e: c.e, h: c.h, l: c.l, liveStack };
}

const boundaries = [0x103, 0x104, 0x105, 0x110, 0x115, 0x116, 0x113,
  0x108, 0x109, 0x10a, 0x10e];
let matchedBoundaries;
if (resident) {
  const registerKeys = ["a", "b", "c", "d", "e", "h", "l",
    "a_prime", "b_prime", "c_prime", "d_prime", "e_prime", "h_prime", "l_prime",
    "ix", "iy", "i", "iff1", "iff2", "imode"];
  const registers = (m) => Object.fromEntries(registerKeys.map((k) => [k, m.cpu.cpu[k]]));
  const alternateFlags = (m) => ({ ...m.cpu.cpu.flags_prime });
  const video = () => {
    const { registers, vram } = debug.tec1g.state.display.tms9918.stateSnapshot();
    return { registers: Array.from(registers), vram: Array.from(vram) };
  };
  const initialVideo = video();
  let pc = 0x100;
  for (const next of [...boundaries, null]) {
    if (pc === 0x115) {
      key(4, 5); // B: arm a breakpoint at 0116h.
      runFor(debug, 200_000);
    }
    key(6, pc === 0x115 || next === null ? 5 : 6); // R or S.
    runTo(debug, pc);
    if (pc === 0x100) {
      // Use TBG's initial register image in both runs. The normal
      // CCP launch and the debugger initialize registers differently.
      Object.assign(normal.cpu.cpu, registers(debug));
      Object.assign(normal.cpu.cpu.flags, debug.cpu.cpu.flags);
      Object.assign(normal.cpu.cpu.flags_prime, alternateFlags(debug));
    }
    assert.deepEqual(state(debug), state(normal), pc.toString(16));
    assert.deepEqual(registers(debug), registers(normal), pc.toString(16));
    assert.deepEqual(alternateFlags(debug), alternateFlags(normal), pc.toString(16));
    if (next === null) break;
    runTo(normal, next);
    waitLcd(next);
    if (pc === 0x115) assert.match(lcdRow(0), /BP$/);
    pc = next;
  }
  debug.runUntil(() => /EX$/.test(lcdRow(0)), 45_000_000, "LCD exit");
  assert.deepEqual(video(), initialVideo);
  key(6, 4); // Q
  debug.runUntil(() => debug.ready(), 45_000_000, "return to CCP");
  matchedBoundaries = boundaries.length + 1;
} else {
  for (const pc of boundaries) {
    runTo(normal, pc);
    const from = debug.output.length;
    debug.type("T\r");
    runTo(debug, pc);
    const address = pc.toString(16).toUpperCase().padStart(4, "0");
    if (pc !== 0x103) assert.deepEqual(state(debug), state(normal), address);
    assert.match(waitPrompt(debug, from), new RegExp("PC=" + address));
  }
  assert.equal(debug.read(0x10e), 0xc9, "the final trap restores RET");
  command(debug, "G");
  command(debug, "Q", /\r\nA(:\S*)?>$/);
  matchedBoundaries = 10;
}
const sha = (bytes) => createHash("sha256").update(bytes).digest("hex");
console.log(JSON.stringify({ matchedBoundaries, rom: sha(romFor().rom),
  debugger: sha(tdb), fixture: sha(fixture) }, null, 2));
