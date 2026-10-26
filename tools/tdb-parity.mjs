#!/usr/bin/env node
// TDB's listing against the host rebuilder's, in listing mode, on the
// machine: every statement's address and text, and every label line, of
// each corpus program with a COM and a debug file. Comments are TDB's own
// and are counted, not compared. Writes evidence/t3/parity.json.
//
//   node tools/tdb-parity.mjs [program ...]

import { readFileSync, readdirSync, writeFileSync, existsSync, mkdirSync } from "node:fs";
import { join, resolve, basename } from "node:path";
import { ROOT, card, boot } from "./tecos.mjs";
import { desktopAtom } from "./desktop.mjs";
import { parseDbg } from "./dbg.mjs";
import { rebuild } from "./rebuild.mjs";

const MANIFEST = JSON.parse(readFileSync(resolve(ROOT, "corpus/manifest.json"), "utf8"));
const DBG = resolve(ROOT, "evidence/t1/dbg");
const TDB = readFileSync(resolve(ROOT, "build/tdb/TDB.COM"));
const only = process.argv.slice(2);

function sources(p) {
  if (p.name.startsWith("suite/")) return { [p.entry]: readFileSync(resolve(ROOT, "corpus/suite", p.entry)) };
  const dir = resolve(ROOT, "corpus", p.name);
  return Object.fromEntries(readdirSync(dir).map((n) => [n, readFileSync(join(dir, n))]));
}

/** TDB's lines: statements { address, text, comment }, labels and comment lines. */
function parse(text) {
  const out = [];
  for (const line of text.replace(/\r/g, "").split("\n")) {
    let m;
    if ((m = /^([0-9A-F]{4})    (.*)$/.exec(line))) out.push({ kind: "st", address: parseInt(m[1], 16), text: m[2] });
    else if ((m = /^([.A-Z0-9_]+):$/.exec(line))) out.push({ kind: "label", text: m[1] + ":" });
    else if (/^ {8};/.test(line)) out.push({ kind: "comment" });
  }
  return out;
}

export function parity(p) {
  const key = p.name.replace("/", "-");
  const dbgBytes = readFileSync(resolve(DBG, `${key}.DBG`));
  const dbg = parseDbg(dbgBytes);
  const desk = desktopAtom(sources(p), p.entry, ["OUT.COM"], { target: p.target, defines: p.defines });
  const com = desk.outputs["OUT.COM"];
  const image = { origin: 0x100, bytes: com };
  const want = rebuild(image, dbg, { mode: "listing" }).lines.filter((l) => l.kind !== "org");
  const name = basename(p.entry).replace(/\.asm$/i, "").toUpperCase().slice(0, 8);
  const files = { "TDB.COM": TDB, [`${name}.COM`]: com, [`${name}.DBG`]: dbgBytes };
  const srcPath = resolve(DBG, `${key}.sources.json`);
  // The sources go too when they fit drive A's 1 MB: Atom's do not, and
  // comments are not compared. (On drive B, TEC-OS does not see the card
  // tool's files of more than 16 KB.)
  const srcs = existsSync(srcPath) ? Object.entries(JSON.parse(readFileSync(srcPath, "utf8"))) : [];
  const srcBytes = srcs.reduce((a, [, t]) => a + t.length, 0);
  if (srcBytes < 700_000) for (const [n, t] of srcs) files[n.toUpperCase()] = Buffer.from(t + "\x1a", "latin1");
  const m = boot(card(files));
  const say = (l) => { m.mark = m.output.length; m.type(l + "\r"); return m.expect(/\r\n>$/, { maxCycles: 2_000_000_000 }); };
  // Atom's indexes and its largest private group need 5,240 bytes of arena.
  say(`TDB ${p.name === "atom" ? "/A1600 " : ""}${name}`);
  const end = 0x100 + com.length;
  let text = say("L $0100,255");
  const got = parse(text);
  for (;;) {
    const last = [...got].reverse().find((l) => l.kind === "st");
    if (!last || last.address >= end - 1) break;
    const more = parse(say("L ,255"));
    if (!more.some((l) => l.kind === "st")) break;
    got.push(...more);
    if (more.filter((l) => l.kind === "st").at(-1).address >= end - 1) break;
  }
  // Statements up to the image's end, and the labels among them.
  const tdb = [];
  for (const l of got) {
    if (l.kind === "st" && l.address >= end) break;
    tdb.push(l);
  }
  const rows = { program: p.name, statements: 0, same: 0, labels: 0, labelsSame: 0, comments: got.filter((l) => l.kind === "comment").length, differences: [] };
  const ws = want.filter((l) => l.kind !== "label");
  const ts = tdb.filter((l) => l.kind === "st");
  const byAddr = new Map(ts.map((l) => [l.address, l]));
  for (const w of ws) {
    rows.statements += 1;
    const t = byAddr.get(w.address);
    const ok = t && (t.text === w.text || t.text.startsWith(w.text + "  ;"));
    if (ok) rows.same += 1;
    else if (rows.differences.length < 40) rows.differences.push({ address: w.address.toString(16), want: w.text, got: t ? t.text : null });
  }
  const wl = want.filter((l) => l.kind === "label").map((l) => l.text);
  const tl = tdb.filter((l) => l.kind === "label").map((l) => l.text);
  rows.labels = wl.length;
  const pool = new Map();
  for (const x of tl) pool.set(x, (pool.get(x) ?? 0) + 1);
  for (const x of wl) if (pool.get(x)) { rows.labelsSame += 1; pool.set(x, pool.get(x) - 1); } else if (rows.differences.length < 60) rows.differences.push({ label: x, got: null });
  rows.extraLabels = [...pool].filter(([, n]) => n > 0).map(([x]) => x).slice(0, 20);
  return rows;
}

if (process.argv[1] && process.argv[1].endsWith("tdb-parity.mjs")) {
  const all = [];
  for (const p of MANIFEST.programs) {
    if (only.length && !only.includes(p.name)) continue;
    if (!p.outputs?.COM || p.name.startsWith("rejected/")) continue;
    if (!existsSync(resolve(DBG, `${p.name.replace("/", "-")}.DBG`))) continue;
    let r;
    try { r = parity(p); } catch (e) { r = { program: p.name, error: String(e.message).split("\n")[0] }; }
    all.push(r);
    console.log(`${r.error ? "ERR " : r.same === r.statements && r.labelsSame === r.labels ? "ok  " : "DIFF"} ${p.name}: ${r.error ?? `${r.same}/${r.statements} statements, ${r.labelsSame}/${r.labels} labels, ${r.comments} comment lines`}`);
  }
  mkdirSync(resolve(ROOT, "evidence/t3"), { recursive: true });
  if (!only.length) writeFileSync(resolve(ROOT, "evidence/t3/parity.json"), JSON.stringify(all, null, 1) + "\n");
  else console.log(JSON.stringify(all.map((r) => r.differences), null, 1).slice(0, 4000));
}
