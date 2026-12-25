// The TED and TAS the card ships.

import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { test } from "node:test";
import { assemble } from "../apps/tas/tools/tas.mjs";
import { tasProgram } from "../tools/lib/tas.mjs";
import { tedProgram } from "../tools/lib/ted.mjs";
import { ROOT } from "./lib/fixtures.mjs";

const sha = (bytes) => createHash("sha256").update(bytes).digest("hex");

// A change to a source or an assembler that alters a shipped file must be
// meant: update the hash with it.
test("TED.COM and ted.sym build to the shipped bytes, as apps/ted/build.json records", async () => {
  const { bytes, sym } = await tedProgram(ROOT);
  const row = JSON.parse(readFileSync(resolve(ROOT, "apps/ted/build.json"), "utf8")).artifacts["TED.COM"];
  assert.deepEqual([bytes.length, sha(bytes)], [13364, "625c34414831af50c914ce9c702704abb51117705289354c8fc206f44565ec66"]);
  assert.deepEqual([row.bytes, row.sha256], [bytes.length, sha(bytes)]);
  assert.equal(sha(sym), "a15598393a4ad6631cde3675ad9e6f5115f18c3902504bffd0359325d1e828c0");
});

test("TAS assembles its own source to the shipped TAS.COM, and a changed message is noticed", async () => {
  const shipped = tasProgram(ROOT);
  assert.deepEqual([shipped.length, sha(shipped)], [11835, "ff70bcf343b5479ca079db7c5f39676e716f51dffb6293a18e7bf7512aeb6150"]);
  const src = resolve(ROOT, "apps/tas/src");
  const same = await assemble({ dir: src, root: "tas.asm", out: "TAS.COM" });
  assert.ok(Buffer.from(same.bytes).equals(shipped));
  const dir = mkdtempSync(resolve(tmpdir(), "tas-mutant-"));
  try {
    cpSync(src, dir, { recursive: true });
    const file = resolve(dir, "msg.asm"), text = readFileSync(file, "latin1");
    assert.ok(text.includes('DB "expec",'));
    writeFileSync(file, text.replace('DB "expec",', 'DB "expeq",'), "latin1");
    const changed = await assemble({ dir, root: "tas.asm", out: "TAS.COM" });
    assert.equal(changed.bytes.length, shipped.length);
    assert.ok(!Buffer.from(changed.bytes).equals(shipped));
  } finally {
    rmSync(dir, { force: true, recursive: true });
  }
});
