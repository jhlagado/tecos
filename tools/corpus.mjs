#!/usr/bin/env node
// Pin the corpus: copy every program's sources from the pinned trees into
// corpus/<name>/, assemble each with desktop Atom at the pinned commit in
// every output format CP/M Atom writes, and record the files and outputs by
// SHA-256 in corpus/manifest.json. The debugger suite in corpus/suite/ is
// written by hand and is recorded here the same way.
//
//   node tools/corpus.mjs            write corpus/ and the manifest
//   node tools/corpus.mjs --check    rebuild the outputs and compare

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { desktopAtom } from "./desktop.mjs";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const PINS = JSON.parse(readFileSync(resolve(ROOT, "pins.json"), "utf8"));
const CORPUS = resolve(ROOT, "corpus");
const sha256 = (b) => createHash("sha256").update(b).digest("hex");
const home = (p) => p.replace(/^~/, homedir());
const check = process.argv.includes("--check");

// Formats CP/M Atom writes. A COM requires an origin of 0100h.
const FORMATS = ["COM", "BIN", "HEX", "SYM"];

const TECOS_TESTS = ["copy", "flip", "insdel", "keys", "natcall", "poll", "probe", "punrdr", "region", "term", "vidmode"];

/** The programs, with where their files come from. */
function programs() {
  const list = [
    {
      name: "atom",
      what: "Atom's own source, the cpm22 build (69 parts)",
      from: { pin: "atom", tree: "build/atom-pinned", dir: "src/z80", files: "*.asm", census: "build/atom/census.json" },
      entry: "cpm22.asm",
      target: "cpm22",
      formats: FORMATS,
      onMachine: false,
      why: "2,038 symbols against Atom's 1,422 at TEC-OS's BDOS",
    },
    {
      name: "edit",
      what: "Edit's source (17 parts)",
      from: { pin: "edit", tree: "build/edit-pinned", dir: "src", files: "*.asm" },
      entry: "editor.asm",
      formats: FORMATS,
      onMachine: false,
      why: "its part names (editor-buffer.asm and the rest) are not CP/M file names",
    },
    {
      name: "tecos",
      what: "the TEC-OS ROM, debug80 profile, with the generated parts and the host definitions its build passes",
      from: { pin: "tecos", tree: "build/tec-os", dir: "src", files: "**/*.asm" },
      entry: "rom.asm",
      defines: { TMS32: 0, TMS80: 1 },
      formats: ["HEX", "SYM"],
      onMachine: false,
      why: "host definitions on the command line, parts in a subfolder, and a ROM origin",
    },
    {
      name: "atomdemo",
      what: "cpm-recipes ATOMDEMO.ASM",
      from: { pin: "cpmRecipes", git: true, dir: "assets", files: "ATOMDEMO.ASM" },
      entry: "ATOMDEMO.ASM",
      formats: FORMATS,
      onMachine: true,
    },
    {
      name: "example",
      what: "cpm-recipes EXAMPLE.ASM",
      from: { pin: "cpmRecipes", git: true, dir: "assets", files: "EXAMPLE.ASM" },
      entry: "EXAMPLE.ASM",
      formats: FORMATS,
      onMachine: true,
    },
    {
      name: "hello",
      what: "Atom's CP/M example",
      from: { pin: "atom", tree: "build/atom-pinned", dir: "examples/cpm", files: "hello.asm" },
      entry: "HELLO.ASM",
      rename: { "hello.asm": "HELLO.ASM" },
      formats: FORMATS,
      onMachine: true,
    },
  ];
  for (const t of TECOS_TESTS) {
    const upper = `${t.toUpperCase()}.ASM`;
    list.push({
      name: t,
      what: `TEC-OS test program ${t}.asm`,
      from: { pin: "tecos", tree: "build/tec-os", dir: "test/programs", files: `${t}.asm` },
      entry: upper,
      rename: { [`${t}.asm`]: upper },
      formats: FORMATS,
      onMachine: true,
    });
  }
  // Derived programs: the same sources with CP/M part names, so that Atom on
  // the machine can read them. Their outputs must equal their parents'.
  list.push({
    name: "edit83",
    what: "Edit's source with each part renamed to a CP/M name (editor-buffer.asm to BUFFER.ASM)",
    from: { pin: "edit", tree: "build/edit-pinned", dir: "src", files: "*.asm" },
    derive: { parent: "edit", root: "editor.asm", rename: (n) => n === "editor.asm" ? "EDITOR.ASM" : `${n.replace(/^editor-/, "").replace(/\.asm$/, "").slice(0, 8).toUpperCase()}.ASM` },
    entry: "EDITOR.ASM",
    formats: FORMATS,
    onMachine: true,
  });
  list.push({
    name: "tecos83",
    what: "the TEC-OS ROM source flattened to CP/M part names, with the host definitions as %DEFINE lines in its root",
    from: { pin: "tecos", tree: "build/tec-os", dir: "src", files: "**/*.asm" },
    derive: {
      parent: "tecos",
      root: "rom.asm",
      prefix: "%DEFINE TMS32 0\n%DEFINE TMS80 1\n",
      rename: (n) => (n === "rom.asm" ? "TECOS.ASM" : n.split("/").pop().toUpperCase()),
    },
    entry: "TECOS.ASM",
    formats: ["HEX", "SYM"],
    onMachine: false,
    why: "Atom on the machine stops with BDOS.ASM:1822:9: out of memory: too many forward references (344 at TEC-OS's BDOS); kept as a rejected source whose diagnostic H1 compares",
    rejectedOnMachine: "BDOS.ASM:1822:9: out of memory: too many forward references",
  });
  // Rejected sources: each must fail with the same diagnostic everywhere.
  for (const f of readdirSync(resolve(CORPUS, "rejected")).filter((n) => /\.ASM$/.test(n)).sort()) {
    list.push({
      name: `rejected/${f.replace(/\.ASM$/, "")}`,
      what: `a rejected source: ${readFileSync(resolve(CORPUS, "rejected", f), "latin1").split("\n")[0].replace(/^; /, "")}`,
      from: { pin: "thorium", local: true, dir: "corpus/rejected", files: f },
      entry: f,
      formats: ["COM"],
      onMachine: true,
      rejected: true,
    });
  }
  const suite = JSON.parse(readFileSync(resolve(CORPUS, "suite/suite.json"), "utf8"));
  for (const c of suite.programs) {
    list.push({
      name: `suite/${c.name}`,
      what: `debugger suite: ${c.class}`,
      from: { pin: "thorium", local: true, dir: "corpus/suite", files: `${c.name}.ASM` },
      entry: `${c.name}.ASM`,
      formats: FORMATS,
      onMachine: true,
    });
  }
  return list;
}

