#!/usr/bin/env node
// Check every debug file TAS wrote in H1 against desktop Atom's listing of
// the same program: the same globals and privates by name and value, labels
// and equates told apart, every comment pointer at a semicolon in the source
// TAS read, regions starting at the origin, and the image sum.
//
//   node tools/dbg-check.mjs        writes evidence/t1/dbg-check.json

import { readFileSync, readdirSync, writeFileSync, existsSync } from "node:fs";
import { join, resolve } from "node:path";
import { ROOT } from "./tecos.mjs";
import { desktopAtom } from "./desktop.mjs";
import { census } from "./census.mjs";
import { parseDbg } from "./dbg.mjs";

const DIR = resolve(ROOT, "evidence/t1/dbg");
const MANIFEST = JSON.parse(readFileSync(resolve(ROOT, "corpus/manifest.json"), "utf8"));

function files(p) {
  if (p.name.startsWith("suite/")) return { [p.entry]: readFileSync(resolve(ROOT, "corpus/suite", p.entry)) };
  const dir = resolve(ROOT, "corpus", p.name);
  return Object.fromEntries(readdirSync(dir).map((n) => [n, readFileSync(join(dir, n))]));
}

const rows = [];
let failures = 0;
for (const p of MANIFEST.programs) {
  const key = p.name.replace("/", "-");
  const path = resolve(DIR, `${key}.DBG`);
  if (!existsSync(path)) continue;
  const problems = [];
  const d = parseDbg(readFileSync(path));
  const sources = JSON.parse(readFileSync(resolve(DIR, `${key}.sources.json`), "utf8"));
  const image = p.outputs.COM ? "OUT.COM" : "OUT.HEX";
  const desk = desktopAtom(files(p), p.entry, ["OUT.LST", image], { target: p.target, defines: p.defines });
  const c = census(desk.outputs["OUT.LST"].toString("latin1"));
  // Symbols: name, value and label-or-equate.
  const want = new Map(c.symbols.map((s) => [`${s.name.toUpperCase()}`, s]));
  const got = [...d.globals, ...d.groups.flatMap((g) => g.records)];
  const seen = new Map();
  for (const s of got) {
    const k = s.name;
    if (seen.has(k) && !s.private) problems.push(`global ${k} twice`);
    seen.set(k, (seen.get(k) ?? 0) + 1);
    // Private names repeat across scopes: check by name and value.
    const w = c.symbols.find((x) => x.name.toUpperCase() === k && x.value === s.value);
    if (!w) { problems.push(`${k}=${s.value.toString(16)} not in the listing`); continue; }
    if (w.equate === s.label) problems.push(`${k}: listing says ${w.equate ? "equate" : "label"}`);
  }
  if (got.length !== c.symbols.length) problems.push(`${got.length} symbols against the listing's ${c.symbols.length}`);
  // Globals sorted by value.
  for (let i = 1; i < d.globals.length; i += 1) if (d.globals[i - 1].value > d.globals[i].value) { problems.push("globals not sorted"); break; }
  // Comments at semicolons.
  // Atom's front end hands a % directive line to the tokenizer as a comment,
  // so its pointer lands on the '%'. Readers skip every pointer not at ';'.
  let badComments = 0;
  let directives = 0;
  for (const cm of d.comments) {
    const part = d.parts[cm.part];
    const text = part && sources[part.file];
    if (text && text[cm.offset] === "%") directives += 1;
    else if (!text || text[cm.offset] !== ";") badComments += 1;
  }
  // Every part's recorded length is its file's, to the first ^Z.
  let badLengths = 0;
  for (const L of d.partLengths) {
    const t = sources[d.parts[L.part]?.file];
    const n = t === undefined ? -1 : t.indexOf("\x1a") < 0 ? t.length : t.indexOf("\x1a");
    if (n !== L.length) badLengths += 1;
  }
  if (badLengths || d.partLengths.length !== d.parts.length) problems.push(`${badLengths} part lengths wrong, ${d.partLengths.length} for ${d.parts.length} parts`);
  if (badComments) problems.push(`${badComments} of ${d.comments.length} comments neither at a semicolon nor a directive`);
  // Regions and the image.
  if (!d.regions.length || d.regions[0].address < d.header.origin) problems.push(`first region at ${d.regions[0]?.address}`);
  let sum = 0;
  if (p.outputs.COM) {
    const com = desk.outputs[image];
    for (const b of com) sum = (sum + b) & 0xffff;
    if (com.length !== d.header.end - d.header.origin) problems.push(`image ${com.length} bytes, header ${d.header.end - d.header.origin}`);
  } else {
    for (const line of desk.outputs[image].toString("latin1").split(/\r?\n/)) {
      if (!line.startsWith(":") || line.slice(7, 9) !== "00") continue;
      const b = Buffer.from(line.slice(1), "hex");
      for (let i = 0; i < b[0]; i += 1) sum = (sum + b[4 + i]) & 0xffff;
    }
  }
  if (sum !== d.header.sum) problems.push(`sum ${sum.toString(16)} against the header's ${d.header.sum.toString(16)}`);
  // Collisions in runs of equal values.
  let collisions = 0;
  for (let i = 0; i < d.globals.length; i += 1) for (let j = i + 1; j < d.globals.length && d.globals[j].value === d.globals[i].value; j += 1) if (d.globals[j].hash === d.globals[i].hash) collisions += 1;
  const row = {
    program: p.name,
    bytes: readFileSync(path).length,
    imageBytes: d.header.end - d.header.origin,
    sourceBytes: p.sourceBytes,
    symbols: got.length,
    globals: d.globals.length,
    privates: got.length - d.globals.length,
    groups: d.groups.length,
    regions: d.regions.length,
    hints: d.hints.length,
    comments: d.comments.length,
    directivePointers: directives,
    partLengths: d.partLengths.length,
    collisions,
    problems,
  };
  if (problems.length) failures += 1;
  rows.push(row);
  console.log(`${problems.length ? "FAIL" : "ok  "} ${p.name}: ${row.bytes} bytes, ${row.symbols} symbols, ${row.regions} regions, ${row.hints} hints, ${row.comments} comments, ${collisions} collisions${problems.length ? "\n     " + problems.slice(0, 6).join("\n     ") : ""}`);
}
writeFileSync(resolve(ROOT, "evidence/t1/dbg-check.json"), JSON.stringify({ what: "every debug file from H1 against desktop Atom's listing of the same program", rows, failures }, null, 1) + "\n");
console.log(`${rows.length} files, ${failures} failing`);
process.exit(failures ? 1 : 0);
