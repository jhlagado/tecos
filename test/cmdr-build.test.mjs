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
  assert.equal(bytes.length, 12181);
  assert.equal(createHash("sha256").update(bytes).digest("hex"), "26a19422655157775f8e0a01e09c94fe7fd15c33a9edad61f5db4cc7d8cf45d1");
});
