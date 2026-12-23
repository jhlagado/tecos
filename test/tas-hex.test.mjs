// Emulator evidence: pinned TAS on Tecos, then relocated MON3.SVC's loader.
// Host parsing is an independent oracle, never a HEX producer or loader.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { createContainer } from "../tools/lib/container.mjs";
import { mon3Service } from "../tools/lib/mon3.mjs";
import { ABI, ROOT, standardCard, volume } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";
import { check, pinned } from "./lib/inputs.mjs";
import { card, machine, word, bytesAt } from "./lib/mon3.mjs";

const TAS = pinned("TAS.COM");
const MON3_NAME = Buffer.from("MON3    ");
const sha = b => createHash("sha256").update(b).digest("hex");
const LONG = { maxCycles: 4_000_000_000 };
const PIC = "ORG $2000\nLD A,$5A\nJR FINISH\nORG $2010\nFINISH: RET\n";

let mon3Bytes;
const mon3File = async () => (mon3Bytes ??= await mon3Service(ROOT));

function writeMem(m, address, bytes) {
  Array.from(bytes).forEach((byte, index) => m.write(address + index, byte));
}

function callSvc(m, address, input = {}) {
  const cpu = m.cpu.cpu;
  const { sp } = cpu;
  const end = 0x300;
  const stack = 0x380;
  writeMem(m, stack, [end & 255, end >> 8]);
  Object.assign(cpu, { pc: address, sp: stack }, input);
  m.runUntil(() => m.pc === end, 50_000_000, "service routine return");
  assert.equal(cpu.sp, stack + 2);
  cpu.sp = sp;
  return { a: cpu.a, carry: Boolean(cpu.flags.C), hl: (cpu.h << 8) | cpu.l, de: (cpu.d << 8) | cpu.e };
}

function findMon3(m) {
  writeMem(m, 0x310, MON3_NAME);
  const r = callSvc(m, ABI.TEC_SVC ?? ABI.ABICALL, { b: 1, c: ABI.TN_FIND, d: 3, e: 16 });
  assert.equal(r.carry, false, "MON3 registry entry found");
  return r.hl;
}

function loadHex(m, table, command, base) {
  const original = m.step.bind(m);
  let programSteps = 0;
  let result;
  m.step = () => {
    if (m.pc >= base && m.pc <= base + 0x10) programSteps++;
    return original();
  };
  try {
    writeMem(m, 0x310, Buffer.from(command + "\0"));
    const ceiling = word(m, 6);
    result = callSvc(m, table + 3, {
      h: 3, l: 16, d: 0x00, e: 0x80,
      b: ceiling >> 8, c: ceiling & 255,
    });
  } finally { m.step = original; }
  assert.equal(programSteps, 0, "Load does not execute the loaded program");
  return result;
}

function parse(raw) {
  const end = Buffer.from(":00000001FF\r\n", "ascii");
  const at = raw.indexOf(end);
  assert.ok(at >= 0, "actual Intel HEX EOF, not renamed binary");
  const bytes = raw.subarray(0, at + end.length);
  assert.ok([...raw.subarray(bytes.length)].every(b => b === 0 || b === 0x1a), "CP/M padding only");
  const rows = bytes.toString("ascii").slice(0, -2).split("\r\n"), map = new Map();
  for (const [i, row] of rows.entries()) {
    assert.match(row, /^:[0-9A-F]+$/);
    assert.equal(row.length % 2, 1);
    const b = Buffer.from(row.slice(1), "hex");
    assert.equal(b.length, b[0] + 5, "byte count");
    assert.equal([...b].reduce((sum, value) => sum + value, 0) & 255, 0, "checksum");
    const address = b.readUInt16BE(1);
    if (b[3] === 1) {
      assert.deepEqual([...b], [0, 0, 0, 1, 255]);
      assert.equal(i, rows.length - 1, "one EOF at the end");
    } else {
      assert.equal(b[3], 0, "TAS emits data (type 00) and end-of-file (type 01) records, no invented entry record");
      assert.ok(b[0] > 0 && b[0] <= 16 && address + b[0] <= 0x10000);
      for (let j = 0; j < b[0]; j++) {
        assert.equal(map.has(address + j), false, "no repeated native output address");
        map.set(address + j, b[j + 4]);
      }
    }
  }
  return { bytes, map };
}

async function target(source, stem, constrained, initialFiles = {}) {
  check(TAS);
  const svc = await mon3File();
  let image = constrained ? createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
    { geometry: "G1M", label: "PROJECTS", mount: "C" },
    { geometry: "G1M", label: "GAMES" }, { geometry: "G1M", label: "SPARE" },
  ], { drives: 4 }) : standardCard();
  card({ "TAS.COM": readFileSync(TAS.path), "MON3.SVC": svc }, image);
  for (const [name, bytes] of Object.entries(initialFiles)) volume(image, "A").write(name, bytes);
  volume(image, "A").write(`${stem}.ASM`, Buffer.from(source, "ascii"), { text: true });
  // The shell's STARTUP.CMD gets withDisplay's CON VDP 80 line, which loads VDP.SVC.
  if (constrained) image = withTransient(image);
  const m = machine(image, { tms: constrained, matrix: constrained });
  if (constrained) {
    m.command("MON3.SVC");
    assert.notEqual(word(m, m.sym("VDVEC")), 0, "VDP.SVC is CRT's driver");
    assert.equal(word(m, 6), 0xa700, "VDP.SVC and 12-page MON3.SVC remain resident, SHELL.COM in no page");
  }
  return { m, image, svc };
}

