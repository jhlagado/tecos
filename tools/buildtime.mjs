#!/usr/bin/env node
// Debug-on build time with TAS as landed (the writer with T2's alias scan):
// TAS NAME, which writes NAME.COM and NAME.DBG, on the TEC-OS machine for
// every program that builds there, profiled so that the alias scan in
// dbgLabel and the writer's other code are timed apart. Stock ATOM's time
// for the same command is H1's. Writes evidence/t3/buildtime.json.

import { readFileSync, readdirSync, writeFileSync, mkdirSync } from "node:fs";
import { join, resolve } from "node:path";
import { ROOT, card, boot, run, profile } from "./tecos.mjs";

const MANIFEST = JSON.parse(readFileSync(resolve(ROOT, "corpus/manifest.json"), "utf8"));
const TAS = readFileSync(resolve(ROOT, "build/tas/TAS.COM"));
const H1 = JSON.parse(readFileSync(resolve(ROOT, "evidence/t1/h1.json"), "utf8")).runs;
const only = process.argv.slice(2);
const crlf = (b) => Buffer.from(Buffer.from(b).toString("latin1").replace(/\r?\n/g, "\r\n") + "\x1a", "latin1");

// Spans from TAS's listing: the scan, from LD IY,(syBase) to .label, and
// the whole of cpmdbg.asm.
const lst = readFileSync(resolve(ROOT, "build/tas/tas.lst"), "latin1").split("\n");
const addr = (re) => parseInt(lst.find((l) => re.test(l)).slice(0, 4), 16);
const scanStart = addr(/^[0-9A-F]{4}  .*cpmdbg\.asm:427\s/);
const scanEnd = addr(/^[0-9A-F]{4}  .*cpmdbg\.asm:451\s/);
const dbgLines = lst.filter((l) => /^[0-9A-F]{4}  [0-9A-F]/.test(l) && l.includes("cpmdbg.asm:"));
const wStart = Math.min(...dbgLines.map((l) => parseInt(l.slice(0, 4), 16)));
const wEnd = Math.max(...dbgLines.map((l) => parseInt(l.slice(0, 4), 16) + l.slice(6, 31).trim().split(/\s+/).length));

const rows = [];
for (const p of MANIFEST.programs) {
  if (only.length && !only.includes(p.name)) continue;
  if (!p.onMachine || p.name.startsWith("rejected/") || !p.outputs?.COM) continue;
  const dir = p.name.startsWith("suite/") ? resolve(ROOT, "corpus/suite") : resolve(ROOT, "corpus", p.name);
  const names = p.name.startsWith("suite/") ? [p.entry] : readdirSync(dir);
  const files = { "TAS.COM": TAS };
  for (const n of names) files[n.toUpperCase()] = /\.ASM$/i.test(n) ? crlf(readFileSync(join(dir, n))) : readFileSync(join(dir, n));
  const stem = p.entry.replace(/\.ASM$/i, "").toUpperCase();
  const m = boot(card(files));
  const read = profile(m, [{ name: "alias scan", start: scanStart, end: scanEnd }, { name: "writer", start: wStart, end: scanStart }, { name: "writer", start: scanEnd, end: wEnd }]);
  const r = run(m, `TAS ${stem}`);
  const prof = read();
  const sum = (name) => prof.filter((x) => x.name === name).reduce((a, x) => a + x.total, 0);
  const scan = sum("alias scan") / 4e6;
  const writer = sum("writer") / 4e6;
  const h1 = H1.find((x) => x.program === p.name && x.label === "default" && x.machine !== "Triptych");
  const row = { program: p.name, tasSeconds: r.seconds, atomSeconds: h1?.seconds.atom ?? null, aliasScanSeconds: +scan.toFixed(3), aliasScanShare: +(scan / r.seconds).toFixed(4), writerSeconds: +writer.toFixed(3) };
  rows.push(row);
  console.log(`${p.name}: TAS ${r.seconds} s, ATOM ${row.atomSeconds} s, alias scan ${row.aliasScanSeconds} s (${(row.aliasScanShare * 100).toFixed(2)}%), writer ${row.writerSeconds} s`);
}
mkdirSync(resolve(ROOT, "evidence/t3"), { recursive: true });
const tot = (k) => rows.reduce((a, r) => a + (r[k] ?? 0), 0);
const summary = { tasSeconds: +tot("tasSeconds").toFixed(1), atomSeconds: +tot("atomSeconds").toFixed(1), aliasScanSeconds: +tot("aliasScanSeconds").toFixed(2) };
if (!only.length) writeFileSync(resolve(ROOT, "evidence/t3/buildtime.json"), JSON.stringify({ what: "TAS NAME (COM and DBG) on the TEC-OS machine, the alias scan and the writer timed apart by PC; ATOM's time from H1", spans: { scanStart: scanStart.toString(16), scanEnd: scanEnd.toString(16), writer: [wStart.toString(16), wEnd.toString(16)] }, rows, summary }, null, 1) + "\n");
console.log(JSON.stringify(summary));
