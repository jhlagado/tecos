// A global label's class is in bit 3 of byte 5 of its symbol record (file bit 3):
// the next statement that places bytes decides it, across an ORG (TS-20). A
// run of labels longer than WAIT_MAX reads as code past the limit.
import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { assemble } from "../tas.mjs";
import { symbols } from "../dbg-sym.mjs";

async function dataFlags(source) {
  const dir = mkdtempSync(join(tmpdir(), "tas-class-"));
  try {
    writeFileSync(join(dir, "T.ASM"), source);
    const r = await assemble({ dir, root: "T.ASM", out: "T.BIN" });
    assert.equal(r.code, 0, r.console);
    const b = Buffer.from(r.dbg);
    const head = b.subarray(b.length - 128);
    const from = head.readUInt16LE(12) * 128;
    const syms = symbols(r.dbg);
    const flags = {};
    syms.forEach(([name], i) => { flags[name] = (b[from + i * 8 + 5] & 0x08) !== 0; });
    return flags;
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
}

test("a label before data is data, even across an ORG", async () => {
  const f = await dataFlags("HELLO:\n  ORG 8000H\n  DB \"hi\"\n");
  assert.equal(f.HELLO, true);
});

test("a label before an instruction is code; a label at the end is unclassified", async () => {
  const f = await dataFlags("START: LD A,1\nTAIL:\n");
  assert.equal(f.START, false);
  assert.equal(f.TAIL, false);
});

test("stacked labels share the class of the data that follows", async () => {
  const f = await dataFlags("A1:\nB1:\n  DB 1\n");
  assert.equal(f.A1, true);
  assert.equal(f.B1, true);
});

test("DW, DS and the string directives mark data; an equate is not in the class", async () => {
  const f = await dataFlags("W1:\n  DW 1\nS1:\n  DS 4\nQ1:\n  ISTR \"x\"\nG1: EQU 5\n");
  assert.equal(f.W1, true);
  assert.equal(f.S1, true);
  assert.equal(f.Q1, true);
  assert.equal(f.G1, false);
});

test("a run past WAIT_MAX labels reads as code past the limit", async () => {
  const run = Array.from({ length: 9 }, (_, i) => `K${i + 1}:`).join("\n");
  const f = await dataFlags(`${run}\n  DB 2\n`);
  assert.equal(f.K1, true);
  assert.equal(f.K8, true);
  assert.equal(f.K9, false);
});

test("SVC relocation retains the value kind of a data label", async (t) => {
  const dir = mkdtempSync(join(tmpdir(), "tas-svc-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const source = [
    "DB 'D',4,0,1", 'DW 0,0,0,0', 'DB 0,0,0', 'DW 0', 'DB "SMALL   "',
    'TBL: DB 1,2,3', 'DW TBL', 'LD HL,TBL', 'DB LOW(TBL)', 'INIT: RET', 'REMOVE: RET', ''
  ].join("\n");
  writeFileSync(join(dir, "T.ASM"), source);
  const r = await assemble({ dir, root: "T.ASM", out: "T.SVC" });
  assert.equal(r.code, 0, r.console);
  const file = Buffer.from(r.bytes);
  assert.equal(file.readUInt16LE(6), 36);
  assert.equal(file.readUInt16LE(10), 2);
  assert.deepEqual([...file.subarray(25)], [1, 2, 3, 25, 0, 0x21, 25, 0, 25, 0xc9, 0xc9, 5, 3]);
});

test("an instruction ends the wait: a label before an instruction is code even if data follows", async () => {
  const f = await dataFlags("A1:\n  NOP\n  DB 1\n");
  assert.equal(f.A1, false);
});

test("a private label is not in the file, so it cannot be classed", async () => {
  const f = await dataFlags("G1:\n.loc:\n  DB 1\n");
  assert.equal(Object.hasOwn(f, "LOC"), false);
  assert.equal(Object.hasOwn(f, ".LOC"), false);
  assert.equal(f.G1, true);
});

test("labels wait across directives that place no bytes", async () => {
  const f = await dataFlags([
    'EMPTYDS: DS 0', ' DS 0,42', ' NOP',
    'EMPTYDB: DB "",""', ' RET',
    'EMPTYIS: ISTR ""', ' NOP',
    'MIX: DB "",0', 'TEXT: DB "ok"', 'EMPTYCS: CSTR ""', 'EMPTYPS: PSTR ""',
    'WAIT: DS 0', ' DB ""', ' ORG 200H', ' DW 42', 'TAIL: DB ""', ''
  ].join("\n"));
  assert.deepEqual(f, { EMPTYDS: false, EMPTYDB: false, EMPTYIS: false, MIX: true,
    TEXT: true, EMPTYCS: true, EMPTYPS: true, WAIT: true, TAIL: false });
});
