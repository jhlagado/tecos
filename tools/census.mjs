#!/usr/bin/env node
// Per-file census of an Atom listing: for every source file, the bytes it
// emits, the bytes it reserves with DS, and the address spans it occupies.
// Also the listing's routine table (global labels with their sizes), which the
// profiler uses to charge T-states to routines.
//
//   node tools/census.mjs LISTING.lst [OUT.json]

import { readFileSync, writeFileSync } from "node:fs";

const ADDRESSED = /^([0-9A-F]{4})  (.{0,23})/;
const SOURCE = /(\S+\.(?:asm|inc|z80|s)):(\d+)/i;

/** Parse an Atom .lst into { files, routines, symbols }. */
export function census(text) {
  const lines = text.split(/\r?\n/);
  const files = new Map();
  let file = null;
  let section = "source";
  const routines = [];
  const symbols = [];
  const touch = (name) => {
    if (!files.has(name)) files.set(name, { file: name, lines: 0, bytes: 0, reserved: 0, spans: [] });
    return files.get(name);
  };
  const extend = (f, start, length) => {
    if (length === 0) return;
    const last = f.spans[f.spans.length - 1];
    if (last && last[1] === start) last[1] = start + length;
    else f.spans.push([start, start + length]);
  };
  for (const line of lines) {
    if (line === "Symbols:") { section = "symbols"; continue; }
    if (line === "Routine sizes:") { section = "routines"; continue; }
    if (/^(Relative jumps|JP instructions)/.test(line)) { section = "report"; continue; }
    if (section === "symbols") {
      const m = /^(\S+)\s+(=?)([0-9A-F]{4})\s+(\S+):(\d+)/.exec(line);
      if (m) symbols.push({ name: m[1], value: parseInt(m[3], 16), equate: m[2] === "=", file: m[4], line: +m[5] });
      continue;
    }
    if (section === "routines") {
      const m = /^(\S+)\s+([0-9A-F]{4})\s+(\d+) bytes/.exec(line);
      if (m) routines.push({ name: m[1], start: parseInt(m[2], 16), bytes: +m[3] });
      continue;
    }
    if (section !== "source") continue;
    const s = SOURCE.exec(line.slice(6));
    if (s) {
      file = s[1];
      touch(file).lines += 1;
    }
    const a = ADDRESSED.exec(line);
    if (!a || !file) continue;
    const address = parseInt(a[1], 16);
    const col = a[2];
    const reserved = /<(\d+) reserved>/.exec(col);
    const f = touch(file);
    if (reserved) {
      f.reserved += +reserved[1];
      extend(f, address, +reserved[1]);
    } else {
      const n = (col.match(/\b[0-9A-F]{2}\b/g) ?? []).length;
      f.bytes += n;
      extend(f, address, n);
    }
  }
  return { files: [...files.values()], routines, symbols };
}

// Labels that mark the edges of an area rather than name a routine.
const MARKER = /(Beg|End|RamLo|RamHi|RuleHi|RuleLo|TabBeg|TabEnd|RomBeg|RomEnd|Lo|Hi)$/;

/** Routine spans for the profiler: each routine ends where the next begins.
 *  Of several labels at one address, the first that is not an area marker
 *  names the routine. */
export function routineSpans(routines, end) {
  const sorted = [...routines].sort((a, b) => a.start - b.start);
  const spans = [];
  for (const r of sorted) {
    const last = spans[spans.length - 1];
    if (last && last.start === r.start) {
      if (MARKER.test(last.name) && !MARKER.test(r.name)) last.name = r.name;
      last.end = Math.max(last.end, r.start + r.bytes);
      continue;
    }
    spans.push({ name: r.name, start: r.start, end: r.start + r.bytes });
  }
  for (let i = 0; i < spans.length; i += 1) {
    const next = spans[i + 1]?.start ?? end;
    spans[i].end = Math.max(spans[i].end, Math.min(next, end));
    if (i + 1 < spans.length) spans[i].end = Math.min(spans[i].end, next);
  }
  return spans;
}

if (process.argv[1] && import.meta.url.endsWith(process.argv[1].split("/").pop())) {
  const [, , input, output] = process.argv;
  const c = census(readFileSync(input, "latin1"));
  const summary = {
    listing: input,
    files: c.files.map((f) => ({ ...f, emitted: f.bytes })),
    totalBytes: c.files.reduce((n, f) => n + f.bytes, 0),
    totalReserved: c.files.reduce((n, f) => n + f.reserved, 0),
    routines: c.routines.length,
    symbols: c.symbols.length,
  };
  const json = JSON.stringify(summary, null, 1) + "\n";
  if (output) writeFileSync(output, json);
  else process.stdout.write(json);
}
