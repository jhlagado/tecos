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
  assert.equal(bytes.length, 12200);
  assert.equal(createHash("sha256").update(bytes).digest("hex"), "1f702defa277b5507a7f1e7bed0bcd396c3dd225ac85822d283fc3671f8c134e");
});
