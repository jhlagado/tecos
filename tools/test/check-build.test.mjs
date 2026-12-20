import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { test } from "node:test";
import { faults, fills, limits } from "../check-build.mjs";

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

const sym = (staend, wor = "6000") => `0000 WARMBOOT\n0100 CODEBASE\n3000 IMGEND\n${staend} STAEND\n4000 TRMSHA\n${wor} WOREND\n6000 TEXTBASE\n`;
const IMAGE = 0x2f00;

test("TED's partition within its limits passes, at each limit too", () => {
  assert.deepEqual(limits(sym("3000"), IMAGE), []);
  assert.deepEqual(limits(sym("4000", "6000"), IMAGE), []);
});

test("the start-up's variables past the shadow state fail", () => {
  const got = limits(sym("4001"), IMAGE);
  assert.equal(got.length, 1);
  assert.match(got[0], /STAEND 4001h is past TRMSHA 4000h/);
});

test("a workspace past TEXTBASE fails", () => {
  assert.match(limits(sym("3000", "6001"), IMAGE)[0], /WOREND 6001h is past TEXTBASE 6000h/);
});

test("an image longer than the map fails", () => {
  assert.match(limits(sym("3000"), IMAGE + 1)[0], /^image: 12033 bytes, the map's IMGEND - CODEBASE is 12032$/);
});

test("a missing symbol fails", () => {
  assert.deepEqual(limits("0100 CODEBASE\n3000 IMGEND\n347A STAEND\n4000 TRMSHA\n35EA TEXTBASE\n", IMAGE), ["ted.sym: no WOREND"]);
});

test("an RST slot's alignment is the only DS allowed", () => {
  assert.deepEqual(fills([["start.asm", "rstImg:\n  jp x\n  DS rstImg+8-$\n"]]), []);
});

test("a DS in the image fails, labelled or not", () => {
  const got = fills([["pdoc.asm", "PdTag:    DS    8\n  DS 15 ; room\nPdN:      DW    0\n"]]);
  assert.deepEqual(got, ["pdoc.asm:1: DS 8 is fill in the image", "pdoc.asm:2: DS 15 is fill in the image"]);
});
