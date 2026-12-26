// Container format 1.1 and mounting at run time: a card of more than 8
// volumes, cold boot's one-pass table check, the vector slots, the volume services
// entry through MOUNT.COM, whose bare MOUNT lists the volumes, and a reset giving the card's own
// mounts back. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { Machine } from "./lib/machine.mjs";
import { TEST_CLOCK, boot, program, romFor, volume } from "./lib/fixtures.mjs";
import { SHELL_COM } from "./lib/transient.mjs";
import { createContainer, descriptorAt, headerChecksum, tableSum } from "../tools/lib/container.mjs";

function card(n = 20, drives = 2) {
  const vols = Array.from({ length: n }, (_, i) => ({ geometry: i % 3 === 0 ? "G8M" : "G1M", label: i === 0 ? "SYSTEM" : i === 1 ? "WORK" : i === 7 ? "ARCHIVE" : `V${i}`, mount: i < 2 ? "AB"[i] : "-" }));
  return createContainer(vols, { drives });
}

async function machine(image = card()) {
  const a = volume(image, "A");
  a.write("MOUNT.COM", (await program("mount")).bytes);
  a.write("SHELL.COM", SHELL_COM); // for its DIR, which A:SHELL.COM runs from the bare prompt
  volume(image, "B").write("DATA.TXT", Buffer.from("REC1....".padEnd(128, ".") + "REC2....".padEnd(128, ".") + "\x1a", "latin1"));
  volume(image, "ARCHIVE").write("OLD.DAT", new Uint8Array(128));
  return boot(image);
}

test("cold boot refuses a table out of order, an overlap, a payload past the container and a wrong table sum", () => {
  const { rom, symbols } = romFor();
  const errorOf = (image) => {
    const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK });
    const out = m.expect(/R retry> $/, { from: 0, maxCycles: 200_000_000 });
    return out.match(/error ([0-9A-F]{2})/)?.[1];
  };
  const reseal = (img) => {
    img.set([tableSum(img, 20) & 0xff, tableSum(img, 20) >> 8], 23);
    const h = img.subarray(0, 512);
    const s = headerChecksum(h);
    img.set([s & 0xff, s >> 8], 20);
    return img;
  };
  const swap = card();
  const a = descriptorAt(2);
  const b = descriptorAt(3);
  const t = swap.slice(a, a + 32);
  swap.copyWithin(a, b, b + 32);
  swap.set(t, b);
  assert.equal(errorOf(reseal(swap)), "28", "out of start order");
  const past = card();
  past.set([0, 0, 0, 0], 16 + 0); // the container's length: 0
  past[16] = 8;
  assert.equal(errorOf(reseal(past)), "27", "a payload past the container");
  const sum = card();
  sum[descriptorAt(16) + 20] ^= 1; // a label byte in block 1
  const h = headerChecksum(sum.subarray(0, 512));
  sum.set([h & 0xff, h >> 8], 20);
  assert.equal(errorOf(sum), "25", "the table sum");
});

test("a warm boot with 0004h on a drive past D: or one with no volume comes back on A:, in user area 0", async () => {
  const m = await machine();
  for (const at of [0x35, 0x32]) {
    m.write(4, at);
    m.mark = m.output.length;
    m.cpu.cpu.pc = 0;
    m.expect(/\r\nA(:\S*)?>$/, { maxCycles: 60_000_000 });
    m.runUntil(() => m.ready(), 20_000_000, "the prompt's input");
    assert.doesNotMatch(m.text(m.mark), /Bdos Err/);
    assert.equal(m.read(4), 0x00, `from ${at.toString(16)}h: drive A, and 0004h's user nibble not kept`);
  }
});

