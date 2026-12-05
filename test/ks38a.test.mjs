// None of the old file and label names that the renames retired is left in
// src/. The lists are test/model/ks38a/kg41.json's.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { searchNames } from "../tools/lib/ks38-check.mjs";
import { ROOT } from "./lib/fixtures.mjs";

const KG41 = JSON.parse(readFileSync(resolve(ROOT, "test/model/ks38a/kg41.json"), "utf8"));

// KD-485 brought the name glcd.asm back for a new file, the ROM's GLCD
// console, which src/rom.asm includes: KS38a's old glcd.asm is retired still,
// and every other old name is searched for as before.
const REUSED = ["glcd.asm"];

test("KG41: none of KS38a's old file and label names is left in src/", () => {
  assert.deepEqual(REUSED.filter((n) => !KG41.oldNames.includes(n)), [], "each reused name is one of KG41's");
  assert.deepEqual(searchNames(ROOT, KG41.oldNames.filter((n) => !REUSED.includes(n))), []);
  assert.deepEqual(searchNames(ROOT, REUSED).map(({ file, name }) => `${file} ${name}`), ["src/rom.asm glcd.asm"], "glcd.asm only where the ROM includes the new file");
});
