// BIOS WRITE and the write type: a newly allocated block is not read before
// its first write, and admitted API calls service pending data before normal
// work. Emulator evidence, calling the BDOS directly from a returned input.

import { test } from "node:test";
import assert from "node:assert/strict";
import { boot, standardCard, volume } from "./lib/fixtures.mjs";
import { rig as callRig } from "./lib/warmboot.mjs";
import { finishBarePrompt, publicContext } from "./lib/public-caller.mjs";

const BACK = 0x0f00;
const STACK = 0x1000;
const FCB = 0x005c;
const DMA = 0x0080;

/** A machine on a fresh standard card, with a BDOS caller and an SD count. */
function rig() {
  const image = standardCard();
  const m = boot(image);
  const normalization = finishBarePrompt(m);
  const counts = { reads: 0, writes: 0, readBlocks: [], commits: [] };
  const lba = m.sym("SDLBA");
  const word = at => m.read(at) | (m.read(at + 1) << 8);
  const sdread = m.sym("SDREAD");
  const sdwrite = m.sym("SDWRITE");
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === sdread) {
      counts.reads += 1;
      counts.readBlocks.push(word(lba) + word(lba + 2) * 0x10000);
    }
    else if (m.pc === sdwrite) counts.writes += 1;
    return step();
  };
  const commit = m.sd.commitWrite.bind(m.sd);
  m.sd.commitWrite = () => {
    const { start, buffer } = m.sd.writeState;
    const payload = Uint8Array.from(buffer);
    commit();
    counts.commits.push({ block: start / 512, response: m.sd.pendingResponse[0], matches: Buffer.compare(image.subarray(start, start + 512), payload) === 0 });
  };
  const bdos = (c, de = FCB, after) => {
    publicContext(m);
    const cpu = m.cpu.cpu;
    const saved = { pc: cpu.pc, sp: cpu.sp };
    m.write(STACK - 2, BACK & 0xff);
    m.write(STACK - 1, BACK >> 8);
    Object.assign(cpu, { c, d: de >> 8, e: de & 0xff, sp: STACK - 2, pc: 0x0005 });
    m.runUntil(() => m.pc === BACK, 200_000_000, `BDOS ${c}`);
    publicContext(m);
    const a = cpu.a;
    Object.assign(cpu, saved);
    after?.();
    return a;
  };
  const name = (n) => {
    const fcb = [0, ...Buffer.from(n.padEnd(11)), ...new Array(24).fill(0)];
    fcb.forEach((v, i) => m.write(FCB + i, v));
  };
  const record = (r) => {
    for (let k = 0; k < 128; k += 1) m.write(DMA + k, (r * 131 + k * 7 + 1) & 0xff);
  };
  return { image, m, counts, bdos, name, record, normalization };
}

/** The card block of record R, from the FCB's allocation map (16-bit on G1M). */

/** BIOS WRITE, through the RAM jump table, replaced by LD A,1 / RET: every write fails. Returns the restore. */
function failWrites(m) {
  const at = m.sym("RAMBIOS") + 0x2b;
  const was = [m.read(at), m.read(at + 1)];
  [0x3e, 0x01, 0xc9].forEach((v, i) => m.write(0x0e00 + i, v));
  m.write(at, 0x00);
  m.write(at + 1, 0x0e);
  return () => was.forEach((v, i) => m.write(at + i, v));
}

test("a zero-filling write whose block fails returns the error with the program's DMA address back in the BIOS (KE-176)", () => {
  const image = standardCard();
  volume(image, "A").write("DATA.DAT", new Uint8Array(128).fill(0x5a));
  const r = callRig(image);
  const { m } = r;
  [0, ...Buffer.from("DATA    DAT"), ...new Array(24).fill(0)].forEach((v, i) => m.write(0x0200 + i, v));
  assert.notEqual(r.bdos(15, 0x0200), 0xff, "DATA.DAT opened through a second FCB");
  r.bdos(45, 0xff);
  r.fcb(0, "NEW     DAT");
  assert.notEqual(r.bdos(22), 0xff);
  const restore = failWrites(m);
  assert.equal(r.bdos(40), 0xff, "function 40: the block's zeroing fails, the error returned");
  restore();
  for (let k = 0; k < 128; k += 1) m.write(DMA + k, 0);
  assert.equal(r.bdos(20, 0x0200), 0, "DATA.DAT's first record read, with no directory read before it");
  assert.deepEqual(Array.from({ length: 128 }, (_, k) => m.read(DMA + k)), new Array(128).fill(0x5a), "the record is at the program's DMA address");
});

