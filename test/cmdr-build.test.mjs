// The Commander the card ships.

import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import { cmdrProgram } from "../tools/lib/cmdr.mjs";
import { ROOT } from "./lib/fixtures.mjs";

// A change to the sources, the ABI file or TAS that alters the shipped
// program must be meant: update the hash with it.
test("CMDR.COM builds to the shipped bytes", async () => {
  const { bytes } = await cmdrProgram(ROOT);
  assert.equal(bytes.length, 12197);
  assert.equal(createHash("sha256").update(bytes).digest("hex"), "c14ee398bb184293190caebb398e66169704e8fc7c02c93d7498acd9ff661245");
});
