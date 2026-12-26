// DEMO.ASM, the card's demo source: TAS DEMO on Tecos builds it from
// the card into the expected DEMO.COM, byte for byte. Both includes
// live on the same volume as DEMO.ASM. TAS.COM is a
// pinned input (test/inputs.json).

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ABI, ROOT } from "./lib/fixtures.mjs";

const SOURCE = readFileSync(resolve(ROOT, "programs/DEMO.ASM"), "utf8");

test("DEMO.ASM links local hardware routines, with abi.inc's names at abi.inc's values, and fits the editor", () => {
  const equs = [...SOURCE.matchAll(/^(\w+) +EQU +(\$[0-9A-F]+|\d+)/gm)].filter(([, n]) => n in ABI);
  assert.ok(equs.length >= 8);
  for (const [, name, v] of equs) assert.equal(Number(v.replace("$", "0x")), ABI[name], name);
  assert.deepEqual([...SOURCE.matchAll(/^%INCLUDE "([^"\n]+)"/gm)].map(([, file]) => file), ["DIGTONE.INC", "RTC.INC"]);
  // The assembly style's file limit, which keeps a source editable in TED's
  // text room on the smallest system; TED has 33,466 bytes on the starter card.
  assert.ok(Buffer.byteLength(SOURCE) <= 24_576, "the style's 24,576-byte limit");
  assert.ok(SOURCE.split("\n").every((line) => line.length <= 40), "fits 40 columns");
  assert.ok(!SOURCE.includes("\t"), "spacing is independent of tab stops");
});

