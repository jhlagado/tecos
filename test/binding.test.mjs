// The TEC-OS binding is shown to fail before it gates anything: on a ROM that
// is not the pinned one, on an assembler that miscompiles, on a program that
// writes to ROM and on a program that never returns. The known-good runs
// beside them show that the same checks pass when nothing is wrong.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, card, boot, run, readFile, rom, verifyRom } from "../tools/tecos.mjs";
import { desktopAtom, compareCom } from "../tools/desktop.mjs";

const ATOM = readFileSync(resolve(ROOT, "build/atom/ATOM.COM"));
const HELLO = Buffer.from('ORG $100\nLD DE,MESSAGE\nLD C,9\nCALL 5\nRET\nMESSAGE: DB "HELLO FROM ATOM",13,10,"$"\n');

// Flipping bit 0 of the byte at 205Ch, inside the encoder (enload.asm), turns
// a CALL into CALL Z. Atom still runs and still reports HELLO.COM written,
// but the image is wrong. Found by a scan of single-bit mutations.
const MUTATION = { address: 0x205c, xor: 0x01 };

function atomOnMachine(atomCom) {
  const image = card({ "ATOM.COM": atomCom, "HELLO.ASM": HELLO });
  const m = boot(image);
  const r = run(m, "ATOM HELLO");
  return { r, com: readFile(image, "HELLO.COM"), m };
}

test("the ROM in use is the pinned one, and another is refused", () => {
  const { rom: bytes } = rom();
  assert.equal(verifyRom(bytes), bytes);
  const other = Buffer.from(bytes);
  other[0x100] ^= 0xff;
  assert.throws(() => verifyRom(other), /is not the pinned/);
});

test("pinned ATOM.COM on the machine matches desktop Atom, and the counters see the disk", () => {
  const desktop = desktopAtom({ "HELLO.ASM": HELLO }, "HELLO.ASM", ["HELLO.COM"]);
  assert.ok(desktop.ok, desktop.stderr);
  const { r, com, m } = atomOnMachine(ATOM);
  assert.match(r.output, /HELLO\.COM written/);
  const c = compareCom(com, desktop.outputs["HELLO.COM"]);
  assert.ok(c.same, c.reason);
  assert.ok(r.blockReads > 45, `${r.blockReads} block reads: ATOM.COM alone is 45 blocks`);
  assert.ok(r.blockWrites > 0);
  assert.ok(r.diskCycles > 0 && r.diskCycles < r.osCycles && r.osCycles < r.cycles);
  assert.match(run(m, "HELLO").output, /HELLO FROM ATOM/);
});

test("a miscompiling ATOM.COM is caught by the comparison", () => {
  const bad = Buffer.from(ATOM);
  bad[MUTATION.address - 0x100] ^= MUTATION.xor;
  const desktop = desktopAtom({ "HELLO.ASM": HELLO }, "HELLO.ASM", ["HELLO.COM"]);
  const { r, com } = atomOnMachine(bad);
  assert.match(r.output, /HELLO\.COM written/, "the mutant must still run, or the case tests nothing");
  const c = compareCom(com, desktop.outputs["HELLO.COM"]);
  assert.equal(c.same, false);
});

test("a program that writes to ROM fails the run", () => {
  // LD A,0; LD (C000h),A; RET
  const image = card({ "ROMW.COM": Buffer.from([0x3e, 0x00, 0x32, 0x00, 0xc0, 0xc9]) });
  const m = boot(image);
  assert.throws(() => run(m, "ROMW"), /memory violations/);
});

test("a program that never returns fails the run", () => {
  // JR $
  const image = card({ "SPIN.COM": Buffer.from([0x18, 0xfe]) });
  const m = boot(image);
  assert.throws(() => run(m, "SPIN", { maxCycles: 20_000_000 }), /within 20000000 cycles/);
});
