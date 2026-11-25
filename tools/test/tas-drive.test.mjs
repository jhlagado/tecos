// The debug file, NAME.TBG, sits on the output's drive when the command names one,
// and on the source's drive otherwise. The runner keys files by name alone, so this
// test runs a copy of tools/tas.mjs that honours a drive prefix and logs the drive
// byte of each debug-file FCB the BDOS sees. The shipped runner is unchanged.
import assert from "node:assert/strict";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const root = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const work = mkdtempSync(join(tmpdir(), "tas-drive-"));
after(() => rmSync(work, { recursive: true, force: true }));

const replaceOnce = (text, from, to) => {
  assert.equal(text.split(from).length - 1, 1, `patch target not unique: ${from.slice(0, 40)}`);
  return text.replace(from, to);
};
let src = readFileSync(join(root, "tools/tas.mjs"), "utf8");
src = replaceOnce(src, 'const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");',
  `const ROOT = ${JSON.stringify(root)};`);
src = replaceOnce(src, 'const setFcb = (mem, at, name) => {\n  const [base, type] = (name ?? "").split(".");\n  mem[at] = 0;',
  'const setFcb = (mem, at, name0) => {\n  const drv = /^([A-P]):(.*)$/.exec(name0 ?? "");\n  const name = drv ? drv[2] : name0;\n  const [base, type] = (name ?? "").split(".");\n  mem[at] = drv ? drv[1].charCodeAt(0) - 64 : 0;');
src = replaceOnce(src, "  let bytes = files.get(output) ?? null;", '  let bytes = files.get(output.replace(/^[A-P]:/, "")) ?? null;');
src = replaceOnce(src, "    const name = fcbName(mem, at);\n",
  "    const name = fcbName(mem, at);\n    if (cpu.c === 22 || cpu.c === 23) (globalThis.__fcbLog ??= []).push({ c: cpu.c, name, drive: mem[at], toDrive: mem[at + 16] });\n");
const host = join(work, "host.mjs");
writeFileSync(host, src);
const { assemble } = await import(pathToFileURL(host).href);

async function debugFcbs(out) {
  const dir = mkdtempSync(join(work, "src-"));
  writeFileSync(join(dir, "T.ASM"), " DB 1\n RET\n");
  globalThis.__fcbLog = [];
  const r = await assemble({ dir, root: "T.ASM", out });
  const log = globalThis.__fcbLog;
  return {
    r,
    make: log.find((e) => e.c === 22 && e.name === "T.$$D"),
    rename: log.find((e) => e.c === 23 && e.name === "T.$$D"),
  };
}

for (const [out, drive] of [["B:T.COM", 2], ["B:T.HEX", 2], ["A:T.COM", 1]]) {
  test(`NAME.TBG takes the output's drive: ${out}`, async () => {
    const { r, make, rename } = await debugFcbs(out);
    assert.equal(make.drive, drive, "work file created on the output's drive");
    assert.equal(rename.toDrive, drive, "renamed to NAME.TBG on the output's drive");
    assert.ok(r.files.has("T.TBG"), "NAME.TBG exists");
    assert.ok(r.files.has(out.slice(2)), "the output exists under its name");
  });
}

test("NAME.TBG stays on the source's drive when no output drive is named", async () => {
  const { r, make, rename } = await debugFcbs(undefined);
  assert.equal(make.drive, 0, "no drive named: default drive, the source's");
  assert.equal(rename.toDrive, 0);
  assert.ok(r.files.has("T.TBG"));
});
