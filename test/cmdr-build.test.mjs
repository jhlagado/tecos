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
  assert.equal(bytes.length, 12221);
  assert.equal(createHash("sha256").update(bytes).digest("hex"), "3d261cfa0c6c1952555aecc486c9eb7c5a4e2bd8497ac80f5071c91412b182e2");
});
