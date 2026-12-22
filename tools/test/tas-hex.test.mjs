// Parse the actual native assembler's output independently of its writer.
// Run after building the candidate TAS, with the heavy-job slot available.
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { resolve, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";
import { assemble } from "../tas.mjs";
import { symbols } from "../dbg-sym.mjs";
import { symList } from "./tbg-names.mjs";

const ROOT = fileURLToPath(new URL("../..", import.meta.url));
const candidate = resolve(process.env.TAS_HEX_COM ?? join(ROOT, "build/tas/TAS.COM"));
const baselineCommit = "1d093a088535ff1e30e7659e9a5ed116edbd338f";
const baselineSha256 = "e648a1d0eb5d725105a29bd42e2a035c9b5802a7e7b86e09bb599bb42216db9c";

function shippedBaseline() {
  const bytes = process.env.TAS_BASELINE_COM
    ? readFileSync(resolve(process.env.TAS_BASELINE_COM))
    : execFileSync("git", ["-C", ROOT, "show", `${baselineCommit}:dist/TAS.COM`]);
  assert.equal(bytes.length, 10343, "shipped TAS byte length");
  assert.equal(createHash("sha256").update(bytes).digest("hex"), baselineSha256, "shipped TAS identity");
  return bytes;
}

function parse(bytes) {
  const text = Buffer.from(bytes).toString("ascii");
  assert.ok(text.endsWith("\r\n"));
  const rows = text.slice(0, -2).split("\r\n"), map = new Map();
  let eof = false;
  for (const [i, row] of rows.entries()) {
    assert.match(row, /^:[0-9A-F]+$/);
    assert.equal(row.length % 2, 1);
    const b = Buffer.from(row.slice(1), "hex");
    assert.equal(b.length, b[0] + 5);
    assert.equal([...b].reduce((sum, v) => sum + v, 0) & 255, 0);
    assert.equal(eof, false, "nothing follows EOF");
    const address = b.readUInt16BE(1), type = b[3];
    if (type === 1) {
      assert.deepEqual([...b], [0, 0, 0, 1, 255]);
      assert.equal(i, rows.length - 1);
      eof = true;
    } else {
      assert.equal(type, 0, "no invented entry/extended records");
      assert.ok(b[0] > 0 && b[0] <= 16);
      assert.ok(address + b[0] <= 0x10000);
      for (let j = 0; j < b[0]; j++) {
        assert.equal(map.has(address + j), false, "no overlaps");
        map.set(address + j, b[j + 4]);
      }
    }
  }
  assert.equal(eof, true);
  return { rows, map };
}

async function run(source, out = "T.HEX", options = {}) {
  const dir = mkdtempSync(join(tmpdir(), "tas-hex-"));
  try {
    writeFileSync(join(dir, "t.asm"), source);
    return await assemble({ dir, root: "t.asm", out, com: candidate, ...options });
  } finally { rmSync(dir, { recursive: true, force: true }); }
}
const ok = r => { assert.equal(r.code, 0, r.console); assert.ok(r.bytes); return parse(r.bytes); };

test("native HEX preserves origin, implicit gaps, explicit zero fill and forward fixups", async () => {
  const source = "ORG $1000\nORG $4000\nDW TARGET\nDS 3\nTARGET: DB $99\nALIGN 8\nDS 2,0\nORG $4010\nDB $FF\n";
  const hex = await run(source), actual = ok(hex);
  assert.deepEqual([...actual.map], [[0x4000, 5], [0x4001, 0x40], [0x4005, 0x99], [0x4008, 0], [0x4009, 0], [0x4010, 255]]);
  const flat = await run(source, "T.BIN");
  assert.equal(flat.code, 0, flat.console);
  assert.deepEqual(hex.dbg, flat.dbg, "debug format/addresses remain the logical flat image");
  assert.equal(new Map(symbols(hex.dbg)).get("TARGET"), 0x4005);
  const head = hex.dbg.subarray(-128);
  assert.equal(head[6] | head[7] << 8, 0x4000);
  assert.equal(head[8] | head[9] << 8, 0x4011);
});

test("native HEX records split at sixteen data bytes and preserve a trailing reservation", async () => {
  const actual = ok(await run("ORG $1234\nDS 33,$5A\nDS 9\n"));
  assert.deepEqual(actual.rows.slice(0, -1).map(row => parseInt(row.slice(1, 3), 16)), [16, 16, 1]);
  assert.deepEqual([...actual.map], Array.from({ length: 33 }, (_, i) => [0x1234 + i, 0x5a]));
});

test("native HEX handles no bytes, all-reserved bytes, zero address and the final FFFF byte", async () => {
  for (const source of ["ORG $4000\n", "ORG 0\nDS 200\nALIGN 256\n"])
    assert.deepEqual(ok(await run(source)).rows, [":00000001FF"]);
  assert.deepEqual([...ok(await run("ORG 0\nDB 0\n")).map], [[0, 0]]);
  assert.deepEqual([...ok(await run("ORG $FFFF\nDB $A5\n")).map], [[65535, 165]]);
});

test("native HEX reads each sparse input record just once", async () => {
  const reads = [];
  const source = "ORG $100\n" + "DB 1\nDS 1\n".repeat(64) + "DB 2\nDS 256\nDB 3\n";
  const hex = await run(source, "T.HEX", {
    failRead({ name, offset }) {
      if (name === "T.$$O") reads.push(offset);
      return false;
    }
  });
  const expected = Array.from({ length: 64 }, (_, i) => [0x100 + 2 * i, 1]);
  assert.deepEqual([...ok(hex).map], [...expected, [0x180, 2], [0x281, 3]]);
  assert.deepEqual(reads, [0, 128, 384]);
});

test("native HEX reads patched bytes across a large streamed gap", async () => {
  const source = "ORG $100\nDW TARGET\nDS 40000\nTARGET: DB $5A\n";
  const hex = await run(source), actual = ok(hex), target = 0x100 + 2 + 40000;
  assert.deepEqual([...actual.map], [[0x100, target & 255], [0x101, target >> 8], [target, 0x5a]]);
  const flat = await run(source, "T.BIN");
  assert.equal(flat.code, 0, flat.console);
  assert.deepEqual(hex.dbg, flat.dbg);
  assert.equal(new Map(symbols(hex.dbg)).get("TARGET"), target);
});

test("native HEX preserves prior output/debug and cleans both work files on refusals", async () => {
  const oldHex = Buffer.from(":00000001FF\r\n"), oldDbg = Buffer.from("old debug");
  const initialFiles = { "T.HEX": oldHex, "T.TBG": oldDbg };
  const cases = [
    ["ORG $4000\nDB 1\nORG $3FFF\n", {}],
    ["ORG $FFFF\nDB 1,2\n", {}],
    ["ORG $10000\nDB 1\n", {}],
    ["ORG $4000\nDB 1\nEND $4000\n", {}],
    ["ORG $4000\nDB 1\n", { readOnly: ["T.HEX"] }],
    ["ORG $4000\nDB 1\n", { readOnly: ["T.TBG"] }],
    ["ORG $4000\nDS 100,1\n", { failWrite: ({ name }) => name === "T.$$H" }],
    ["ORG $4000\nDS 100,1\n", { failWrite: ({ name, offset }) => name === "T.$$H" && offset >= 128 }],
    ["ORG $4000\nDS 200,1\n", { failRead: ({ name, offset }) => name === "T.$$O" && offset >= 128 }],
  ];
  for (const [source, options] of cases) {
    const r = await run(source, "T.HEX", { initialFiles, ...options });
    assert.equal(r.code, 0xff00, r.console);
    assert.deepEqual(r.files.get("T.HEX"), new Uint8Array(oldHex));
    assert.deepEqual(r.files.get("T.TBG"), new Uint8Array(oldDbg));
    for (const name of ["T.$$O", "T.$$H", "T.$$D"]) assert.equal(r.files.has(name), false, name);
  }
});

test("native HEX removes a stale conversion work file before making new text", async () => {
  const r = await run("ORG $100\nDB 1\n", "T.HEX", { initialFiles: { "T.$$H": new Uint8Array(1024).fill(42) } });
  assert.deepEqual([...ok(r).map], [[0x100, 1]]);
  assert.equal(r.files.has("T.$$H"), false);
});

// The data bit (file bit 3 of byte 5, TS-20) postdates the shipped baseline, so it
// is cleared for this comparison only; the classification tests check it directly.
test("COM, BIN and SVC output and symbols match the shipped native assembler", async () => {
  const bytes = shippedBaseline();
  const dir = mkdtempSync(join(tmpdir(), "tas-shipped-control-"));
  const baseline = join(dir, "TAS.COM");
  writeFileSync(baseline, bytes);
  const flat = "ORG $100\nLD HL,TARGET\nDS 3\nTARGET: DB 7\nALIGN 16\nDS 2,0\n";
  const service = "ORG $100\nDB 'D',4,0,1\nDW 0,0,0,0\nDB 0,0,0\nDW 0\nDB \"SMALL   \"\nINIT: LD HL,0\nXOR A\nRET\nREMOVE: RET\n";
  try {
    for (const [source, out] of [[flat, "T.COM"], [flat, "T.BIN"], [service, "T.SVC"]]) {
      const actual = await run(source, out), old = await run(source, out, { com: baseline });
      assert.equal(actual.code, 0, actual.console); assert.equal(old.code, 0, old.console);
      assert.deepEqual(actual.files.get(out), old.files.get(out), out);
      // The baseline writes version 2: the globals and their values match.
      assert.deepEqual(symList(actual.dbg), symList(old.files.get("T.DBG")), `${out} symbols`);
    }
  } finally { rmSync(dir, { recursive: true, force: true }); }
});
