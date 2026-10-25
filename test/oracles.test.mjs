// The byte and text oracles are shown to fail before they gate anything. Each
// case takes a real debug file from H1, breaks one thing the writer records,
// and requires the oracle that should see it to fail; the unbroken file, the
// control, passes both.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT } from "../tools/tecos.mjs";
import { parseDbg, writeDbg, globalRecords } from "../tools/dbg.mjs";
import { MANIFEST, runProgram } from "../tools/oracles.mjs";

const program = MANIFEST.programs.find((p) => p.name === "probe");
const original = readFileSync(resolve(ROOT, "evidence/t1/dbg/probe.DBG"));
const parsed = parseDbg(original);

/** The file with its stream and globals changed by edit(). */
function variant(edit) {
  const stream = parsed.stream.map((e) => ({ ...e }));
  const globals = globalRecords(original, parsed).map((g) => Uint8Array.from(g));
  edit({ stream, globals });
  return writeDbg({ stream, globals, origin: parsed.header.origin, end: parsed.header.end, sum: parsed.header.sum });
}

test("the control: the file as written passes both oracles", () => {
  const r = runProgram(program, original);
  assert.equal(r.bytes.same, true, r.bytes.why);
  assert.equal(r.text.failures.length, 0, JSON.stringify(r.text.failures.slice(0, 3)));
});

test("the test's own writer gives back the file, but for the header's undefined bytes", () => {
  const again = Buffer.from(variant(() => {}));
  const defined = original.length - 128 + 26;
  assert.equal(again.length, original.length);
  assert.deepEqual(again.subarray(0, defined), original.subarray(0, defined));
});

test("a name hint with the wrong hash fails the text oracle", () => {
  const bad = variant(({ stream }) => {
    const h = stream.find((e) => e.type === "hint" && e.form === "name");
    h.hash ^= 0x5a5a;
  });
  const r = runProgram(program, bad);
  assert.equal(r.bytes.same, true, "the bytes cannot see it");
  assert.ok(r.text.failures.length >= 1);
});

test("a dropped hint naming an equate fails the text oracle", () => {
  const equates = new Set(parsed.globals.filter((g) => !g.label).map((g) => g.hash));
  const bad = variant(({ stream }) => {
    const i = stream.findIndex((e) => e.type === "hint" && e.form === "name" && equates.has(e.hash));
    assert.ok(i >= 0, "probe has a hint naming an equate");
    stream.splice(i, 1);
  });
  const r = runProgram(program, bad);
  assert.ok(r.text.failures.length >= 1);
});

test("a label marked as an equate fails the text oracle", () => {
  // The globals rule 5 prints unhinted lose their label bit.
  const bad = variant(({ globals }) => {
    for (const g of globals) g[5] &= ~0x10;
  });
  const r = runProgram(program, bad);
  assert.ok(r.text.failures.length >= 1);
});

test("code marked as bytes fails the text oracle", () => {
  const bad = variant(({ stream }) => {
    const reg = stream.find((e) => e.type === "region" && (e.flags & 7) === 0);
    reg.flags = 0x81;
  });
  const r = runProgram(program, bad);
  assert.equal(r.bytes.same, true, "DB reproduces the bytes");
  assert.ok(r.text.failures.some((f) => /no rebuilt instruction/.test(f.problem)));
});

test("an image one byte different fails the byte oracle", () => {
  const r0 = runProgram(program, original);
  const bytes = Uint8Array.from(r0.image.bytes);
  bytes[10] ^= 0xff;
  const r = runProgram(program, original, { image: { origin: r0.image.origin, bytes } });
  assert.equal(r.bytes.same, false);
});