// The native compiler reserves 400 bytes below its actual TPA top. Sample
// its user stack and real BDOS entries only while it runs, from its entry at
// 0100h to its warm boot. SHELL.COM is loaded at 0100h again after it, so
// only the first program run after the line counts.
// OS private stacks lie above that top and keep their own qualification.
function compile(m, command) {
  const top = word(m, 6), original = m.step.bind(m), entry = m.sym("BENTRY");
  let low = top, samples = 0, bdos = 0, running = false, done = false;
  m.step = () => {
    const sp = m.cpu.cpu.sp & 0xffff;
    if (m.pc === 0x100 && !done) running = true;
    else if (m.pc === 0 && running) { running = false; done = true; }
    if (running && sp >= 0x100 && sp <= top) {
      low = Math.min(low, sp); samples++;
      if (m.pc === entry) bdos++;
    }
    return original();
  };
  try {
    const out = m.command(command, LONG);
    const result = { top, depth: top - low, samples, bdos, out };
    console.log(JSON.stringify({ command, ...result }));
    assert.ok(samples > 0 && bdos > 0, "compiler calls actual Tecos BDOS with its user stack");
    assert.ok(result.depth <= 400, `TAS user stack ${result.depth}/400`);
    return out;
  } finally { m.step = original; }
}

for (const constrained of [false, true]) test(`pinned TAS HEX runs in MON3 at original and overridden bases${constrained ? " with SHELL.COM, and VDP.SVC resident" : ""}`, { skip: TAS.skip, timeout: 900_000 }, async () => {
  const { m, image } = await target(PIC, "PIC", constrained);
  assert.match(compile(m, "TAS PIC PIC.HEX"), /PIC\.HEX written/);
  const raw = Buffer.from(volume(image, "A").read("PIC.HEX")), hex = parse(raw);
  assert.deepEqual([...hex.map], [[0x2000, 0x3e], [0x2001, 0x5a], [0x2002, 0x18], [0x2003, 0x0c], [0x2010, 0xc9]]);
  assert.equal(sha(hex.bytes), "668d2bc3634cd2822249c4e9eeebc1a0d39193ab832b2516b1e575ff3b634376");
  if (!constrained) m.command("MON3.SVC");
  const table = findMon3(m);
  for (const base of [0x2000, 0x5000]) {
    m.write(base + 4, 0xa5); // A gap canary, not a loader or program patch.
    const r = loadHex(m, table, `PIC.HEX${base === 0x2000 ? "" : " 5000"}`, base);
    assert.deepEqual([r.carry, r.a, r.hl, r.de], [false, 0, base, base + 0x11]);
    assert.deepEqual([...bytesAt(m, base, 4)], [0x3e, 0x5a, 0x18, 0x0c]);
    assert.equal(m.read(base + 4), 0xa5);
    const run = callSvc(m, base);
    assert.equal(run.a, 0x5a);
  }
  assert.deepEqual(m.violations, []);
});

const holes = n => `ORG $2000\nDS 1\nDB 3\n${Array.from({ length: n - 1 }, (_, k) => {
  const i = k + 1;
  return `ORG $${(0x2001 + 2 * i).toString(16)}\nDB ${(17 * i + 3) & 255}\n`;
}).join("")}`;

test("pinned TAS HEX preserves 1024 gaps on the real OS with resident services", { skip: TAS.skip, timeout: 900_000 }, async () => {
  const { m, image } = await target(holes(1024), "MANY", true);
  assert.match(compile(m, "TAS MANY MANY.HEX"), /MANY\.HEX written/);
  const hex = parse(Buffer.from(volume(image, "A").read("MANY.HEX")));
  assert.deepEqual([...hex.map], Array.from({ length: 1024 }, (_, i) => [0x2001 + 2 * i, (17 * i + 3) & 255]));
  const table = findMon3(m);
  m.write(0x4fff, 0xa5); // The leading DS1 hole lies before the lowest data.
  for (let i = 0; i < 2047; i++) m.write(0x5000 + i, 0xa5);
  const r = loadHex(m, table, "MANY.HEX 5000", 0x5000);
  assert.deepEqual([r.carry, r.a, r.hl, r.de], [false, 0, 0x5000, 0x57ff]);
  assert.equal(m.read(0x4fff), 0xa5, "the leading reserved byte is untouched");
  for (let i = 0; i < 2047; i++) assert.equal(m.read(0x5000 + i), i % 2 ? 0xa5 : (17 * (i / 2) + 3) & 255);
  assert.deepEqual(m.violations, []);
});

test("pinned TAS HEX arena refusal on the real OS keeps old output/debug and removes work files", { skip: TAS.skip, timeout: 900_000 }, async () => {
  const { m, image } = await target(holes(8192), "HUGE", true, {
    "HUGE.HEX": Buffer.from(":00000001FF\r\n"), "HUGE.TBG": Buffer.from("previous debug"),
  });
  const a = volume(image, "A");
  const before = [Buffer.from(a.read("HUGE.HEX")), Buffer.from(a.read("HUGE.TBG"))];
  assert.match(compile(m, "TAS HUGE HUGE.HEX"), /out of memory/);
  assert.equal(word(m, m.sym("PRGCODE")), 0xff00);
  assert.deepEqual(Buffer.from(volume(image, "A").read("HUGE.HEX")), before[0]);
  assert.deepEqual(Buffer.from(volume(image, "A").read("HUGE.TBG")), before[1]);
  assert.ok(volume(image, "A").list().every(f => !/\.\$\$[H$D]$/.test(f.name)), "no assembler work file remains");
  assert.deepEqual(m.violations, []);
});