function walk(dir, deep) {
  const out = [];
  for (const e of readdirSync(dir)) {
    const p = join(dir, e);
    if (statSync(p).isDirectory()) {
      if (deep) out.push(...walk(p, deep).map((q) => join(e, q)));
    } else out.push(e);
  }
  return out;
}

function sources(p) {
  const f = p.from;
  if (f.git) {
    const repo = home(PINS[f.pin].repository);
    const bytes = execFileSync("git", ["-C", repo, "show", `${PINS[f.pin].commit}:${f.dir}/${f.files}`], { maxBuffer: 1 << 26 });
    return { [f.files]: bytes };
  }
  const base = resolve(ROOT, f.tree, f.dir);
  let names = f.files.includes("*")
    ? walk(base, f.files.startsWith("**")).filter((n) => /\.asm$/i.test(n))
    : [f.files];
  if (f.census) {
    // Only the parts the build reads, as the pinned listing names them.
    const parts = new Set(JSON.parse(readFileSync(resolve(ROOT, f.census), "utf8")).files.map((x) => x.file.split("/").pop()));
    names = names.filter((n) => parts.has(n));
  }
  return Object.fromEntries(names.sort().map((n) => [n, readFileSync(join(base, n))]));
}

/** Rename every part and rewrite the %INCLUDE lines that name them. */
function derive(d, raw) {
  const names = new Map(Object.keys(raw).map((n) => [n, d.rename(n)]));
  if (new Set(names.values()).size !== names.size) throw new Error("derived part names collide");
  const out = {};
  for (const [n, b] of Object.entries(raw)) {
    let text = b.toString("latin1").replace(/(%INCLUDE\s+")([^"]+)(")/gi, (all, a, name, z) => {
      if (!names.has(name)) throw new Error(`${n}: include of ${name} not in the program`);
      return a + names.get(name) + z;
    });
    if (n === d.root && d.prefix) text = d.prefix + text;
    out[names.get(n)] = Buffer.from(text, "latin1");
  }
  return out;
}

