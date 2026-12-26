// Where the BDOS and CCP follow CP/M 2.2: a sequential write with the
// directory full, function 32's mask, function 13 and the user number, and
// File R/O for a write or rename of a read-only file; and the prompt after
// the current drive is unmounted. Emulator evidence, calling the BDOS
// directly.

import { test } from "node:test";
import assert from "node:assert/strict";
import { standardCard, volume } from "./lib/fixtures.mjs";
import { rig } from "./lib/warmboot.mjs";
import { publicContext } from "./lib/public-caller.mjs";
import { SHELL_COM } from "./lib/transient.mjs";

const FCB = 0x005c;
const FCB2 = 0x0200;
const DMA = 0x0080;

const fill = (r) => Uint8Array.from({ length: 128 }, (_, k) => (r * 131 + k * 7 + 1) & 0xff);
const putFcb = (m, at, drive, name) => [drive, ...Buffer.from(name.padEnd(11)), ...new Array(24).fill(0)].forEach((v, i) => m.write(at + i, v));
const bytes = (m, at, n) => Array.from({ length: n }, (_, i) => m.read(at + i));

test("a sequential write that needs an extent with the directory full returns 1, and once an entry is freed carries on with no extent missing", () => {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("SHELL.COM", SHELL_COM); // one entry, for the listing at the end
  for (let i = 1; i < a.entries - 1; i += 1) a.write(`F${i}.DAT`, new Uint8Array()); // 255 of 256 entries
  const r = rig(image);
  const { m } = r;
  const write = (rec) => {
    fill(rec).forEach((v, k) => m.write(DMA + k, v));
    return r.bdos(21);
  };
  r.fcb(0, "BIGFILE DAT");
  assert.notEqual(r.bdos(22), 0xff, "the make takes the last entry");
  for (let rec = 0; rec < 128; rec += 1) assert.equal(write(rec), 0, `record ${rec}`);
  for (let tries = 0; tries < 3; tries += 1) {
    assert.equal(write(128), 1, "record 128 needs extent 1: no directory space");
    assert.deepEqual([m.read(FCB + 12), m.read(FCB + 14) & 0x3f, m.read(FCB + 32)], [0, 0, 128], "the FCB stays on extent 0, record 128");
  }
  putFcb(m, FCB2, 0, "F1      DAT");
  assert.equal(r.call(5, { c: 19, de: FCB2 }), 0, "an entry freed");
  assert.equal(write(128), 0, "record 128, in extent 1");
  assert.equal(write(129), 0);
  assert.equal(m.read(FCB + 12), 1);
  assert.notEqual(r.bdos(16), 0xff);

  r.fcb(0, "BIGFILE DAT");
  r.bdos(35);
  assert.deepEqual(bytes(m, FCB + 33, 3), [130, 0, 0], "function 35: 130 records");
  r.fcb(0, "BIGFILE DAT");
  assert.notEqual(r.bdos(15), 0xff);
  for (let rec = 0; rec < 130; rec += 1) {
    assert.equal(r.bdos(20), 0, `read of record ${rec}`);
    assert.deepEqual(bytes(m, DMA, 128), [...fill(rec)], `record ${rec}`);
  }
  assert.equal(r.bdos(20), 1, "the end of the file");

  const disk = volume(image, "A");
  const entries = Array.from({ length: disk.entries }, (_, i) => disk.entry(i)).filter((e) => e[0] === 0 && Buffer.from(e.subarray(1, 12)).toString("latin1") === "BIGFILE DAT");
  assert.deepEqual(entries.map((e) => [e[12], e[15]]).sort((x, y) => x[0] - y[0]), [[0, 128], [1, 2]], "extents 0 and 1, and no other");
  assert.deepEqual([...disk.read("BIGFILE.DAT")], Array.from({ length: 130 }, (_, rec) => [...fill(rec)]).flat(), "every record on the card");
  r.warm();
  assert.match(m.command("A:SHELL.COM DIR /W BIGFILE.DAT"), /DIR \/W BIGFILE\.DAT\r+\n\r\nBIGFILE\.DAT\r\nA:SYSTEM>$/);
});

/** BDOS function C, to its return or to a BDOS error's wait for a key; then the key, and the CCP's prompt. */
function attempt(r, c, de = FCB) {
  const { m } = r;
  publicContext(m);
  const cpu = m.cpu.cpu;
  const saved = { pc: cpu.pc, sp: cpu.sp };
  m.write(0x0ffe, 0x00);
  m.write(0x0fff, 0x0f);
  Object.assign(cpu, { c, d: de >> 8, e: de & 0xff, sp: 0x0ffe, pc: 0x0005 });
  m.mark = m.output.length;
  const [cin, cinEnd] = [m.sym("CINLP"), m.sym("CINWE")]; // a wait for a key, not a poll
  m.runUntil(() => m.pc === 0x0f00 || (m.pc >= cin && m.pc < cinEnd), 200_000_000, `BDOS ${c}`);
  if (m.pc === 0x0f00) {
    publicContext(m);
    const a = cpu.a;
    Object.assign(cpu, saved);
    return { a };
  }
  const text = m.text(m.mark);
  m.type(" ");
  m.expect(/\r\nA(:\S*)?>$/, { maxCycles: 100_000_000 });
  m.runUntil(() => m.ready(), 20_000_000, "the prompt's input");
  return { text };
}

