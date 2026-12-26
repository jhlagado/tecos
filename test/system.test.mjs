// Tecos on the Debug80 TEC-1G model: boot, reset, diagnostics, the CCP,
// BDOS file functions and exchange with the PC tools. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { Machine } from "./lib/machine.mjs";
import { SHELL_COM } from "./lib/transient.mjs";
import { PUT_COM, boot, program, romFor, standardCard, volume } from "./lib/fixtures.mjs";
import { createContainer } from "../tools/lib/container.mjs";

const SLOW = { timeout: 900_000 };

/** IMAGE with PUT.COM on A:, for a test that writes a file from the prompt. */
const withPut = (image) => (volume(image, "A").write("PUT.COM", PUT_COM), image);
/** IMAGE with SHELL.COM on A: too: its DIR /W, run by name, lists a drive from the bare prompt. */
const withDir = (image) => (volume(image, "A").write("SHELL.COM", SHELL_COM), withPut(image));
const DIRW = "A:SHELL.COM DIR /W";

function noViolations(m) {
  assert.deepEqual(m.violations, [], "no writes to ROM or under the boot overlay");
}

test("the diagnostic console echoes a digit as the digit, and a lower-case r retries (KE-195)", () => {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols });
  m.expect(/R retry> $/, { from: 0, maxCycles: 80_000_000 });
  m.type("1");
  assert.match(m.expect(/R retry> $/), /^1\r\n/, "the key as typed, on its own line");
  m.type("r");
  assert.match(m.expect(/R retry> $/), /error 01/, "a retry");
});

test("without RAM at 8000h-BFFFh the boot says so on the serial console and stops", () => {
  const { rom, symbols } = romFor();
  const m = new Machine({ rom, symbols, sdImage: standardCard(), windowRam: false });
  m.runUntil(() => m.pc === m.sym("RAMSTOP"), 20_000_000, "RAMSTOP");
  const stop = m.cycles + 2_000_000;
  m.runUntil(() => m.cycles >= stop);
  assert.equal(m.serialText(), "\r\nTecos needs 64K RAM\r\n");
  assert.equal(m.pc, m.sym("RAMSTOP"));
});

test("a standard-capacity card (byte addressing) works", () => {
  const m = boot(withDir(standardCard()), { highCapacity: false });
  m.command("PUT 3 SC.COM");
  assert.match(m.command(DIRW), /SC\.COM/);
  noViolations(m);
});

const G2M = (mount, label) => ({ geometry: "G2M", label, mount });
const G8M = (mount, label) => ({ geometry: "G8M", label, mount });
const CARDS = [
  // ABI 6.6 (KD-488): each 119 bytes higher for the ROM's LCD console (B87Eh, B83Eh and B5BEh before).
  // ABI 6.5 (KD-485): each 114 bytes lower for the ROM's GLCD console's state (B8F0h, B8B0h and B630h before).
  { name: "the two-volume reference card", volumes: [G2M("A", "SYSTEM"), G8M("B", "WORK")], entry: 0xb8f6 },
  { name: "the reference card with C:", volumes: [G2M("A", "SYSTEM"), G8M("B", "WORK"), G2M("C", "MORE")], entry: 0xb8b6 },
  { name: "four 8 MiB volumes", volumes: ["A", "B", "C", "D"].map((d) => G8M(d, `VOL${d}`)), entry: 0xb636 },
];

test("on a card of four 8 MiB volumes the BDOS probe passes", SLOW, async () => {
  const image = withDir(createContainer(CARDS[2].volumes));
  volume(image, "A").write("PROBE.COM", (await program("probe")).bytes);
  const m = boot(image);
  const out = m.command("PROBE", { maxCycles: 2_000_000_000 });
  const results = out.match(/T\d\d (ok|FAIL)/g);
  assert.equal(results.length, 16);
  assert.deepEqual(results.filter((r) => r.endsWith("FAIL")), []);
  m.command("D:", { prompt: /\r\nD(:\S*)?>$/ });
  m.command("PUT 2 X.COM", { prompt: /\r\nD(:\S*)?>$/ });
  assert.match(m.command(DIRW, { prompt: /\r\nD(:\S*)?>$/ }), /X\.COM/);
  for (const d of ["A", "B", "C", "D"]) assert.deepEqual(volume(image, d).verify(), []);
  noViolations(m);
});

