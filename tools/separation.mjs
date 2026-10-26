#!/usr/bin/env node
// The study-separation check, ported from origo's tools/separation/check.ts
// at the pinned commit (its rule, not its walk): every text file of this
// repository is scanned for another study's lexicon terms outside the
// citation forms "(P1: ...)", "[P1: ...](...)" and "P1-X12". This
// repository is study 2's product. The registry and the lexicons are read
// from origo's origin/main; the check fails if origo's check.ts or
// check_test.ts no longer hash as pinned, so that the port is reviewed
// against the new version before the pin moves.
//
//   node tools/separation.mjs [--origo ~/projects/origo]

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync, readdirSync, statSync } from "node:fs";
import { join, resolve, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { homedir } from "node:os";

const HERE = resolve(dirname(fileURLToPath(import.meta.url)), "..");
export const PIN = {
  // Moved from 541fc8e after review: a1e18e7 changed check.ts's header
  // comment only, which points at the rules' new place; the rule is the same.
  commit: "a1e18e7",
  "tools/separation/check.ts": "8cf6d15b171f76b49d38358836157f524aba633a65fe1bd27bc53d40687451a3",
  "tools/separation/check_test.ts": "ba676a24a66282aacd3ae76a2b9d5cda27a046ae35c44fa5fd227d23c5bab46c",
};
const OWNER = 2;
const TEXT = /\.(md|ts|mjs|js|json|sh|txt|asm|inc)$/i;
const SKIP = new Set([".git", "node_modules", "build", "upstream"]);

const arg = process.argv.indexOf("--origo");
const ORIGO = arg > 0 ? process.argv[arg + 1] : join(homedir(), "projects/origo");
const show = (path) => execFileSync("git", ["-C", ORIGO, "show", `origin/main:${path}`]);
const sha = (b) => createHash("sha256").update(b).digest("hex");

/** Origo's matcher, as in check.ts: capitals match only in capitals. */
function matcher(study, lexicon) {
  const regexes = lexicon.names.map((name) => {
    const escaped = name.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    return { term: name, re: new RegExp(`(?<![\\w.])${escaped}(?![\\w])`, name === name.toUpperCase() ? "" : "i") };
  });
  for (const p of lexicon.patterns) regexes.push({ term: p, re: new RegExp(p) });
  return { number: study.number, regexes };
}

const strip = (line) => line
  .replace(/\[P\d+:[^\]]*\]\([^)]*\)/g, " ")
  .replace(/\(P\d+:[^)]*\)/g, " ")
  .replace(/\bP\d+-[A-Za-z]+-?\d+[A-Za-z]?\b/g, " ");

function* walk(dir, rel = "") {
  for (const name of readdirSync(dir)) {
    if (SKIP.has(name)) continue;
    const path = rel ? `${rel}/${name}` : name;
    const full = join(dir, name);
    if (statSync(full).isDirectory()) yield* walk(full, path);
    else if (TEXT.test(name)) yield path;
  }
}

export function check() {
  const problems = [];
  for (const f of ["tools/separation/check.ts", "tools/separation/check_test.ts"]) {
    const h = sha(show(f));
    if (h !== PIN[f]) problems.push(`origo's ${f} has changed since ${PIN.commit}: ${h}`);
  }
  const reg = JSON.parse(show("studies/registry.json"));
  const matchers = reg.studies.map((s) => matcher(s, JSON.parse(show(s.lexicon))));
  const violations = [];
  for (const path of walk(HERE)) {
    let example = 0;
    readFileSync(join(HERE, path), "latin1").split(/\r?\n/).forEach((raw, i) => {
      const opens = raw.match(/^>\s*Example \(P(\d+):/);
      if (opens) example = Number(opens[1]);
      else if (!raw.startsWith(">")) example = 0;
      const line = strip(raw);
      for (const m of matchers) {
        if (m.number === OWNER || m.number === example) continue;
        for (const { term, re } of m.regexes) if (re.test(line)) violations.push(`${path}:${i + 1}: names P${m.number}'s ${JSON.stringify(term)}`);
      }
    });
  }
  return { problems, violations };
}

if (process.argv[1] && process.argv[1].endsWith("separation.mjs")) {
  const { problems, violations } = check();
  for (const p of [...problems, ...violations]) console.log(p);
  if (problems.length || violations.length) {
    console.log(`${problems.length} pin problems, ${violations.length} violations`);
    process.exit(1);
  }
  console.log(`separation: clean (origo ${PIN.commit})`);
}
