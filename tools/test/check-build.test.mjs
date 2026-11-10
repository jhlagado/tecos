import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import { faults, limits } from "../check-build.mjs";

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

const sym = (resend, stplim) => `0000 WARMBOOT\n${resend} RESEND\n2400 CODLIM\n${stplim} STPLIM\n35EA TEXTBASE\n`;

test("TED's partition within its limits passes, at each limit too", () => {
  assert.deepEqual(limits(sym("238D", "347A")), []);
  assert.deepEqual(limits(sym("2400", "35EA")), []);
});

test("a resident part past CODLIM fails", () => {
  const got = limits(sym("2401", "347A"));
  assert.equal(got.length, 1);
  assert.match(got[0], /RESEND 2401h is past CODLIM 2400h/);
});

test("THOR.PRJ's room past TEXTBASE fails", () => {
  assert.match(limits(sym("238D", "35EB"))[0], /STPLIM 35EBh is past TEXTBASE 35EAh/);
});

test("a missing symbol fails", () => {
  assert.deepEqual(limits("2400 CODLIM\n347A STPLIM\n35EA TEXTBASE\n"), ["ted.sym: no RESEND"]);
});
