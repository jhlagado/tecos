#!/usr/bin/env node
// Move pinned inputs in test/inputs.json to another commit of their repo.
//
// Usage: node tools/pin.mjs COMMIT NAME... (npm run pin -- COMMIT NAME...)
// COMMIT is a full 40-digit commit or a branch name, which is pinned at
// the commit it names now. GitHub serves no abbreviated commit.
//
// For each NAME, the file at the entry's path is read from COMMIT of the
// entry's repo, and the entry's commit, source, bytes and sha256 are rewritten
// to match it. Every NAME must come from the same repo. Nothing is written
// unless every file is found. Afterwards `npm run inputs -- --refresh NAME...`
// replaces the local copies in .inputs/. Sizes and hashes the tests derive from
// these files still need their own update.
//
// Example, after a new TBUG Preview build is committed to TBUG's dist/:
//   node tools/pin.mjs <tbug commit> TBUG.SVC TBUG.HLP

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { inputsDir } from "./lib/pins.mjs";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const MANIFEST = resolve(ROOT, "test/inputs.json");
const [commit, ...names] = process.argv.slice(2);
if (!commit || !names.length || /^[0-9a-f]{4,39}$/.test(commit)) {
  console.error("usage: node tools/pin.mjs COMMIT|BRANCH NAME...");
  process.exit(2);
}

const manifest = JSON.parse(readFileSync(MANIFEST, "utf8"));
const entries = names.map((name) => {
  const entry = manifest.inputs[name];
  if (!entry) throw new Error(`${name} isn't in test/inputs.json`);
  if (!entry.repo || !entry.path || entry.tree) throw new Error(`${name} has no repo and file path to pin from`);
  return [name, entry];
});
const repos = new Set(entries.map(([, e]) => e.repo));
if (repos.size !== 1) throw new Error(`the names come from ${[...repos].join(" and ")}; pin one repo at a time`);
const [repo] = repos;

const git = (cwd, ...a) => execFileSync("git", a, { cwd, maxBuffer: 1 << 26, stdio: ["ignore", "pipe", "pipe"] });
const work = resolve(inputsDir(ROOT), `.git-pin-${repo.replace(/\W/g, "-")}`);
if (!existsSync(resolve(work, ".git"))) {
  mkdirSync(work, { recursive: true });
  git(work, "init", "-q");
  git(work, "remote", "add", "origin", `https://github.com/${repo}.git`);
}
git(work, "fetch", "-q", "--depth", "1", "origin", commit);
const full = git(work, "rev-parse", "FETCH_HEAD").toString().trim();

const updates = entries.map(([name, entry]) => {
  const bytes = git(work, "show", `${full}:${entry.path}`);
  return [name, entry, bytes];
});
for (const [name, entry, bytes] of updates) {
  entry.commit = full;
  entry.source = `${repo} ${full.slice(0, 7)}, ${entry.path}`;
  entry.bytes = bytes.length;
  entry.sha256 = createHash("sha256").update(bytes).digest("hex");
  console.log(`${name}: ${repo} ${full.slice(0, 7)} ${entry.path}, ${entry.bytes} bytes, sha256 ${entry.sha256}`);
}
writeFileSync(MANIFEST, `${JSON.stringify(manifest, null, 2)}\n`);
