#!/usr/bin/env node
// Bytes TAS.COM adds to ATOM.COM, by source file and by writer routine, from
// the two listings.
import { readFileSync } from "node:fs";
import { census, routineSpans } from "./census.mjs";
const t = census(readFileSync("build/tas/tas.lst", "latin1"));
const a = census(readFileSync("build/atom/atom.lst", "latin1"));
const base = (f) => f.split("/").pop();
const am = new Map(a.files.map((f) => [base(f.file), f.bytes + f.reserved]));
let total = 0;
const files = [];
for (const f of t.files) {
  const d = f.bytes + f.reserved - (am.get(base(f.file)) ?? 0);
  if (d) { total += d; files.push(`${base(f.file)} ${d}`); }
}
console.log(files.join(", "), "| total", total);
const end = Math.max(...t.files.flatMap((f) => f.spans.map((s) => s[1])));
const spans = routineSpans(t.routines, end).filter((r) => /^dbg/.test(r.name));
console.log(spans.map((r) => [r.name, r.end - r.start]).sort((x, y) => y[1] - x[1]).map(([n, b]) => `${n} ${b}`).join(", "));
