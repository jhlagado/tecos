#!/usr/bin/env node
// Gate H1: TAS.COM leaves Atom's output exactly as it was.
//
// Every corpus program is assembled by stock ATOM.COM and by TAS.COM on the
// same machine, with the same command lines: the default COM; BIN with SYM;
// HEX; and TAS's debug-on forms. Every output file must be byte for byte
// the same as ATOM's, the console output the same but for the command's
// name, and no work file may be left. The outputs are also compared with
// desktop Atom's, as at T0. Programs the TEC-OS machine cannot assemble run
// on the Triptych CP/M machine, which has a larger TPA. Rejected sources
// must give the same diagnostic and leave the same files.
//
//   node tools/h1.mjs [program ...]      writes evidence/t1/h1.json
//
// The debug files written are kept in evidence/t1/dbg/ with the card's
// copies of their sources, for T2.

import { mkdirSync, readFileSync, readdirSync, writeFileSync, existsSync } from "node:fs";
import { join, resolve } from "node:path";
import { createHash } from "node:crypto";
import { ROOT, card, boot, run, readFile, listFiles, volume } from "./tecos.mjs";
import { compareOutput } from "./desktop.mjs";
import { parseDbg } from "./dbg.mjs";

const OUT = resolve(ROOT, "evidence/t1");
mkdirSync(resolve(OUT, "dbg"), { recursive: true });
const ATOM = readFileSync(resolve(ROOT, "build/atom/ATOM.COM"));
const TAS = readFileSync(resolve(ROOT, "build/tas/TAS.COM"));
const MANIFEST = JSON.parse(readFileSync(resolve(ROOT, "corpus/manifest.json"), "utf8"));
const only = process.argv.slice(2);
const sha256 = (b) => createHash("sha256").update(b).digest("hex");

/** Files of a corpus program, by CP/M name. */
function sources(p) {
  if (p.name.startsWith("suite/")) return { [p.entry]: readFileSync(resolve(ROOT, "corpus/suite", p.entry)) };
  if (p.name.startsWith("rejected/")) return { [p.entry]: readFileSync(resolve(ROOT, "corpus/rejected", p.entry)) };
  const dir = resolve(ROOT, "corpus", p.name);
  return Object.fromEntries(readdirSync(dir).map((n) => [n.toUpperCase(), readFileSync(join(dir, n))]));
}

/** A machine that runs one command on a fresh disk and returns what it left. */
const tecos = {
  name: "TEC-OS",
  run(files, line) {
    const image = card(files);
    const m = boot(image);
    const r = run(m, line, { maxCycles: 20_000_000_000 });
    const v = volume(image, "A");
    const left = {};
    for (const e of v.list()) {
      const n = e.name ?? e;
      left[n] = Buffer.from(v.read(n, { text: false }));
    }
    return { output: r.output, seconds: r.seconds, cpuSeconds: r.cpuCycles / 4e6, files: left };
  },
};

let triptychMod;
const triptych = {
  name: "Triptych",
  async init() {
    triptychMod ??= await import("@jhlagado/triptych-headless");
  },
  run(files, line) {
    const { bootMachine, createDisk } = triptychMod;
    // Triptych's disk tool wants CR LF text, as CP/M keeps it.
    const list = Object.entries(files).map(([n, b]) => [n, /\.(ASM)$/i.test(n) ? crlf(b) : b]);
    const disk = createDisk(list);
    const m = bootMachine([disk.image()]);
    try {
      const t0 = m.tstates();
      const output = m.run(line);
      const after = m.disk(0);
      const left = {};
      for (const n of after.fileNames()) left[n] = Buffer.from(after.readFile(n));
      return { output, seconds: (m.tstates() - t0) / 4e6, files: left };
    } finally {
      m.close();
    }
  },
};

function crlf(bytes) {
  const t = Buffer.from(bytes).toString("latin1").replace(/\r?\n/g, "\r\n");
  return Buffer.from(t + "\x1a", "latin1");
}

/** The commands for a program: [label, ATOM's line or null, TAS's line, outputs]. */
function commands(p, stem) {
  if (p.rejected) {
    return [
      ["default", `${stem}`, `${stem}`, ["COM"], ["DBG"]],
      ["bin+sym", `${stem} ${stem}.BIN ${stem}.SYM`, `${stem} ${stem}.BIN ${stem}.SYM`, ["BIN", "SYM"], []],
    ];
  }
  if (p.outputs.COM) {
    return [
      ["default", `${stem}`, `${stem}`, ["COM"], ["DBG"]],
      ["bin+sym", `${stem} ${stem}.BIN ${stem}.SYM`, `${stem} ${stem}.BIN ${stem}.SYM`, ["BIN", "SYM"], []],
      ["hex", `${stem} ${stem}.HEX`, `${stem} ${stem}.HEX`, ["HEX"], []],
      ["bin+dbg", null, `${stem} ${stem}.BIN ${stem}.DBG`, ["BIN"], ["DBG"]],
    ];
  }
  return [
    ["hex+sym", `${stem} ${stem}.HEX ${stem}.SYM`, `${stem} ${stem}.HEX ${stem}.SYM`, ["HEX", "SYM"], []],
    ["hex+dbg", null, `${stem} ${stem}.HEX ${stem}.DBG`, ["HEX"], ["DBG"]],
  ];
}

