// An old output survives a failed placing. The runner keys files by name alone, so
// this test runs a copy of tools/tas.mjs whose BDOS rename can be made to fail for
// chosen names. The shipped runner is unchanged.
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const work = mkdtempSync(join(tmpdir(), "tas-keep-"));
after(() => rmSync(work, { recursive: true, force: true }));

const replaceOnce = (text, from, to) => {
  assert.equal(text.split(from).length - 1, 1, `patch target not unique: ${from.slice(0, 40)}`);
  return text.replace(from, to);
};
let src = readFileSync(join(root, "tools/tas.mjs"), "utf8");
const runtime = "@jhlagado/debug80-runtime/z80/runtime";
src = replaceOnce(src, runtime, import.meta.resolve(runtime));
src = replaceOnce(src, 'const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");',
  `const ROOT = ${JSON.stringify(root)};`);
src = replaceOnce(src, "      case 23: { const bytes = files.get(name);",
  "      case 23: { if (globalThis.__failRename?.(name, fcbName(mem, at + 16))) { result = 255; break; } const bytes = files.get(name);");
src = replaceOnce(src, "      case 19: files.delete(name); break;",
  "      case 19: if (globalThis.__failDelete?.(name)) { result = 255; break; } files.delete(name); break;");
const host = join(work, "host.mjs");
writeFileSync(host, src);
const { assemble } = await import(pathToFileURL(host).href);

const OLD = Buffer.from("OLD OUTPUT\r\n");
const source = " DB 1\n RET\n";

async function build(failRename, initialFiles, failDelete) {
  const dir = mkdtempSync(join(work, "src-"));
  writeFileSync(join(dir, "T.ASM"), source);
  globalThis.__failRename = failRename;
  globalThis.__failDelete = failDelete;
  try {
    return await assemble({ dir, root: "T.ASM", out: "T.COM", initialFiles });
  } finally {
    globalThis.__failRename = undefined;
    globalThis.__failDelete = undefined;
  }
}

test("a good build replaces the old output and leaves no holding file", async () => {
  const r = await build(undefined, { "T.COM": OLD });
  assert.equal(r.code, 0);
  assert.ok(!Buffer.from(r.files.get("T.COM")).equals(OLD), "new output in place");
  assert.equal(r.files.has("T.$$P"), false, "holding file removed");
  assert.equal(r.files.has("T.$$O"), false, "work file gone");
});

test("a build with no old output places the new one", async () => {
  const r = await build(undefined, {});
  assert.equal(r.code, 0);
  assert.ok(r.files.has("T.COM"));
});

test("a failed move-aside leaves the old output untouched", async () => {
  const r = await build((from) => from === "T.COM", { "T.COM": OLD });
  assert.equal(r.code, 0xff00);
  assert.ok(r.console.includes("rename failed"), r.console);
  assert.deepEqual(Buffer.from(r.files.get("T.COM")), OLD);
  assert.equal(r.files.has("T.$$P"), false);
  assert.equal(r.files.has("T.$$O"), false);
});

test("a failed placing restores the old output from its holding name", async () => {
  const r = await build((from, to) => from === "T.$$O" && to === "T.COM", { "T.COM": OLD });
  assert.equal(r.code, 0xff00);
  assert.ok(r.console.includes("rename failed"), r.console);
  assert.deepEqual(Buffer.from(r.files.get("T.COM")), OLD, "old output restored");
  assert.equal(r.files.has("T.$$P"), false, "holding name gone after restore");
});

const NEWER = Buffer.from("NEWER OUTPUT\r\n");

test("a reset after the move-aside: the holding file is restored, then replaced", async () => {
  const r = await build(undefined, { "T.$$P": OLD });
  assert.equal(r.code, 0);
  assert.ok(!Buffer.from(r.files.get("T.COM")).equals(OLD), "new output in place");
  assert.equal(r.files.has("T.$$P"), false, "holding file removed");
});

test("a reset after placing: the stale holding file is dropped", async () => {
  const r = await build(undefined, { "T.COM": NEWER, "T.$$P": OLD });
  assert.equal(r.code, 0);
  assert.ok(!Buffer.from(r.files.get("T.COM")).equals(NEWER), "new output in place, not the stale copy");
  assert.equal(r.files.has("T.$$P"), false, "stale holding file removed");
});

test("a failed restore keeps the holding file and fails the build", async () => {
  const r = await build((from) => from === "T.$$P", { "T.$$P": OLD });
  assert.equal(r.code, 0xff00);
  assert.ok(r.console.includes("rename failed"), r.console);
  assert.deepEqual(Buffer.from(r.files.get("T.$$P")), OLD, "old output still held");
});

test("a failed delete of a stale holding file fails the build", async () => {
  const r = await build(undefined, { "T.COM": NEWER, "T.$$P": OLD }, (name) => name === "T.$$P");
  assert.equal(r.code, 0xff00);
  assert.deepEqual(Buffer.from(r.files.get("T.COM")), NEWER, "output left as placed");
  assert.ok(r.files.has("T.$$P"), "holding file still there to report");
});