function outputsOf(p, files) {
  const names = p.formats.map((f) => `OUT.${f}`);
  const r = desktopAtom(files, p.entry, names, { target: p.target, defines: p.defines });
  if (p.rejected) {
    if (r.ok) throw new Error(`${p.name}: desktop Atom accepted a rejected source`);
    p.diagnostic = r.stderr.trim();
    return {};
  }
  if (!r.ok) throw new Error(`${p.name}: desktop Atom failed: ${r.stderr}`);
  return Object.fromEntries(p.formats.map((f) => [f, r.outputs[`OUT.${f}`]]));
}

const manifest = { format: "thorium-corpus-v1", assembler: { pin: "atom", commit: PINS.atom.commit }, programs: [] };
const previous = check ? JSON.parse(readFileSync(resolve(CORPUS, "manifest.json"), "utf8")) : null;
let failures = 0;

for (const p of programs()) {
  const dir = resolve(CORPUS, p.name);
  let files;
  if (p.from.local) {
    files = { [p.from.files]: readFileSync(resolve(ROOT, p.from.dir, p.from.files)) };
  } else if (check) {
    files = Object.fromEntries(walk(dir, true).map((n) => [n, readFileSync(join(dir, n))]));
  } else {
    const raw = sources(p);
    files = p.derive ? derive(p.derive, raw) : Object.fromEntries(Object.entries(raw).map(([n, b]) => [p.rename?.[n] ?? n, b]));
    rmSync(dir, { recursive: true, force: true });
    for (const [n, b] of Object.entries(files)) {
      mkdirSync(dirname(join(dir, n)), { recursive: true });
      writeFileSync(join(dir, n), b);
    }
  }
  const outs = outputsOf(p, files);
  const entry = {
    name: p.name,
    what: p.what,
    origin: p.from.local
      ? { path: `${p.from.dir}/${p.from.files}`, written: "for Thorium" }
      : { pin: p.from.pin, commit: PINS[p.from.pin].commit, path: `${p.from.dir}/${p.from.files}` },
    entry: p.entry,
    ...(p.target ? { target: p.target } : {}),
    ...(p.defines ? { defines: p.defines } : {}),
    onMachine: p.onMachine,
    ...(p.why ? { desktopOnly: p.why } : {}),
    ...(p.rejectedOnMachine ? { rejectedOnMachine: p.rejectedOnMachine } : {}),
    ...(p.rejected ? { rejected: true, diagnostic: p.diagnostic } : {}),
    sourceBytes: Object.values(files).reduce((n, b) => n + b.length, 0),
    files: Object.fromEntries(Object.entries(files).map(([n, b]) => [n, sha256(b)])),
    outputs: Object.fromEntries(Object.entries(outs).map(([f, b]) => [f, { bytes: b.length, sha256: sha256(b) }])),
  };
  if (p.derive) {
    const parent = manifest.programs.find((q) => q.name === p.derive.parent);
    for (const [f, o] of Object.entries(entry.outputs)) {
      if (parent.outputs[f].sha256 !== o.sha256) throw new Error(`${p.name}: ${f} differs from ${p.derive.parent}'s`);
    }
    entry.sameAs = p.derive.parent;
  }
  if (check) {
    const was = previous.programs.find((q) => q.name === p.name);
    const canon = (o) => JSON.stringify(Object.entries(o ?? {}).sort(([a], [b]) => (a < b ? -1 : 1)));
    const same = canon(was?.outputs) === canon(entry.outputs) && canon(was?.files) === canon(entry.files);
    if (!same) failures += 1;
    console.log(`${p.name}: ${same ? "as pinned" : "DIFFERS"}`);
  } else {
    console.log(`${p.name}: ${Object.keys(files).length} files, ${entry.sourceBytes} bytes; ${Object.entries(entry.outputs).map(([f, o]) => `${f} ${o.bytes}`).join(", ")}`);
  }
  manifest.programs.push(entry);
}

if (check) {
  if (failures) {
    console.error(`${failures} programs differ from the manifest`);
    process.exit(1);
  }
} else {
  writeFileSync(resolve(CORPUS, "manifest.json"), JSON.stringify(manifest, null, 1) + "\n");
}
