// Several statements on a line, a backslash between them: what dist/TAS.COM
// takes, what it refuses and where, the debug file's statements, the bound
// on a line's code, and the demo. The expected results are in
// tools/test/chain/*.out; each case is a whole source in the .txt beside it.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { ROOT, build, cases, chain, decode, expected, result, worst } from "./chain-lib.mjs";

for (const [file, out, dbg] of [["cases.txt", "cases.out", false], ["debug.txt", "debug.out", true], ["lines.txt", "lines.out", false]]) {
  test(`${file}: each case as ${out} records it`, async () => {
    const want = expected(out);
    for (const c of cases(file)) {
      const r = await build(c.text);
      assert.equal(dbg && !r.error ? decode(r.dbg) : result(r), want.get(c.name), c.name);
    }
  });
}

test("128 characters of code are taken and 129 refused at column 129, wherever the line falls", async () => {
  for (let off = 0; off <= 1300; off += 50) {
    const pad = off < 2 ? "" : ";".padEnd(off - 1, "x") + "\n";
    const tail = (";".padEnd(62, "x") + "\n").repeat(128);
    assert.equal((await build(pad + chain(128) + "\n" + tail)).bytes?.length, 21, `128 at ${off}`);
    assert.match((await build(pad + chain(129) + "\n" + tail)).error ?? "", /:129: line too long$/, `129 at ${off}`);
  }
});

test("at the window's worst place: 128 taken, with any comment; 129 refused", async () => {
  assert.equal((await build(worst(chain(128)))).bytes?.length, 22);
  assert.equal((await build(worst(chain(128) + ";".padEnd(300, "c")))).bytes?.length, 22);
  assert.match((await build(worst(chain(129)))).error ?? "", /:4:129: line too long$/);
});

// The demo, and the layout its style recommends.
const demo = readFileSync(join(ROOT, "demo/chain/chain.asm"), "latin1").replace(/\r/g, "").replace(/\n$/, "").split("\n");
const parts = (l) => {
  let q = null;
  for (let i = 0; i < l.length; i += 1) {
    const c = l[i];
    if (q) { if (c === "\\") i += 1; else if (c === q) q = null; }
    else if (c === ";") return [l.slice(0, i), i + 1];
    else if (c === '"' || (c === "'" && !/\w/.test(l[i - 1] ?? " "))) q = c;
  }
  return [l, 0];
};

test("the demo assembles to the image of its statements one to a line, and prints LINE 1 to 5", async () => {
  const one = demo.flatMap((l) => { const [code] = parts(l); const p = code.split(" \\ "); return p.length > 1 ? [p[0].trimEnd(), ...p.slice(1).map((x) => "  " + x.trim())] : [l]; });
  const a = await build(demo.join("\n"), undefined, "CHAIN.ASM"), b = await build(one.join("\n"), undefined, "CHAIN.ASM");
  assert.equal(a.bytes.length, 43);
  assert.deepEqual(a.bytes, b.bytes);
  const { assemble } = await import("../tas.mjs");
  const { mkdtempSync, writeFileSync, rmSync } = await import("node:fs");
  const { tmpdir } = await import("node:os");
  const d = mkdtempSync(join(tmpdir(), "chain-run-"));
  try {
    writeFileSync(join(d, "PROG.BIN"), a.bytes);
    writeFileSync(join(d, "X.ASM"), "\x1a");
    const run = await assemble({ dir: d, root: "X.ASM", com: join(d, "PROG.BIN") });
    assert.equal(run.console.replace(/\r/g, ""), "LINE 1\nLINE 2\nLINE 3\nLINE 4\nLINE 5\n");
  } finally { rmSync(d, { recursive: true, force: true }); }
});

test("the demo keeps the recommended layout", () => {
  const columns = new Set();
  for (const [n, l] of demo.entries()) {
    assert.ok(l.length <= 80, `line ${n + 1} is ${l.length} columns`);
    const [code, col] = parts(l);
    if (!code.trim() || /^[A-Z_][A-Z0-9_]*:$/.test(code.trim()) || n === 0) continue;
    assert.ok(col, `line ${n + 1} has no comment`);
    columns.add(col);
    assert.ok(code.split(" \\ ").length <= 3, `line ${n + 1} has more than three statements`);
  }
  assert.deepEqual([...columns], [33]);
});