/** Call BDOS function c from the prompt with DE, returning A; the FCB is at 1000h, the DMA record at 2000h. */
function bdosCall(m, c, de = 0) {
  const cpu = m.cpu.cpu;
  const saved = { pc: cpu.pc, sp: cpu.sp };
  m.write(0x0efe, 0x00);
  m.write(0x0eff, 0x0f);
  Object.assign(cpu, { c, d: de >> 8, e: de & 0xff, sp: 0x0efe, pc: 0x0005 });
  m.runUntil(() => m.pc === 0x0f00, 400_000_000, `BDOS ${c}`);
  const a = cpu.a;
  Object.assign(cpu, saved);
  return a;
}

test("sparse files and a block written after a reopen survive on both volumes", SLOW, () => {
  // Record r carries r in its first two bytes, so a record read from the
  // wrong place shows. A: has an extent mask of 0, B: of 1.
  const rec = (r) => Uint8Array.from({ length: 128 }, (_, k) => (k < 2 ? (r >> (8 * k)) & 0xff : (r * 131 + k * 7) & 0xff));
  const FCB = 0x1000;
  const DMA = 0x2000;
  const image = standardCard();
  const m = boot(image);
  const fcb = (drive, name) => {
    [drive, ...Buffer.from(name.padEnd(11))].forEach((b, i) => m.write(FCB + i, b));
    for (let i = 12; i < 36; i += 1) m.write(FCB + i, 0);
  };
  const setR = (r) => [r & 0xff, r >> 8, 0].forEach((b, i) => m.write(FCB + 33 + i, b));
  const fill = (r) => rec(r).forEach((b, k) => m.write(DMA + k, b));
  const holds = (r) => rec(r).every((b, k) => m.read(DMA + k) === b);
  bdosCall(m, 26, DMA);
  for (const [drive, d] of [[1, "A"], [2, "B"]]) {
    // Sparse: random writes in no order, with holes.
    const sparse = [300, 10, 200, 140, 70];
    fcb(drive, "SPARSE  DAT");
    bdosCall(m, 22, FCB);
    for (const r of sparse) {
      setR(r);
      fill(r);
      assert.equal(bdosCall(m, 34, FCB), 0, `${d}: write record ${r}`);
    }
    bdosCall(m, 16, FCB);
    // KE-36: a block written through a reopened FCB, then a sequential read
    // across the extent boundary before the close.
    fcb(drive, "REOPEN  DAT");
    bdosCall(m, 22, FCB);
    for (const r of [127, 200]) {
      setR(r);
      fill(r);
      bdosCall(m, 34, FCB);
    }
    bdosCall(m, 16, FCB);
    fcb(drive, "REOPEN  DAT");
    bdosCall(m, 15, FCB);
    setR(40);
    fill(40);
    bdosCall(m, 34, FCB);
    setR(126);
    bdosCall(m, 33, FCB);
    for (let i = 0; i < 3; i += 1) bdosCall(m, 20, FCB);
    bdosCall(m, 16, FCB);
    // Exactly 16 KiB and 32 KiB, sequentially.
    for (const [name, n] of [["K16     DAT", 128], ["K32     DAT", 256]]) {
      fcb(drive, name);
      bdosCall(m, 22, FCB);
      for (let r = 0; r < n; r += 1) {
        fill(r);
        bdosCall(m, 21, FCB);
      }
      bdosCall(m, 16, FCB);
    }
    // Read back on Tecos.
    for (const [name, records] of [["SPARSE  DAT", sparse], ["REOPEN  DAT", [40, 127, 200]]]) {
      fcb(drive, name);
      bdosCall(m, 15, FCB);
      for (const r of records) {
        setR(r);
        assert.equal(bdosCall(m, 33, FCB), 0, `${d}:${name.trim()} record ${r} on Tecos`);
        assert.ok(holds(r), `${d}:${name.trim()} record ${r} on Tecos`);
      }
    }
    // And on the PC.
    const v = volume(image, d);
    assert.deepEqual(v.verify(), [], `${d}: verifies`);
    for (const [name, records] of [["SPARSE.DAT", sparse], ["REOPEN.DAT", [40, 127, 200]], ["K16.DAT", [...Array(128).keys()]], ["K32.DAT", [...Array(256).keys()]]]) {
      const bytes = v.read(name);
      for (const r of records) assert.ok(Buffer.from(bytes.subarray(r * 128, r * 128 + 128)).equals(Buffer.from(rec(r))), `${d}:${name} record ${r} on the PC`);
    }
    assert.equal(v.read("K16.DAT").length, 16384);
    assert.equal(v.read("K32.DAT").length, 32768);
  }
  noViolations(m);
});

