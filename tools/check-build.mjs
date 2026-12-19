#!/usr/bin/env node
// A built COM against build.json: the bytes and hash recorded there, in build/ and
// in dist. A byte that differs fails the build. After a change to the source,
// --record writes the new figures into build.json. For TED it also reads
// build/ted/ted.sym: TED.PRJ's 1,025-byte room after the start-up overlay
// must end by the shadow state, STPLIM+1 <= TRMSHA, the workspace by the
// text, WOREND <= TEXTBASE, and the image must end where the map says,
// IMGEND - CODEBASE bytes. The image holds no DS fill: a variable is placed
// by EQU past the image, and the only DS in ted/src aligns an RST slot in
// the start-up's copy of them, DS rstImg+N-$.
//
//   node tools/check-build.mjs [TAS|TED] [--record]

import { createHash } from "node:crypto";
import { readFileSync, readdirSync, writeFileSync } from "node:fs";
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

/** The faults of TED's memory partition, from the text of its ted.sym and the image's length. */
export function limits(sym, bytes) {
  const at = new Map(sym.trim().split(/\r?\n/).map((l) => l.trim().split(/\s+/)).map(([a, n]) => [n, parseInt(a, 16)]));
  const hex = (v) => `${v.toString(16).toUpperCase().padStart(4, "0")}h`;
  const out = [];
  const need = ["STPLIM", "TRMSHA", "WOREND", "TEXTBASE", "IMGEND", "CODEBASE"].filter((n) => !at.has(n));
  if (need.length) return need.map((n) => `ted.sym: no ${n}`);
  if (at.get("STPLIM") + 1 > at.get("TRMSHA")) out.push(`ted.sym: STPLIM ${hex(at.get("STPLIM"))} reaches TRMSHA ${hex(at.get("TRMSHA"))}: TED.PRJ's room runs into the shadow state`);
  if (at.get("WOREND") > at.get("TEXTBASE")) out.push(`ted.sym: WOREND ${hex(at.get("WOREND"))} is past TEXTBASE ${hex(at.get("TEXTBASE"))}: the workspace runs into the text`);
  const want = at.get("IMGEND") - at.get("CODEBASE");
  if (bytes !== want) out.push(`image: ${bytes} bytes, the map's IMGEND - CODEBASE is ${want}`);
  return out;
}

/** The DS lines of TED's sources, each [file, text], that put fill into the image. */
export function fills(sources) {
  const out = [];
  for (const [file, text] of sources) {
    text.split(/\r?\n/).forEach((line, i) => {
      const m = line.replace(/;.*/, "").match(/^(?:[A-Za-z_.][\w.]*:?)?\s+DS\s+(.*?)\s*$/i);
      if (m && !/^rstImg\+\d+-\$$/.test(m[1])) out.push(`${file}:${i + 1}: DS ${m[1]} is fill in the image`);
    });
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
  // A partition past its limits is never recorded.
  const src = resolve(ROOT, "ted/src");
  const sources = () => readdirSync(src).filter((f) => f.endsWith(".asm")).sort().map((f) => [f, readFileSync(resolve(src, f), "latin1")]);
  const broken = name.startsWith("TED") ? [...limits(readFileSync(resolve(ROOT, `build/${name.toLowerCase()}/${name.toLowerCase()}.sym`), "latin1"), files[0][1].length), ...fills(sources())] : [];
  for (const f of broken) console.error(f);
  if (broken.length) process.exit(1);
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
