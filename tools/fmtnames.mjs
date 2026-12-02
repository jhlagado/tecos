#!/usr/bin/env node
// Names, as Origo MD-16 has them (bindings/z80-cpm/assembly-style.md), on
// every TED source listed as swept in tools/fmtdata/names.json.
// Usage: node tools/fmtnames.mjs [tools/fmtdata/names.json]
//
// In a swept file a code label is camel case (seek, selCopy), a branch a
// private label named as code (.loop, .nextRow), private data as data
// (.Msg, MD-22), a data label (DB, DW or DS on its line
// or the next) Pascal case (SelAnchor), and an EQU name capitals with _
// (PAGE_SIZE) or, for a workspace variable TED places by EQU, Pascal case. Every reference in it to
// a name defined anywhere in TED is spelled as the definition is. Published
// names (abi.inc's) keep their letters and are not judged. Prints one JSON
// line; exit 1 when a swept file breaks a rule.

import { readFileSync, readdirSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const SRC = join(ROOT, "ted/src");
const list = JSON.parse(readFileSync(resolve(ROOT, process.argv[2] ?? "tools/fmtdata/names.json"), "utf8"));
const swept = new Set(list.swept), published = new Set(list.published.map((n) => n.toLowerCase()));

const CAMEL = /^[a-z][a-z0-9]*(?:[A-Z][a-z0-9]*)*$/;
const PASCAL = /^[A-Z][a-z0-9]+(?:[A-Z][a-z0-9]*)*$/;
const CAPS = /^[A-Z][A-Z0-9_]*$/;
const PRIVATE = /^\.[a-z][a-zA-Z0-9]*$/;

// The code of a line, before its comment, with strings blanked.
const code = (line) => {
  let out = "", q = null;
  for (const ch of line) {
    if (q) { out += ch === q ? (q = null, ch) : " "; continue; }
    if (ch === ";") break;
    if (ch === '"' || ch === "'") q = ch;
    out += ch;
  }
  return out;
};
// Each definition: its name, kind and place.
function definitions(file, lines) {
  const out = [];
  lines.forEach((raw, i) => {
    const l = code(raw);
    let m;
    if ((m = l.match(/^(\.[A-Za-z_][\w]*):?\s+(DB|DW|DS)\b/i))) out.push({ name: m[1], kind: "private-data", file, line: i + 1 });
    else if ((m = l.match(/^(\.[A-Za-z_][\w]*):?\s*$/))) {
      // A private label is named as a public one of its kind (MD-22).
      let j = i + 1;
      while (j < lines.length && /^\s*(;.*)?$/.test(lines[j])) j++;
      out.push({ name: m[1], kind: j < lines.length && /^\s+(DB|DW|DS)\b/i.test(code(lines[j])) ? "private-data" : "private", file, line: i + 1 });
    }
    else if ((m = l.match(/^([A-Za-z_][\w]*)\s+EQU\b/i))) out.push({ name: m[1], kind: "equ", file, line: i + 1 });
    else if ((m = l.match(/^([A-Za-z_][\w]*):\s+(DB|DW|DS)\b/i))) out.push({ name: m[1], kind: "data", file, line: i + 1 });
    else if ((m = l.match(/^([A-Za-z_][\w]*):\s*$/))) {
      // A label on its own line names data when its next code line is DB,
      // DW or DS.
      let j = i + 1;
      while (j < lines.length && /^\s*(;.*)?$/.test(lines[j])) j++;
      out.push({ name: m[1], kind: j < lines.length && /^\s+(DB|DW|DS)\b/i.test(code(lines[j])) ? "data" : "code", file, line: i + 1 });
    }
  });
  return out;
}
const files = readdirSync(SRC).filter((f) => /\.(asm|inc)$/.test(f)).sort();
const text = Object.fromEntries(files.map((f) => [f, readFileSync(join(SRC, f), "latin1").split("\n")]));
const all = files.flatMap((f) => definitions(f, text[f]));
const spelling = new Map(all.filter((d) => !d.kind.startsWith("private")).map((d) => [d.name.toLowerCase(), d.name]));

const faults = [];
for (const f of list.swept) if (!text[f]) faults.push({ file: f, rule: "swept-file", detail: "no such source" });
for (const d of all.filter((d) => swept.has(d.file) && !published.has(d.name.toLowerCase()))) {
  const ok = d.kind === "private" ? PRIVATE.test(d.name) : d.kind === "private-data" ? PASCAL.test(d.name.slice(1)) : d.kind === "code" ? CAMEL.test(d.name) : d.kind === "data" ? PASCAL.test(d.name) : CAPS.test(d.name) || PASCAL.test(d.name);
  if (!ok) faults.push({ file: d.file, line: d.line, rule: `names-${d.kind}`, name: d.name });
}
for (const f of list.swept.filter((f) => text[f])) {
  text[f].forEach((raw, i) => {
    const l = code(raw).replace(/^[A-Za-z_.][\w]*:?/, "");
    for (const m of l.matchAll(/(?<![\w.$])[A-Za-z_][\w]*/g)) {
      const want = spelling.get(m[0].toLowerCase());
      if (want && want !== m[0] && !published.has(m[0].toLowerCase())) faults.push({ file: f, line: i + 1, rule: "names-reference", name: m[0], want });
    }
  });
}
console.log(JSON.stringify({ swept: list.swept.length, sources: files.length, faults }));
process.exit(faults.length ? 1 : 0);
