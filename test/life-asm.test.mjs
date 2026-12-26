// LIFE.ASM, the ASM volume's Life in Z80 assembly: TAS LIFE builds it
// on the card, each generation it shows follows Life's rules, and Q
// gives the display back with the count.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT } from "./lib/fixtures.mjs";

const SOURCE = readFileSync(resolve(ROOT, "programs/LIFE.ASM"), "utf8");

test("LIFE.ASM fits the editor and 40 columns", () => {
  assert.ok(Buffer.byteLength(SOURCE) <= 24_576, "the style's 24,576-byte limit");
  assert.ok(SOURCE.split("\n").every((line) => line.length <= 40), "fits 40 columns");
  assert.ok(!SOURCE.includes("\t"), "spacing is independent of tab stops");
});

