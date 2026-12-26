// TAS.COM, the assembler the starter card carries, on Tecos: a program
// assembled on the TEC and run; the card's copy, by its pinned hash, with a
// missing or wrong file refused by the media tool; and services/ and svcdemo.asm
// assembling under TAS on Tecos to their pinned flat images under a .COM
// type; a .SVC that loads; a failed build's FF00h stopping a chained line; and a
// read-only output refused. Emulator evidence. TAS.COM is a pinned input
// (test/inputs.json). And the ROM's map refusing a source line that holds
// several statements, which it cannot place.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { scanSource } from "../tools/lib/tas-d8.mjs";
import { ROOT, volume } from "./lib/fixtures.mjs";
import { check, pinned } from "./lib/inputs.mjs";

const TAS = pinned("TAS.COM");
const text = (p) => Buffer.from(readFileSync(resolve(ROOT, p)));

test("the starter card holds TAS.COM by its hash", { skip: TAS.skip }, () => {
  check(TAS);
  // The card's TAS.COM is apps/tas's. The tests' TAS.COM is the ROM's assembler.
  const pin = JSON.parse(readFileSync(resolve(ROOT, "apps/tas/build.json"), "utf8")).artifacts["TAS.COM"];
  const bytes = volume(new Uint8Array(readFileSync(resolve(ROOT, "dist/starter.img"))), "A").read("TAS.COM").subarray(0, pin.bytes);
  assert.equal(createHash("sha256").update(bytes).digest("hex"), pin.sha256);
  const recipe = JSON.parse(readFileSync(resolve(ROOT, "dist/starter.recipe.json"), "utf8"));
  assert.equal(recipe.components.find((c) => c.name === "TAS.COM").files[0].sha256, pin.sha256);
});

/**
 * ROOT.COM under TAS on a card holding FILES and ROOT.ASM, which sets EQUS and
 * includes MAIN: the image, its CP/M records' padding cut to LENGTH.
 */


/** The body of makeSvc's image at 0100h, by TAS on the host: its file's body with each fixup's byte one more. */

// The ROM's map gives each source line one statement. TAS takes several on a
// line, a \ between them, so the map refuses such a line; a \ in quotes or in
// a comment is not one.
test("the ROM's map refuses a line of several statements, and not a \\ in quotes or a comment", () => {
  const scan = (text) => () => scanSource(new Map([["rom.asm", Buffer.from(text, "latin1")]]), "rom.asm");
  assert.throws(scan("  nop\r\n  ld a,1 \\ inc b\r\n"), /rom\.asm:2: several statements on a line/);
  assert.throws(scan("START:  ret \\ nop ; two\n"), /rom\.asm:1: several statements on a line/);
  assert.throws(scan("  ex af,af' \\ nop\n"), /rom\.asm:1: several statements on a line/);
  assert.doesNotThrow(scan("  ld a,'\\\\'   ; a \\ in a comment\n  ex af,af'  ; \\\n  db \"a\\\"\\\\\"\n"));
});
