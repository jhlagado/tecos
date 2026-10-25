// The host decoder against desktop Atom, exhaustively.
//
// 1. Every instruction form in Atom's own enumeration of its valid space
//    (3,445 sources with byte, word and displacement boundary values)
//    decodes, to the length Atom gave it.
// 2. Every byte pattern the decoder accepts, over all opcodes in every
//    prefix group, reassembles with desktop Atom to exactly its own bytes;
//    every pattern it refuses is one no case in Atom's enumeration has.

import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve } from "node:path";
import { ROOT } from "../tools/tecos.mjs";
import { desktopAtom } from "../tools/desktop.mjs";
import { decode, format } from "../tools/z80dis.mjs";

const pinned = resolve(ROOT, "build/atom-pinned/test");
const { validCases } = await import(resolve(pinned, "cases.mjs"));
const { referenceBytes } = await import(resolve(pinned, "reference-fixtures.mjs"));

const at = (bytes, base) => (a) => bytes[(a - base) & 0xffff] ?? 0;

/** Assemble each slot's texts at its own 8-byte slot from $4000 and return
 *  each slot's bytes, in parts small enough for Atom. */
function reassemble(slots) {
  const lines = slots.map((ts, i) => `        ORG     $${(0x4000 + 8 * i).toString(16)}\n` + ts.map((t) => `        ${t}\n`).join(""));
  const parts = {};
  const root = [];
  for (let k = 0; k * 1000 < lines.length; k += 1) {
    parts[`P${k}.ASM`] = Buffer.from(lines.slice(k * 1000, (k + 1) * 1000).join(""));
    root.push(`%INCLUDE "P${k}.ASM"`);
  }
  const d = desktopAtom({ "ALL.ASM": Buffer.from(root.join("\n") + "\n"), ...parts }, "ALL.ASM", ["ALL.BIN"]);
  assert.ok(d.ok, d.stderr);
  const bin = d.outputs["ALL.BIN"];
  return slots.map((_, i) => bin.subarray(8 * i, 8 * i + 8));
}

/** Decode instructions from base until the bytes are used up. */
function decodeAll(bytes, base) {
  const out = [];
  let o = 0;
  while (o < bytes.length) {
    const insn = decode(at(bytes, base), base + o);
    if (!insn) return null;
    out.push(insn);
    o += insn.length;
  }
  return o === bytes.length ? out : null;
}

test("every form in Atom's enumeration decodes to its length", () => {
  const cases = validCases();
  assert.ok(cases.length > 3000);
  for (const { source } of cases) {
    const bytes = referenceBytes(source);
    const insns = decodeAll(bytes, 0x4000);
    assert.ok(insns, `${source}: ${Buffer.from(bytes).toString("hex")} does not decode to its length`);
  }
});

test("every form in Atom's enumeration reassembles from its decoding to the same bytes", () => {
  const cases = validCases();
  const decoded = cases.map(({ source }) => ({ source, bytes: referenceBytes(source) }));
  // Decode each at its slot, so relative targets follow the slot.
  const texts = decoded.map(({ bytes }, i) => decodeAll(bytes, 0x4000 + 8 * i).map((insn) => format(insn)));
  const slots = reassemble(texts);
  decoded.forEach(({ source, bytes }, i) => {
    assert.deepEqual([...slots[i].subarray(0, bytes.length)], bytes, `${source} decoded as ${texts[i]}`);
  });
});

test("every byte pattern the decoder accepts reassembles to itself", () => {
  // Opcode patterns with sample operand bytes: displacement $85, immediates
  // $3C and $A7.
  const patterns = [];
  for (let a = 0; a < 256; a += 1) {
    patterns.push([a, 0x85, 0x3c, 0xa7]);
    patterns.push([0xcb, a, 0, 0]);
    patterns.push([0xed, a, 0x3c, 0xa7]);
    for (const p of [0xdd, 0xfd]) {
      patterns.push([p, a, 0x85, 0x3c]);
      patterns.push([p, 0xcb, 0x85, a]);
    }
  }
  const accepted = [];
  for (const bytes of patterns) {
    const insn = decode(at(bytes, 0), 0);
    if (insn) accepted.push({ bytes: bytes.slice(0, insn.length), insn });
  }
  const texts = accepted.map(({ bytes }, i) => [format(decode(at(bytes, 0x4000 + 8 * i), 0x4000 + 8 * i))]);
  const slots = reassemble(texts);
  accepted.forEach(({ bytes }, i) => {
    assert.deepEqual([...slots[i].subarray(0, bytes.length)], bytes, `${Buffer.from(bytes).toString("hex")} decoded as ${texts[i]}`);
  });
  // Refused patterns: none may select an operation any case's instructions use.
  const valid = new Set();
  for (const { source } of validCases()) {
    const b = referenceBytes(source);
    let o = 0;
    for (const insn of decodeAll(b, 0x4000) ?? []) {
      valid.add(opcodeKey(b.slice(o, o + insn.length)));
      o += insn.length;
    }
  }
  for (const bytes of patterns) {
    if (decode(at(bytes, 0), 0)) continue;
    assert.ok(!valid.has(opcodeKey(bytes)), `${Buffer.from(bytes).toString("hex")} is refused but Atom encodes it`);
  }
  console.log(`${accepted.length} encodings accepted, ${patterns.length - accepted.length} patterns refused`);
});

/** The bytes that select the operation, without operand values. */
function opcodeKey(b) {
  if (b[0] === 0xcb || b[0] === 0xed) return `${b[0]}:${b[1]}`;
  if (b[0] === 0xdd || b[0] === 0xfd) return b[1] === 0xcb ? `${b[0]}:cb:${b[3]}` : `${b[0]}:${b[1]}`;
  return `${b[0]}`;
}
