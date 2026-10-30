import assert from "node:assert/strict";
import { test } from "node:test";
import { MAXBYTES, check } from "../source-check.mjs";

const good = [
  "; Adds the byte at HL to the running total.",
  "; Takes HL at the byte; returns A, the total; changes nothing else.",
  "AddUp:\tLD\tA,(HL)\t\t; the byte the caller found",
  "\tLD\tB,A",
  "\tLD\tA,(SUM)\t\t; total so far",
  "\tADD\tA,B",
  "\tLD\t(SUM),A\t\t; keep it for the next call",
  "\tRET",
  "",
  "SUM:\tDB\t0\t\t; running total",
  "NAME:\tDB\t\"a long piece of message text\"",
  "COUNT\tEQU\t4\t\t; items in a record",
].join("\n");

test("a file that keeps the rule passes", () => assert.deepEqual(check(good).faults, []));

const bad = {
  "a run of spaces": good.replace("LD\tB,A", "LD  B,A"),
  "spaces for alignment": good.replace("\tLD\tB,A", "        LD\tB,A"),
  "the comment is not at column 33": good.replace("\t\t; the byte", "\t; the byte"),
  "past column 80": good.replace("; total so far", `; ${"x".repeat(60)}`),
  "an operand of": good.replace("LD\t(SUM),A", "LD\t(SUMMARYTOTAL_X),A"),
  "the mnemonic is not at column 9": good.replace("AddUp:\tLD", "AddUpTheTotal:\tLD"),
  "a routine has no header": good.replace(/^; Adds.*\n; Takes.*\n/, ""),
  "more than four lines with no comment": good.replace("\t\t; total so far", "").replace("\t\t; keep it for the next call", "").replace("\t\t; the byte the caller found", "").replace("\tRET", "\tRET\n\tNOP\n\tNOP"),
  "percent of code lines": ["; A header.", "A:\tLD\tA,1", ...Array(4).fill("\tNOP"), "\tLD\tA,2\t\t; x", ...Array(4).fill("\tNOP"), "\tLD\tA,2\t\t; x", ...Array(4).fill("\tNOP")].join("\n"),
};
for (const [want, text] of Object.entries(bad)) test(`fails: ${want}`, () => assert.ok(check(text).faults.some((f) => f.includes(want)), check(text).faults.join("; ")));
test("fails: a file over the limit", () => assert.ok(check(`${good}\n; ${"\n; x".repeat(MAXBYTES)}`).faults.some((f) => f.includes("bytes"))));
