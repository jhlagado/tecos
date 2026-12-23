#!/usr/bin/env node
// Compact assembly checks (tools/lib/style-compact.mjs) on the ROM sources, the
// drivers and the diagnostics: src/ and its subfolders, services/, diag/ and
// hwtest/ (the gen/ folders excluded), SHELL.COM's sources, SAMPLE.ASM, DEMO.ASM, the diagnostics' MON3 stub and the
// tests' AREA.COM, AREA3.SVC and PUT.COM. Prints each file's figures and, with
// --faults, each fault.
//
//   node tools/style-check.mjs [--json FILE] [--faults] [--strict] [FILE...]
//
// services/mon3 keeps the layout it was imported with until its sources are
// cleaned up. Name its files to check them.
//
// --strict exits 1 when any file breaks a rule; without it the run reports.
// Current rules and protected legacy profiles: docs/assembly-style.md.

import { readFileSync, readdirSync, statSync, writeFileSync } from "node:fs";
import { basename, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { checkCompactSource, checkNames } from "./lib/style-compact.mjs";

const ROOT = resolve(fileURLToPath(import.meta.url), "../..");
const args = process.argv.slice(2);
const flag = (f) => args.includes(f);
const value = (f) => (args.includes(f) ? args[args.indexOf(f) + 1] : undefined);

/** The sources the style covers, as paths from ROOT. */
export function sources(root = ROOT) {
  const out = [];
  const walk = (dir) => {
    for (const name of readdirSync(resolve(root, dir)).sort()) {
      const path = `${dir}/${name}`;
      if (path === "src/gen" || path === "diag/gen" || path === "hwtest/gen" || path === "services/mon3") continue;
      if (statSync(resolve(root, path)).isDirectory()) walk(path);
      else if (/\.(asm|inc)$/i.test(name)) out.push(path);
    }
  };
  walk("src");
  walk("services");
  walk("diag");
  walk("hwtest");
  out.push("programs/shell.asm", "programs/shellkey.asm", "programs/shellio.asm", "programs/shelldir.asm", "programs/shellcmd.asm", "programs/SAMPLE.ASM", "programs/DEMO.ASM", "test/programs/mon3stub.asm", "test/programs/area.asm", "test/programs/area3.asm", "test/programs/put.asm");
  return out;
}

const given = args.filter((a, i) => !a.startsWith("--") && !["--json"].includes(args[i - 1]));
const files = given.length ? given.map((f) => relative(ROOT, resolve(f))) : sources();
const entries = JSON.parse(readFileSync(resolve(ROOT, "tools/compact-routines.json"), "utf8"));
const exceptions = JSON.parse(readFileSync(resolve(ROOT, "tools/compact-exceptions.json"), "utf8"));
// Sources swept to Names (Origo MD-16): each is held to it from then on.
const swept = JSON.parse(readFileSync(resolve(ROOT, "tools/names-swept.json"), "utf8"));
const results = files.map((f) => {
  const text = readFileSync(resolve(ROOT, f), "latin1");
  const r = checkCompactSource(text, basename(f), entries[f], exceptions[f]);
  if (swept.includes(f)) r.faults.push(...checkNames(text));
  return { file: f, ...r };
});

const pad = (s, n) => String(s).padStart(n);
console.log(`${"file".padEnd(22)} ${pad("lines", 5)} ${pad("code", 5)} ${pad("comm%", 5)} ${pad("routines", 8)} ${pad("no hdr", 6)} ${pad("run", 4)} ${pad("bytes", 6)}  faults`);
for (const r of results) {
  const kinds = [...new Set(r.faults.map((f) => f.rule))].join(",");
  console.log(`${r.file.padEnd(22)} ${pad(r.lines, 5)} ${pad(r.codeLines, 5)} ${pad(Math.round(r.share * 100), 5)} ${pad(r.routines, 8)} ${pad(r.headless, 6)} ${pad(r.longestRun, 4)} ${pad(r.bytes, 6)}  ${kinds}`);
  if (flag("--faults")) for (const f of r.faults) console.log(`  ${r.file}:${f.line}: ${f.rule}: ${f.what}`);
}
const json = value("--json");
if (json) writeFileSync(json, JSON.stringify(results, null, 2) + "\n");
if (flag("--strict") && results.some((r) => r.faults.length)) process.exit(1);
