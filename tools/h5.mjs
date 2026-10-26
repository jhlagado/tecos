#!/usr/bin/env node
// H5: the time of a 20-line listing, L addr,20, from its CR to the prompt,
// on the Debug80 TEC-1G at 4 MHz, with the hints and comments read from the
// card. For each console (PICO9918, GLCD, serial) and three programs:
// edit83 with its symbols resident (a 2000h arena), edit83 and Atom paged
// (the default arena). Three places in each program, first listings there,
// so nothing is in the cache. Also TDB's load time, CR to the first prompt.
// Atom's indexes need more than the default arena: it runs with /A1600.
// Writes evidence/t3/h5.json.

import { readFileSync, readdirSync, writeFileSync, mkdirSync } from "node:fs";
import { join, resolve } from "node:path";
import { ROOT, card, boot, figures } from "./tecos.mjs";
import { desktopAtom } from "./desktop.mjs";
import { parseDbg } from "./dbg.mjs";

const MANIFEST = JSON.parse(readFileSync(resolve(ROOT, "corpus/manifest.json"), "utf8"));
const DBG = resolve(ROOT, "evidence/t1/dbg");
const TDB = readFileSync(resolve(ROOT, "build/tdb/TDB.COM"));
const only = process.argv.slice(2);

function program(name, as) {
  const p = MANIFEST.programs.find((x) => x.name === name);
  const dir = resolve(ROOT, "corpus", p.name);
  const src = Object.fromEntries(readdirSync(dir).map((n) => [n, readFileSync(join(dir, n))]));
  const d = desktopAtom(src, p.entry, ["OUT.COM"], { target: p.target, defines: p.defines });
  const dbgBytes = readFileSync(resolve(DBG, `${name}.DBG`));
  const dbg = parseDbg(dbgBytes);
  const files = { "TDB.COM": TDB, [`${as}.COM`]: d.outputs["OUT.COM"], [`${as}.DBG`]: dbgBytes };
  // Three places: the global labels nearest a quarter, half and three
  // quarters of the way through the image.
  const end = 0x100 + d.outputs["OUT.COM"].length;
  const labels = dbg.globals.filter((g) => g.label && g.value >= 0x100 && g.value < end).sort((a, b) => a.value - b.value);
  const at = [0.25, 0.5, 0.75].map((f) => labels[Math.floor(f * (labels.length - 1))].value);
  // The source parts: all of them when they fit drive A, else those whose
  // comments fall in the listings (Atom's 69 parts are 1 MB; on drive B,
  // TEC-OS does not see the card tool's files of more than 16 KB).
  const srcs = Object.entries(JSON.parse(readFileSync(resolve(DBG, `${name}.sources.json`), "utf8")));
  const total = srcs.reduce((a, [, t]) => a + t.length, 0);
  const near = new Set(dbg.comments.filter((cm) => at.some((a) => cm.address >= a && cm.address < a + 256)).map((cm) => cm.part));
  srcs.forEach(([n, t], i) => {
    const part = dbg.parts.findIndex((q) => q.file.toUpperCase() === n.toUpperCase());
    if (total < 700_000 || near.has(part)) files[n.toUpperCase()] = Buffer.from(t + "\x1a", "latin1");
  });
  return { files, at, globals: dbg.globals.length, comments: dbg.comments.length };
}

const CASES = [
  { label: "edit83, resident", name: "edit83", as: "EDIT83", option: "/A2000 " },
  { label: "edit83, paged", name: "edit83", as: "EDIT83", option: "" },
  { label: "Atom, paged", name: "atom", as: "ATOM", option: "/A1600 " },
];

const rows = [];
for (const con of ["tms", "glcd", "serial"]) {
  if (only.length && !only.includes(con)) continue;
  for (const c of CASES) {
    const p = program(c.name, c.as);
    const m = boot(card(p.files), { console: con });
    const timed = (line) => {
      m.type(line);
      m.counters.reset();
      m.mark = m.output.length;
      m.type("\r");
      const text = m.expect(/\r\n>$/, { maxCycles: 4_000_000_000 });
      return { ...figures(m), characters: text.length, text };
    };
    const load = timed(`TDB ${c.option}${c.as}`);
    const resident = /PC=/.test(load.text) && !/DBG not used|arena full/.test(load.text);
    const lists = p.at.map((a) => {
      const r = timed(`L $${a.toString(16).toUpperCase()},20`);
      return { at: a.toString(16), seconds: r.seconds, cycles: r.cycles, cpuCycles: r.cpuCycles, diskCycles: r.diskCycles, osCycles: r.osCycles, blockReads: r.blockReads, characters: r.characters, comments: (r.text.match(/;/g) ?? []).length };
    });
    const worst = Math.max(...lists.map((l) => l.seconds));
    const row = { console: con, case: c.label, globals: p.globals, loadSeconds: load.seconds, loadBlockReads: load.blockReads, loaded: resident, listings: lists, worstSeconds: worst };
    rows.push(row);
    console.log(`${con} ${c.label}: load ${load.seconds} s; 20 lines ${lists.map((l) => l.seconds).join(", ")} s (worst ${worst})`);
  }
}
mkdirSync(resolve(ROOT, "evidence/t3"), { recursive: true });
if (!only.length) writeFileSync(resolve(ROOT, "evidence/t3/h5.json"), JSON.stringify({ what: "L addr,20 from CR to prompt, first listing at each place; TDB load from CR to the first prompt, its seven stop lines included", rows }, null, 1) + "\n");
