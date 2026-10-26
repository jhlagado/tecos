#!/usr/bin/env node
// The prober: candidates run on fresh random cases outside the scored set,
// each checked against the second implementation (the host decoder for
// TDECODE, succ-spec for TSUCC). Every disagreement is listed for triage.
//
//   node tools/holes/probe.mjs decode|succ N file...

import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { assembleAt } from "../z80run.mjs";
import { HOLES, ORIGIN } from "./score.mjs";
import * as dec from "./decode-spec.mjs";

const PREFIXES = [[], [0xcb], [0xed], [0xdd], [0xfd], [0xdd, 0xcb], [0xfd, 0xcb]];

export function decodeCases(n, seed) {
  const next = dec.rng(seed);
  const out = [];
  for (let i = 0; i < n; i += 1) {
    const p = PREFIXES[next() % PREFIXES.length];
    const bytes = [...p, next(), next(), next(), next()].slice(0, 4);
    if (p.length === 2) [bytes[2], bytes[3]] = [next(), next()]; // DD CB d op
    const at = ((next() << 8) | next()) & 0xffff;
    out.push({ bytes, at });
  }
  return out;
}

export function succCases(n, seed) {
  const next = dec.rng(seed);
  const out = [];
  for (const c of decodeCases(n * 3, seed + 1)) {
    const read = (a) => c.bytes[(a - c.at) & 0xffff] ?? 0;
    if (!dec.expectedRecord(read, c.at)[0]) continue;
    const w = () => (next() << 8) | next();
    out.push({ ...c, regs: { sp: 0x8000 + 2 * next(), hl: w(), ix: w(), iy: w(), af: w(), bc: w(), de: w() }, top: w() });
    if (out.length === n) break;
  }
  return out;
}

/** Probe assembled candidate z: { cases, disagreements, first } over fresh cases. */
export function probe(holeName, z, cases, { firstFailure = false } = {}) {
  const hole = HOLES[holeName];
  const bad = [];
  let skipped = 0;
  let maxCycles = 0;
  for (const c of cases) {
    // A case's bytes must not overlap the candidate, nor the runner's
    // stack and HALT sentinel at FFC0h-FFF7h.
    if ((c.at + 4 > ORIGIN && c.at < ORIGIN + z.bytes.length) || (c.at + 4 > 0xffc0 && c.at < 0xfff8)) {
      skipped += 1;
      continue;
    }
    let r;
    try { r = hole.run(z, c); } catch (e) { r = { problems: [e.message], cycles: 0 }; }
    maxCycles = Math.max(maxCycles, r.cycles);
    if (r.problems.length) {
      bad.push({ bytes: Buffer.from(c.bytes).toString("hex"), at: c.at.toString(16), problems: r.problems });
      if (firstFailure) break;
    }
  }
  return { cases: cases.length - skipped, disagreements: bad.length, maxCycles, first: bad.slice(0, 5) };
}

if (process.argv[1] && process.argv[1].endsWith("probe.mjs")) {
  const [, , holeName, count, ...files] = process.argv;
  const n = Number(count);
  const cases = holeName === "decode" ? decodeCases(n, 4099) : succCases(n, 8191);
  for (const file of files) {
    const z = assembleAt({ "CAND.ASM": readFileSync(resolve(file)) }, "CAND.ASM", ORIGIN);
    console.log(JSON.stringify({ file, ...probe(holeName, z, cases) }));
  }
}