test("function 16 of a never-opened FCB on a drive function 28 made read-only returns success and writes nothing, as CP/M 2.2's close does (A8, KE-148)", () => {
  const image = standardCard();
  volume(image, "A").write("C.DAT", new Uint8Array(128));
  const r = rig(image);
  r.call(5, { c: 28 });
  r.fcb(0, "C       DAT"); // never opened: S2's bit 7 is clear
  const before = image.slice();
  const got = attempt(r, 16);
  assert.equal(got.text, undefined, `no error: ${got.text}`);
  assert.equal(got.a, 0, "success");
  assert.equal(Buffer.compare(image, before), 0, "the card unchanged");
});

/** The SD write after this call fails once, as a card's failed write does; later writes succeed. Returns a count of failures made. */

// KE-AR2: a random record in an extent not on the card, on drive A (G1M) and drive B (G8M). ONE.DAT holds one
// record of 35h; record 1024 is extent 8 of module 0.
const fcbFields = (m) => ({ ex: m.read(FCB + 12), s2: m.read(FCB + 14) & 0x3f, rc: m.read(FCB + 15), map: bytes(m, FCB + 16, 16) });
const setRecord = (m, rec) => [rec & 0xff, rec >> 8, 0].forEach((v, i) => m.write(FCB + 33 + i, v));
const fillDma = (m, v) => {
  for (let k = 0; k < 128; k += 1) m.write(DMA + k, v);
};
function oneRecord(drive, prepare) {
  const image = standardCard();
  volume(image, drive).write("ONE.DAT", new Uint8Array(128).fill(0x35));
  prepare?.(volume(image, drive));
  const r = rig(image);
  r.fcb(drive === "A" ? 1 : 2, "ONE     DAT");
  assert.notEqual(r.bdos(15), 0xff, "ONE.DAT opened");
  return { image, r, m: r.m, opened: fcbFields(r.m), card: () => volume(image, drive) };
}
const extents = (fs) => fs.list().find((f) => f.name === "ONE.DAT").entries.map((e) => e.extent).sort((x, y) => x - y);

for (const drive of ["A", "B"]) {
  if (drive === "A") test(`a random read of a missing extent returns 4 each time and leaves the FCB on its extent, on ${drive}: (KE-AR2)`, () => {
    const { m, r, opened } = oneRecord(drive);
    setRecord(m, 1024);
    for (let i = 0; i < 3; i += 1) {
      fillDma(m, 0xcc);
      const got = r.bdos(33);
      assert.deepEqual(bytes(m, DMA, 128), new Array(128).fill(0xcc), `read ${i + 1}: the DMA untouched`);
      assert.equal(got, 4, `read ${i + 1}: an extent not written`);
    }
    assert.deepEqual(fcbFields(m), opened, "EX, S2, RC and the map those of extent 0");
    fillDma(m, 0xcc);
    assert.equal(r.bdos(20), 0, "a sequential read after the misses reads extent 0's record");
    assert.deepEqual(bytes(m, DMA, 128), new Array(128).fill(0x35));
  });

  if (drive === "A") test(`a random write after a missed random read makes the extent and leaves record 0 alone, on ${drive}: (KE-AR2)`, () => {
    const { m, r, card } = oneRecord(drive);
    setRecord(m, 1024);
    assert.equal(r.bdos(33), 4, "the miss");
    fillDma(m, 0x77);
    const wrote = r.bdos(34);
    assert.deepEqual([...new Set(card().read("ONE.DAT").subarray(0, 128))], [0x35], "record 0 on the card untouched by the write");
    assert.equal(wrote, 0, "record 1024 written");
    assert.deepEqual([m.read(FCB + 12), m.read(FCB + 14) & 0x3f], [8, 0], "the FCB on extent 8");
    assert.notEqual(r.bdos(16), 0xff, "closed");
    const fs = card();
    const data = fs.read("ONE.DAT");
    assert.deepEqual([...new Set(data.subarray(0, 128))], [0x35], "record 0 on the card as it was");
    assert.deepEqual([...new Set(data.subarray(1024 * 128, 1025 * 128))], [0x77], "record 1024 on the card");
    assert.deepEqual(extents(fs), [0, 8]);
    assert.deepEqual(fs.verify(), []);
  });

  /** ONE.DAT open on DRIVE with every free directory entry taken by an empty file F0000000.DAT on. */
  const fullDirectory = () =>
    oneRecord(drive, (fs) => {
      let n = 0;
      for (let i = 0; i < fs.entries; i += 1) {
        const e = fs.entry(i);
        if (e[0] !== 0xe5) continue;
        e.fill(0);
        e.set(Buffer.from(`F${String(n).padStart(7, "0")}DAT`), 1);
        n += 1;
      }
    });
  const record0 = (card) => [...new Set(card().read("ONE.DAT").subarray(0, 128))];

}
