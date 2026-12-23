// The debug file, NAME.TBG, sits on the output's drive when the command names one,
// and on the source's drive otherwise. This copy of the host runner keeps
// separate drive contents. Drive A is current.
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
const runtime = "@jhlagado/debug80-runtime/z80/runtime";
src = replaceOnce(src, runtime, import.meta.resolve(runtime));
src = replaceOnce(src, 'const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");',
  `const ROOT = ${JSON.stringify(root)};`);
src = replaceOnce(src, 'const setFcb = (mem, at, name) => {\n  const [base, type] = (name ?? "").split(".");\n  mem[at] = 0;',
  'const setFcb = (mem, at, name0) => {\n  const drv = /^([A-P]):(.*)$/.exec(name0 ?? "");\n  const name = drv ? drv[2] : name0;\n  const [base, type] = (name ?? "").split(".");\n  mem[at] = drv ? drv[1].charCodeAt(0) - 64 : 0;');
src = replaceOnce(src, "  return type ?", '  const drive = mem[at] > 1 ? String.fromCharCode(64 + mem[at]) + ":" : "";\n  return drive + (type ?');
src = replaceOnce(src, ': text(at + 1, 8);', ': text(at + 1, 8));');
src = replaceOnce(src, "  let bytes = files.get(output) ?? null;", '  let bytes = files.get(output.replace(/^A:/, "")) ?? null;');
src = replaceOnce(src, "case 19: files.delete(name); break;",
  "case 19: if (protectedFiles.has(name)) result = 255; else files.delete(name); break;");
src = replaceOnce(src, "case 23: { const bytes",
  "case 23: { if (files.has(fcbName(mem, at + 16))) { result = 255; break; } const bytes");
src = replaceOnce(src, "    const name = fcbName(mem, at);\n",
  "    const name = fcbName(mem, at);\n    if (cpu.c === 15 || cpu.c === 22 || cpu.c === 23) globalThis.__fcbLog.push({ c: cpu.c, name, drive: mem[at], toDrive: mem[at + 16] });\n");
const host = join(work, "host.mjs");
writeFileSync(host, src);
const { assemble } = await import(pathToFileURL(host).href);

async function debugFcbs(out, options = {}) {
  const dir = mkdtempSync(join(work, "src-"));
  writeFileSync(join(dir, "T.ASM"), " DB 1\n RET\n");
  globalThis.__fcbLog = [];
  const r = await assemble({ dir, root: "T.ASM", out, ...options });
  const log = globalThis.__fcbLog;
  return {
    r,
    make: log.find((e) => e.c === 22 && e.name.endsWith("T.$$D")),
    rename: log.find((e) => e.c === 23 && e.name.endsWith("T.$$D")),
    checked: log.filter((e) => e.c === 15 && e.name.endsWith("T.TBG")).map((e) => e.name),
  };
}

for (const [out, drive] of [["B:T.COM", 2], ["B:T.HEX", 2], ["A:T.COM", 1]]) {
  test(`NAME.TBG takes the output's drive: ${out}`, async () => {
    const { r, make, rename } = await debugFcbs(out);
    assert.equal(make.drive, drive, "work file created on the output's drive");
    assert.equal(rename.toDrive, drive, "renamed to NAME.TBG on the output's drive");
    const prefix = drive === 1 ? "" : "B:";
    assert.ok(r.files.has(prefix + "T.TBG"), "NAME.TBG exists");
    assert.ok(r.files.has(prefix + out.slice(2)), "the output exists under its name");
  });
}

test("NAME.TBG stays on the source's drive when no output drive is named", async () => {
  const { r, make, rename } = await debugFcbs(undefined);
  assert.equal(make.drive, 0, "no drive named: default drive, the source's");
  assert.equal(rename.toDrive, 0);
  assert.ok(r.files.has("T.TBG"));
});

const oldImage = Buffer.from("old image"), oldSymbols = Buffer.from("old symbols");
const prior = { "T.TBG": oldSymbols, "B:T.COM": oldImage, "B:T.TBG": oldSymbols };

test("a read-only sidecar on the source drive leaves the output drive writable", async () => {
  const { r, checked } = await debugFcbs("B:T.COM", { initialFiles: prior, readOnly: ["T.TBG"] });
  assert.equal(r.code, 0, r.console);
  assert.deepEqual(checked, ["B:T.TBG"]);
  assert.deepEqual(Buffer.from(r.files.get("T.TBG")), oldSymbols);
  assert.deepEqual([...r.files.get("B:T.COM").subarray(0, 2)], [1, 0xc9]);
  assert.equal(Buffer.from(r.files.get("B:T.TBG")).subarray(-128, -124).toString(), "TDBG");
});

test("a read-only sidecar on the output drive preserves both published files", async () => {
  const { r, checked } = await debugFcbs("B:T.COM", { initialFiles: prior, readOnly: ["B:T.TBG"] });
  assert.equal(r.code, 0xff00);
  assert.match(r.console, /read-only/);
  assert.deepEqual(checked, ["B:T.TBG"]);
  assert.deepEqual(Buffer.from(r.files.get("B:T.COM")), oldImage);
  assert.deepEqual(Buffer.from(r.files.get("B:T.TBG")), oldSymbols);
  assert.deepEqual(Buffer.from(r.files.get("T.TBG")), oldSymbols);
  assert.equal(r.files.has("B:T.$$D"), false);
  assert.equal(r.files.has("B:T.$$O"), false);
});
