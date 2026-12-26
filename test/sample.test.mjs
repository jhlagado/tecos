// SAMPLE.ASM (KD-177), the starter's first program: TAS builds it on Tecos
// at ABI 5, and it runs on the VDP board: hello through the BDOS, the
// screen's size from INFO, a line on the LCD, the digits and a beep, then the
// prompt. Its table names are abi.inc's, at abi.inc's values. Emulator
// evidence. TAS.COM is a pinned input (test/inputs.json).

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ABI, ROOT } from "./lib/fixtures.mjs";

const SOURCE = readFileSync(resolve(ROOT, "programs/SAMPLE.ASM"), "utf8");

test("SAMPLE.ASM's table names are abi.inc's, at abi.inc's values, and it fits the style's limits", () => {
  const equs = [...SOURCE.matchAll(/^(\w+) +EQU +(\$[0-9A-F]+|\d+)/gm)].filter(([, n]) => n !== "BDOS");
  assert.ok(equs.length >= 5); // the digits and tone went with DIGTONE.INC at ABI 6.2
  for (const [, name, v] of equs) assert.equal(Number(v.replace("$", "0x")), ABI[name], name);
  assert.ok(Buffer.byteLength(SOURCE) <= 24_576);
  assert.ok(SOURCE.split("\n").every(line => line.length <= 40), "fits 40 columns");
  assert.ok(!SOURCE.includes("\t"), "spacing is independent of tab stops");
});

