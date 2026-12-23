import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { test } from "node:test";
import { assemble } from "../tas.mjs";

test("the distinct source file limit includes the root", async (t) => {
  const dir = mkdtempSync(join(tmpdir(), "tas-parts-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const includes = [];
  for (let i = 0; i < 255; i++) {
    const name = `I${i}.ASM`;
    writeFileSync(join(dir, name), " DB 42\n");
    includes.push(`%INCLUDE "${name}"`);
  }
  for (const count of [254, 255]) {
    writeFileSync(join(dir, "T.ASM"), includes.slice(0, count).join("\n") + "\n");
    const r = await assemble({ dir, root: "T.ASM" });
    if (count === 254) {
      assert.equal(r.code, 0, r.console);
      assert.deepEqual(Buffer.from(r.bytes), Buffer.alloc(count, 42));
    } else {
      assert.equal(r.code, 0xff00);
      assert.match(r.console, /includes too deep/);
      assert.equal(r.files.has("T.COM"), false);
    }
  }
});
