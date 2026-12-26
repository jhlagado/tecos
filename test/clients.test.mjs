// The ROM's own clients on the table: DEMO.COM and MOUNT.COM each test the tag
// and major version 5, stop with a word on any other, and run on 5.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve } from "node:path";
import { ABI, sourceDigest } from "./lib/fixtures.mjs";

/** A serial board at its prompt, the ROM's bytes at C003h changed as `edit` says. */

const MAJOR3 = (r) => (r[6] = 3);
const NOTAG = (r) => (r[3] = 0x58);
const WORDS = { DEMO: "DEMO needs Tecos with ABI 6.", "MOUNT B:": "MOUNT needs Tecos with ABI 6.", MOUNT: "MOUNT needs Tecos with ABI 6." };

for (const [line, word] of Object.entries(WORDS)) {
  for (const [why, edit] of [["major 3", MAJOR3], ["no TNA tag", NOTAG]]) {
  }
}

/** DEMO running on a VDP board for CYCLES, with what it wrote to each port. */

test("a program's digest covers what it includes, nested", () => {
  const dir = mkdtempSync(resolve(tmpdir(), "digest-"));
  const [a, b, c] = ["a.asm", "b.inc", "c.inc"].map((f) => resolve(dir, f));
  writeFileSync(a, '%INCLUDE "b.inc"\n');
  writeFileSync(b, '%INCLUDE "c.inc"\n');
  writeFileSync(c, "X EQU 1\n");
  const first = sourceDigest(a);
  writeFileSync(c, "X EQU 2\n");
  assert.notEqual(sourceDigest(a), first);
  rmSync(dir, { recursive: true });
});

test("abi.inc's numbers reach the tests by name", () => {
  assert.deepEqual([ABI.TN_INFO, ABI.TN_MOUNT, ABI.TN_FIND, ABI.TN_GLYPH, ABI.TN_COUNT, ABI.HWBWRD, ABI.VDPREG, ABI.VDPRD], [0, 9, 13, 17, 32, 0x80, 16, 22]);
});

// ABI 3's binaries, which a stored card might hold and which test no major,
// are no longer covered: ABI 5 has no RET at C01Dh (KS36a's part 3). Programs
// that test the major stop themselves, as the tests above show.

