import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { assemble, cpmNames } from "../tas.mjs";

const runner = fileURLToPath(new URL("../tas.mjs", import.meta.url));

for (const [origin, data] of [[0, [42]], [0x4000, [42]], [0xffff, [42]], [0, []]]) {
  test(`flat output at ${origin} contains exactly ${data.length} bytes`, async (t) => {
    const dir = mkdtempSync(join(tmpdir(), "tas-export-"));
    t.after(() => rmSync(dir, { recursive: true, force: true }));
    const source = `ORG ${origin}\n${data.length ? " DB 42\n" : ""}`;
    writeFileSync(join(dir, "T.ASM"), source);
    const r = await assemble({ dir, root: "T.ASM", out: "T.BIN" });
    assert.equal(r.code, 0, r.console);
    assert.deepEqual([...r.bytes], data);
    assert.equal(r.files.get("T.BIN").length, data.length ? 128 : 0);
  });
}

test("host SVC export includes dependencies and the relocation list", async (t) => {
  const dir = mkdtempSync(join(tmpdir(), "tas-export-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const source = [
    "ORG 100H", "DB 'D',4,0,1", "DW 0,0,0,0", "DB 0,0,0", "DW 0",
    'DB "SMALL   "', "INIT: LD HL,REMOVE", "XOR A", "RET", "REMOVE: RET",
    'DEPS: DB 1,"OTHER   "', ""
  ].join("\n");
  writeFileSync(join(dir, "T.ASM"), source);
  const r = await assemble({ dir, root: "T.ASM", out: "T.SVC" });
  assert.equal(r.code, 0, r.console);
  const raw = Buffer.from(r.files.get("T.SVC"));
  assert.equal(raw.readUInt16LE(6), 31);
  assert.equal(raw[2], 1);
  assert.equal(raw.readUInt16LE(10), 1);
  assert.equal(raw[40], 3);
  const expected = raw.subarray(0, 41);
  assert.deepEqual(Buffer.from(r.bytes), expected);
  execFileSync(process.execPath, [runner, dir, "T.ASM", "T.SVC"], { stdio: "pipe" });
  assert.deepEqual(readFileSync(join(dir, "T.SVC")), expected);
});

test("a long filename leaves a later 8.3 include under its own name", async (t) => {
  const dir = mkdtempSync(join(tmpdir(), "tas-names-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  writeFileSync(join(dir, "T.ASM"), '%INCLUDE "abcdefgh-long.asm"\n%INCLUDE "abcdefgh.asm"\n');
  writeFileSync(join(dir, "abcdefgh-long.asm"), " DB 11\n");
  writeFileSync(join(dir, "abcdefgh.asm"), " DB 22\n");
  const r = await assemble({ dir, root: "T.ASM" });
  assert.equal(r.code, 0, r.console);
  assert.equal(r.names.get("abcdefgh.asm"), "ABCDEFGH.ASM");
  assert.deepEqual([...r.bytes], [11, 22]);
});

test("case-only source variants are ambiguous for root and include lookup", () => {
  assert.throws(() => cpmNames(["A.ASM", "a.asm"]), /ambiguous CP.M source name/);
  assert.throws(() => cpmNames(["long-component.asm", "Long-component.asm"]), /ambiguous CP.M source name/);
});

test("SVC sorts forward and known marks and terminates exact 255-byte gaps", async (t) => {
  const dir = mkdtempSync(join(tmpdir(), "tas-export-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const source = [
    "ORG 100H", "DB 'D',4,0,1", "DW 0,0,0,0", "DB 0,0,0", "DW 0",
    'DB "GAPS    "', "INIT: DW REMOVE", "DS 253", "DW INIT", "DS 508",
    "DW REMOVE", "REMOVE: RET", 'DEPS: DB 1,"OTHER   "', ""
  ].join("\n");
  writeFileSync(join(dir, "T.ASM"), source);
  const r = await assemble({ dir, root: "T.ASM", out: "T.SVC" });
  assert.equal(r.code, 0, r.console);
  const image = Buffer.from(r.bytes);
  assert.equal(image.readUInt16LE(6), 793);
  assert.equal(image.readUInt16LE(10), 6);
  assert.equal(image.readUInt16LE(25), 792);
  assert.equal(image.readUInt16LE(280), 25);
  assert.equal(image.readUInt16LE(790), 792);
  assert.deepEqual([...image.subarray(793 + 9)], [2, 255, 0, 255, 255, 0]);
});

test("TBG statement blocks cross disk records and the 64 KiB boundary", async (t) => {
  const dir = mkdtempSync(join(tmpdir(), "tas-export-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const line = "  DB " + Array(60).fill("1").join(",") + "\n";
  writeFileSync(join(dir, "T.ASM"), line.repeat(360));
  const r = await assemble({ dir, root: "T.ASM" });
  assert.equal(r.code, 0, r.console);
  const dbg = Buffer.from(r.dbg);
  const header = dbg.subarray(-128);
  assert.equal(header[16], 4);
  assert.equal(header.readUInt16LE(18), 0);
  // Each DB field gives its byte offset, byte kind and decimal style.
  const fields = Array.from({ length: 60 }, (_, index) => [index, 0x30, 0]).flat();
  const record = Buffer.from([183, 1, 60, ...fields]);
  let pos = dbg[0]; // Skip the root filename.
  for (let i = 0; i < 360; i++, pos += record.length) {
    assert.deepEqual(dbg.subarray(pos, pos + record.length), record);
  }
  assert.equal(header.readUInt32LE(20), pos + dbg[pos]); // Include the file end.
});
