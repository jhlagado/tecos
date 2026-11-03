#!/usr/bin/env node
// A built COM against build.json: the bytes and hash recorded there, in build/ and
// in dist. A byte that differs fails the build. After a change to the source,
// --record writes the new figures into build.json.
//
//   node tools/check-build.mjs [TAS|TED] [--record]

import { createHash } from "node:crypto";
import { readFileSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";

/** The faults of the files, each [name, bytes], against an artifact's row. */
export function faults(row, files) {
  const out = [];
  for (const [name, bytes] of files) {
    const sha256 = createHash("sha256").update(bytes).digest("hex");
    if (bytes.length !== row.bytes) out.push(`${name}: ${bytes.length} bytes, build.json has ${row.bytes}`);
    if (sha256 !== row.sha256) out.push(`${name}: ${sha256}, build.json has ${row.sha256}`);
  }
  return out;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
  const path = resolve(ROOT, "build.json");
  const build = JSON.parse(readFileSync(path, "utf8"));
  const name = process.argv.includes("TED") ? "TED" : "TAS";
  const row = (build.artifacts[`${name}.COM`] ??= { built: `tools/build-${name.toLowerCase()}.sh`, bytes: 0, sha256: "" });
  const files = [`build/${name.toLowerCase()}/${name}.COM`, `dist/${name}.COM`].map((n) => [n, readFileSync(resolve(ROOT, n))]);
  if (process.argv.includes("--record")) {
    row.bytes = files[0][1].length;
    row.sha256 = createHash("sha256").update(files[0][1]).digest("hex");
    writeFileSync(path, `${JSON.stringify(build, null, 2)}\n`);
  }
  const bad = faults(row, files);
  for (const f of bad) console.error(f);
  if (bad.length) process.exit(1);
  console.log(`${name}.COM ${row.bytes} bytes, as build.json records`);
}
