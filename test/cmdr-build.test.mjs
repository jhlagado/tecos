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
  assert.equal(bytes.length, 12218);
  assert.equal(createHash("sha256").update(bytes).digest("hex"), "185c7af31a4e9362f2af1952e670032e1b0842ac326e17afb83f42497bca9a84");
});
