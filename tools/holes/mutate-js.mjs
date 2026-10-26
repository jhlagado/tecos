#!/usr/bin/env node
// Mutation score of a host reference's check (M8). Each mutant changes one
// thing in the reference's JavaScript: an equality or a comparison for its
// opposite or its neighbour, a + for a -, an && for an ||, or a number moved
// by one. The reference is mutated in a copy of the tools, never in place,
// and each mutant runs the reference's own check there: for the host
// decoder, its exhaustive comparison with desktop Atom; for the successor
// reference, the emulator anchor. A check that fails kills the mutant.
//
//   node tools/holes/mutate-js.mjs z80dis|succ-spec [OUT.json]

import { execFileSync } from "node:child_process";
import { cpSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync, mkdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { ROOT } from "../tecos.mjs";

const TARGETS = {
  "z80dis": { file: "tools/z80dis.mjs", check: ["--test", "test/z80dis.test.mjs"] },
  "succ-spec": { file: "tools/holes/succ-spec.mjs", check: ["tools/holes/anchor-succ.mjs"], env: { ANCHOR_FIRST: "1" } },
};

/** One-change variants of JavaScript source, comments left alone. */
export function jsMutants(source) {
  const lines = source.split("\n");
  const out = [];
  const swaps = [["===", "!=="], ["!==", "==="], [" <= ", " < "], [" >= ", " > "], [" < ", " <= "], [" > ", " >= "], [" + ", " - "], [" - ", " + "], ["&&", "||"], ["||", "&&"]];
  lines.forEach((line, i) => {
    const code = line.replace(/\/\/.*$/, "");
    if (/^\s*(\*|\/\*|import|export \{)/.test(line)) return;
    const put = (what, text) => { const c = lines.slice(); c[i] = text; out.push({ line: i + 1, what, text: c.join("\n") }); };
    for (const [a, b] of swaps) {
      let k = code.indexOf(a);
      while (k >= 0) {
        put(`${a.trim()} to ${b.trim()}`, line.slice(0, k) + b + line.slice(k + a.length));
        k = code.indexOf(a, k + a.length);
      }
    }
    const re = /(?<![\w$.])(0x[0-9a-fA-F]+|\d+)(?![\w.])/g;
    let m;
    while ((m = re.exec(code)) !== null) {
      // Inside a string or a template's text the number is not code.
      const before = code.slice(0, m.index);
      if ((before.match(/["'`]/g) ?? []).length % 2) continue;
      const v = m[0].startsWith("0x") ? parseInt(m[0], 16) : Number(m[0]);
      put(`${m[0]} to ${v + 1}`, line.slice(0, m.index) + String(v + 1) + line.slice(m.index + m[0].length));
    }
  });
  return out;
}

if (process.argv[1] && process.argv[1].endsWith("mutate-js.mjs")) {
  const [, , name, outFile] = process.argv;
  const t = TARGETS[name];
  const work = mkdtempSync(join(tmpdir(), "thorium-mutjs-"));
  try {
    for (const d of ["tools", "test"]) cpSync(resolve(ROOT, d), join(work, d), { recursive: true });
    for (const f of ["build.json", "study.json"]) cpSync(resolve(ROOT, f), join(work, f));
    cpSync(resolve(ROOT, "package.json"), join(work, "package.json"));
    symlinkSync(resolve(ROOT, "node_modules"), join(work, "node_modules"));
    symlinkSync(resolve(ROOT, "build"), join(work, "build"));
    mkdirSync(join(work, "evidence/t3"), { recursive: true });
    const source = readFileSync(resolve(ROOT, t.file), "utf8");
    const all = jsMutants(source);
    const rows = { reference: t.file, check: t.check.join(" "), mutants: all.length, killed: 0, survivors: [] };
    for (const mu of all) {
      writeFileSync(join(work, t.file), mu.text);
      try {
        execFileSync(process.execPath, t.check, { cwd: work, stdio: "pipe", env: { ...process.env, ...(t.env ?? {}) }, timeout: 600_000 });
        rows.survivors.push({ line: mu.line, what: mu.what });
      } catch {
        rows.killed += 1;
      }
    }
    rows.score = +(rows.killed / rows.mutants).toFixed(4);
    if (outFile) writeFileSync(resolve(outFile), JSON.stringify(rows, null, 1) + "\n");
    console.log(JSON.stringify({ ...rows, survivors: rows.survivors.length }));
  } finally {
    rmSync(work, { recursive: true, force: true });
  }
}
