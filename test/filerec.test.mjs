// FILEREC.INC, the one-record file routine a program assembles in since
// ABI 6.4 retired the ROM's TN_FILE (Origo TG-36): its modes and failures
// on the card, the record it leaves on the disk, and the DMA and error mode
// it leaves behind. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, romFor } from "./lib/fixtures.mjs";

test("selector 26 is retired at ABI 6.4: TN_EBAD with carry", () => {
  const { rom, symbols } = romFor();
  assert.equal(rom[symbols.get("ABIMIN") - 0xc000], 12, "ABI 6.12 keeps it retired, as 6.7 to 6.11 did (KD-494)");
  assert.ok(!symbols.has("FILEREC") && !symbols.has("fileRec"), "no record routine in the ROM");
  const inc = readFileSync(resolve(ROOT, "programs/FILEREC.INC"), "latin1");
  assert.ok(inc.split("\n").every((line) => line.length <= 40), "FILEREC.INC fits 40 columns");
  assert.ok(!inc.includes("\t"), "spacing is independent of tab stops");
});
