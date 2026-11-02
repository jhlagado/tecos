import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import { faults } from "../check-build.mjs";

const bytes = Buffer.from("TAS");
const row = { bytes: 3, sha256: createHash("sha256").update(bytes).digest("hex") };

test("the recorded bytes pass", () => {
  assert.deepEqual(faults(row, [["dist", bytes]]), []);
});

test("a changed byte of the same length fails on the hash", () => {
  const got = faults(row, [["dist", Buffer.from("TAZ")]]);
  assert.equal(got.length, 1);
  assert.match(got[0], /^dist: [0-9a-f]{64}, build.json has/);
});

test("another length fails on both", () => {
  assert.equal(faults(row, [["dist", Buffer.from("TASK")]]).length, 2);
});

test("each file is read: the second differing is found", () => {
  assert.equal(faults(row, [["build", bytes], ["dist", Buffer.from("TAZ")]])[0].slice(0, 5), "dist:");
});