const results = [];
let failures = 0;
const fail = (r, why) => {
  r.problems.push(why);
};

for (const p of MANIFEST.programs) {
  if (only.length && !only.includes(p.name)) continue;
  const big = !p.onMachine;
  if (big && !["atom", "tecos83"].includes(p.name)) continue; // edit and tecos run as edit83 and tecos83
  // tecos83 is rejected on TEC-OS for want of pending space: compare that too.
  const machines = p.name === "tecos83" ? [tecos, triptych] : [big ? triptych : tecos];
  for (const machine of machines) {
  if (machine.init) await machine.init();
  const files = sources(p);
  const stem = p.entry.replace(/\.ASM$/i, "").toUpperCase();
  const atomRuns = {};
  for (const [label, atomLine, tasLine, formats, debug] of commands(p, stem)) {
    const r = { program: p.name, machine: machine.name, label, command: tasLine, problems: [] };
    const tas = machine.run({ "TAS.COM": TAS, ...files }, `TAS ${tasLine}`);
    let atom;
    if (atomLine) {
      atom = machine.run({ "ATOM.COM": ATOM, ...files }, `ATOM ${atomLine}`);
      atomRuns[label] = atom;
    } else {
      atom = atomRuns[formats.includes("BIN") ? "bin+sym" : "hex+sym"] ?? atomRuns.default;
    }
    r.seconds = { atom: atom.seconds, tas: tas.seconds };
    // Console: the same text but for the command's name.
    if (atomLine) {
      const a = atom.output.replace(/\r/g, "").replace(/^ATOM /, "");
      const t = tas.output.replace(/\r/g, "").replace(/^TAS /, "");
      if (a !== t) fail(r, `console differs: ATOM ${JSON.stringify(a)} TAS ${JSON.stringify(t)}`);
    }
    r.rejected = /written/.test(atom.output) ? false : atom.output.replace(/\r/g, "").trim().split("\n").slice(1).join(" | ");
    for (const f of formats) {
      const name = `${stem}.${f}`;
      const a = atom.files[name];
      const t = tas.files[name];
      if (!a && !t) { if (!r.rejected) fail(r, `${name} written by neither`); continue; }
      if (!t || !a || !a.equals(t)) fail(r, `${name} differs from ATOM's (${a?.length} against ${t?.length})`);
      const c = t && p.outputs[f] ? compareOutput(f, t, p.outputs[f]) : null;
      if (c && !c.same) fail(r, `${name} differs from desktop Atom's`);
      if (t) r[f] = { bytes: t.length, sha256: sha256(t) };
    }
    const extra = Object.keys(tas.files).filter((n) => !(n in files) && n !== "TAS.COM" && !formats.some((f) => n === `${stem}.${f}`) && !debug.some((f) => n === `${stem}.${f}`));
    if (extra.length) fail(r, `TAS left ${extra.join(", ")}`);
    for (const f of debug) {
      const name = `${stem}.${f}`;
      const d = tas.files[name];
      if (r.rejected) { if (d) fail(r, `${name} written for a rejected build`); continue; }
      if (!d) { fail(r, `${name} not written`); continue; }
      if (label === "default" || label === "hex+dbg") writeFileSync(resolve(OUT, "dbg", `${p.name.replace("/", "-")}.DBG`), d);
      try {
        const parsed = parseDbg(d);
        r.dbg = { bytes: d.length, regions: parsed.regions.length, hints: parsed.hints.length, comments: parsed.comments.length, groups: parsed.groups.length, privates: parsed.groups.reduce((n, g) => n + g.records.length, 0), globals: parsed.globals.length, parts: parsed.parts.length };
        const key = p.name.replace("/", "-");
        if (label === "default" || label === "hex+dbg") {
          const srcs = {};
          for (const n of Object.keys(files)) if (/\.ASM$/i.test(n)) srcs[n] = (machine === tecos ? tas.files[n] : crlf(files[n])).toString("latin1");
          writeFileSync(resolve(OUT, "dbg", `${key}.sources.json`), JSON.stringify(srcs));
        }
      } catch (e) {
        fail(r, `${name} does not parse: ${e.message}`);
      }
    }
    if (r.problems.length) failures += 1;
    results.push(r);
    console.log(`${r.problems.length ? "FAIL" : "ok  "} ${machine.name} ${p.name} ${label}: ATOM ${atom.seconds.toFixed(2)} s, TAS ${tas.seconds.toFixed(2)} s${r.dbg ? `; DBG ${r.dbg.bytes} bytes, ${r.dbg.regions} regions, ${r.dbg.hints} hints, ${r.dbg.comments} comments, ${r.dbg.globals}+${r.dbg.privates} symbols` : ""}${r.rejected ? `; rejected: ${r.rejected}` : ""}${r.problems.length ? "\n     " + r.problems.join("\n     ") : ""}`);
  }
  }
}

const file = resolve(OUT, only.length ? `h1-${only.join("-").replace(/\//g, "_")}.json` : "h1.json");
writeFileSync(file, JSON.stringify({ what: "TAS.COM against stock ATOM.COM and desktop Atom on every corpus program", runs: results, failures }, null, 1) + "\n");
console.log(`${results.length} runs, ${failures} failing`);
process.exit(failures ? 1 : 0);
