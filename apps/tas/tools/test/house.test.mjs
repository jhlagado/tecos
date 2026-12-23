// tools/house.mjs: TAS's sources keep the house style, and each rule
// refuses the line that breaks it.
import assert from "node:assert/strict";
import { readdirSync, readFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { MAXBYTES, check } from "../house.mjs";

const SRC = resolve(dirname(fileURLToPath(import.meta.url)), "../../tas/src");
const good = "; A routine.\n\nstart:\n  ld a,1         ; One,\n                 ; and more.\n  ld hl,(IX+5)+LONGNAME  ; Long.\n\nDATA      DB    1,2,\"a b\"\nX         EQU   3       ; Three.\n%IF X\n  ld a,LOW (X)\n%ENDIF\n";

test("TAS's sources are in the house style", () => {
  for (const f of readdirSync(SRC).filter((n) => n.endsWith(".asm"))) assert.deepEqual(check(readFileSync(join(SRC, f), "latin1"), f), []);
});

test("a source in the house style passes", () => assert.deepEqual(check(good), []));

const bad = {
  "a tab or control byte": "\tld a,1\n",
  "an instruction not in small letters": "  LD a,1\n",
  "a directive not in capitals": "  org $100\n",
  "the ; at column 10, not 18": "  ld a,1 ; x\n",
  "the ; at column 19, not 21": "  ld hl,(IX+5)+1  ; x\n",
  "two blank lines": "  nop\n\n\n  nop\n",
  "a label goes alone with its colon, or beside data": "start: nop\n",
  "a blank in an operand": "  ld a, 1\n",
  "an equate is NAME, EQU at column 11, its value at column 17": "X EQU 3\n",
  "a comment line starts at column 1 or under the ; it goes on": "  nop\n   ; x\n",
  "a blank at the end": "  nop \n",
  "a carriage return: lines end in LF": "  nop\r\n",
  "the last line has no line feed": "  nop",
  "a comment past column 40": `; ${"x".repeat(39)}\n`,
  "a % line not at column 1": "  %IF X\n",
};
for (const [rule, text] of Object.entries(bad)) {
  test(`fails: ${rule}`, () => assert.ok(check(text).some((f) => f.endsWith(rule)), JSON.stringify(check(text))));
}

test(`fails: a file over ${MAXBYTES} bytes`, () => assert.ok(check(`; x\n`.repeat(MAXBYTES / 4 + 1)).some((f) => f.includes("bytes"))));
