// CP/M 3's extras (KS36c): function 44's count of 1, 46's free space from the
// allocation vector, 99's refusal, and the user number in the prompt. Emulator
// evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createContainer } from "../tools/lib/container.mjs";
import { boot, volume } from "./lib/fixtures.mjs";

/** SYSTEM on A:, WORK on B: with a file on each. */
function card() {
  const image = createContainer([
    { geometry: "G2M", label: "SYSTEM", mount: "A" },
    { geometry: "G2M", label: "WORK", mount: "B" },
  ]);
  volume(image, "A").write("KEEP.DAT", new Uint8Array(5000).fill(0xaa));
  volume(image, "B").write("BIG.DAT", new Uint8Array(70000).fill(0xbb));
  return image;
}

/** BDOS function FN with DE from a stub at 3000h: A, and HL. */
function bdos(m, fn, de) {
  const code = [0x0e, fn, 0x11, de & 0xff, de >> 8, 0xcd, 0x05, 0x00];
  [...code, 0x18, 0xfe].forEach((v, i) => m.write(0x3000 + i, v));
  m.cpu.cpu.sp = 0x3000;
  m.cpu.cpu.pc = 0x3000;
  m.runUntil(() => m.pc === 0x3000 + code.length, 400_000_000, `function ${fn}`);
  return { a: m.cpu.cpu.a, hl: (m.cpu.cpu.h << 8) | m.cpu.cpu.l };
}

test("function 44: a count of 1 succeeds, any other returns FFh", () => {
  const m = boot(card());
  assert.equal(bdos(m, 44, 1).a, 0);
  for (const n of [0, 2, 16, 128]) assert.equal(bdos(m, 44, n).a, 0xff, `count ${n}`);
});

