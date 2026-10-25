#!/usr/bin/env node
// Gate H2's size clause and the measures reported beside it, from every
// debug file in evidence/t1/dbg: the resident part (symbols and regions)
// against 9 bytes a symbol and 3 a region, and hint and comment bytes
// against the image's bytes. Writes evidence/t2/h2-sizes.json.

import { readFileSync, readdirSync, writeFileSync, mkdirSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT } from "./tecos.mjs";
import { parseDbg } from "./dbg.mjs";

const DIR = resolve(ROOT, "evidence/t1/dbg");
const rows = [];
for (const f of readdirSync(DIR).filter((n) => n.endsWith(".DBG")).sort()) {
  const bytes = readFileSync(resolve(DIR, f));
  const d = parseDbg(bytes);
  const symbols = d.globals.length + d.groups.reduce((n, g) => n + g.records.length, 0);
  const regions = d.regions.length;
  const resident = 8 * d.globals.length + d.sizes.group + d.sizes.region;
  const limit = 9 * symbols + 3 * regions;
  const imageBytes = d.header.end - d.header.origin;
  rows.push({
    program: f.replace(/\.DBG$/, ""),
    file: bytes.length,
    symbols,
    regions,
    resident,
    limit,
    perSymbol: symbols ? +((8 * d.globals.length + d.sizes.group) / symbols).toFixed(3) : 0,
    perRegion: regions ? +(d.sizes.region / regions).toFixed(3) : 0,
    within: resident <= limit,
    hints: d.hints.length,
    hintBytes: d.sizes.hint,
    comments: d.comments.length,
    commentBytes: d.sizes.comment,
    imageBytes,
    hintsPerImageByte: +(d.sizes.hint / imageBytes).toFixed(3),
  });
}
const sum = (k) => rows.reduce((n, r) => n + r[k], 0);
const total = { symbols: sum("symbols"), regions: sum("regions"), resident: sum("resident"), limit: sum("limit"), hintBytes: sum("hintBytes"), commentBytes: sum("commentBytes"), imageBytes: sum("imageBytes"), files: sum("file") };
mkdirSync(resolve(ROOT, "evidence/t2"), { recursive: true });
writeFileSync(resolve(ROOT, "evidence/t2/h2-sizes.json"), JSON.stringify({ what: "H2's size clause: resident bytes (globals, private groups, regions) against 9 a symbol and 3 a region; hint and comment bytes against image bytes", rows, total, allWithin: rows.every((r) => r.within) }, null, 1) + "\n");
for (const r of rows) console.log(`${r.within ? "ok  " : "OVER"} ${r.program}: ${r.resident} resident of ${r.limit} (${r.perSymbol} a symbol, ${r.perRegion} a region); hints ${r.hintBytes} bytes for ${r.imageBytes} image bytes (${r.hintsPerImageByte})`);
console.log(JSON.stringify(total));
