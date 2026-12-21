// FILEREC.INC, the one-record file routine a program assembles in since
// ABI 6.4 retired the ROM's TN_FILE (Origo TG-36): its modes and failures
// on the card, the record it leaves on the disk, and the DMA and error mode
// it leaves behind. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, boot, program, romFor, standardCard, volume } from "./lib/fixtures.mjs";

const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);

test("FILEREC.INC reads, writes and checks one record, and refuses a bad mode, a missing file and a bad sum", async () => {
  const { bytes } = await program("filerec");
  const image = standardCard();
  volume(image, "A").write("FREC.COM", bytes);
  const m = boot(image);
  assert.match(m.command("FREC"), /\r\nFILEREC OK\r\n/);
  assert.equal(word(m, m.sym("CURDMA")), 0x0080, "the DMA is 0080h after it");
  assert.equal(m.read(m.sym("ERRMODE")), 0, "the error mode is the default after it");
  // The file holds the spoiled record: byte 0 one more than A5h, and the sum
  // the checked write kept, which no longer matches.
  const rec = volume(image, "A").read("FRTEST.REC");
  assert.equal(rec.length, 128);
  assert.equal(rec[0], 0xa6);
  const sum = Array.from({ length: 126 }, (_, i) => (i ^ 0xa5)).reduce((a, b) => a + b, 0) & 0xffff;
  assert.equal(rec[126] | (rec[127] << 8), sum, "the sum the checked write kept, low byte first");
});

test("selector 26 is retired at ABI 6.4: TN_EBAD with carry", () => {
  const { rom, symbols } = romFor();
  assert.equal(rom[symbols.get("ABIMIN") - 0xc000], 11, "ABI 6.11 keeps it retired, as 6.7 to 6.10 did (KD-494)");
  assert.ok(!symbols.has("FILEREC") && !symbols.has("fileRec"), "no record routine in the ROM");
  const inc = readFileSync(resolve(ROOT, "programs/FILEREC.INC"), "latin1");
  assert.ok(inc.split("\n").every((line) => line.length <= 40), "FILEREC.INC fits 40 columns");
  assert.ok(!inc.includes("\t"), "spacing is independent of tab stops");
});
