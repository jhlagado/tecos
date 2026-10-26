#!/usr/bin/env node
// Mutation score of a hole's cases (M8). Each mutant changes one thing in a
// Z80 body: an instruction's operation for its pair (ADD and SUB, INC and
// DEC, ...), a condition for its opposite (a branch inverted), a register
// operand for its neighbour, or a constant, in an instruction or a data
// item, moved by one. A mutant that does not assemble is stillborn and not
// counted. Every other runs through the scored cases until one fails; a
// survivor is then run on 20,000 of the prober's fresh cases, and survives
// as a candidate equivalent only if those pass too.
//
//   node tools/holes/mutate.mjs decode|succ|reloc FILE [OUT.json]

import { readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { assembleAt } from "../z80run.mjs";
import { score, ORIGIN } from "./score.mjs";
import { probe, decodeCases, succCases } from "./probe.mjs";

const OPS = {
  ADD: "SUB", SUB: "ADD", ADC: "SBC", SBC: "ADC", AND: "OR", OR: "XOR", XOR: "AND",
  INC: "DEC", DEC: "INC", RLCA: "RRCA", RRCA: "RLCA", RLA: "RRA", RRA: "RLA",
  RLC: "RRC", RRC: "RLC", RL: "RR", RR: "RL", SLA: "SRL", SRL: "SLA", SRA: "SRL", SLL: "SLA",
  CPL: "NEG", SCF: "CCF", CCF: "SCF", LDI: "LDD", LDD: "LDI", LDIR: "LDDR", LDDR: "LDIR",
  BIT: "BIT", SET: "RES", RES: "SET", EX: "EX", PUSH: "PUSH", POP: "POP",
};
const CC = { Z: "NZ", NZ: "Z", C: "NC", NC: "C", PO: "PE", PE: "PO", P: "M", M: "P" };
const REG = { A: "B", B: "C", C: "B", D: "E", E: "D", H: "L", L: "H", BC: "DE", DE: "BC", HL: "DE", IX: "IY", IY: "IX" };
const BRANCH = new Set(["JR", "JP", "CALL", "RET"]);

/** Every one-change variant of the source: { line, what, text }. */
export function mutants(source) {
  const lines = source.split("\n");
  const out = [];
  lines.forEach((line, i) => {
    const semi = line.indexOf(";");
    const code = semi < 0 ? line : line.slice(0, semi);
    const rest = semi < 0 ? "" : line.slice(semi);
    const m = /^(\s*(?:[.\w]+:)?\s*)([A-Za-z]+)(\s+)?(.*?)(\s*)$/.exec(code);
    if (!m || !m[2]) return;
    const [, lead, mnRaw, gap = "", ops, trail] = m;
    const mn = mnRaw.toUpperCase();
    if (/EQU|ORG|INCLUDE/i.test(mn) || /\bEQU\b/i.test(code)) return;
    const put = (what, newCode) => {
      const copy = lines.slice();
      copy[i] = newCode + rest;
      out.push({ line: i + 1, what, text: copy.join("\n") });
    };
    // The operation.
    if (OPS[mn] && OPS[mn] !== mn) put(`${mn} to ${OPS[mn]}`, lead + OPS[mn] + gap + ops + trail);
    const parts = ops ? ops.split(",") : [];
    // A branch's condition.
    if (BRANCH.has(mn) && parts.length && CC[parts[0].trim().toUpperCase()] && !(mn === "JP" && /\(/.test(parts[0]))) {
      const c = parts[0].trim().toUpperCase();
      put(`${mn} ${c} to ${CC[c]}`, lead + mnRaw + gap + [parts[0].replace(new RegExp(c, "i"), CC[c]), ...parts.slice(1)].join(",") + trail);
    }
    // A register operand.
    if (!BRANCH.has(mn) && mn !== "DB" && mn !== "DW" && mn !== "DS") {
      parts.forEach((p, k) => {
        const t = p.trim().toUpperCase();
        const inner = /^\((HL|BC|DE|IX|IY)\)$/.exec(t);
        const r = REG[t] ? t : inner ? inner[1] : null;
        if (!r || (mn === "EX" && t === "DE")) return;
        const np = parts.slice();
        np[k] = p.replace(new RegExp(`\\b${r}\\b`, "i"), REG[r]);
        put(`${mn} operand ${t} to ${REG[r]}`, lead + mnRaw + gap + np.join(",") + trail);
      });
    }
    // Constants moved by one, in instructions and data.
    const re = /(\$[0-9A-Fa-f]+\b|\b[0-9][0-9A-Fa-f]*[hH]\b|(?<![\w$])\d+\b)/g;
    let mm;
    while ((mm = re.exec(ops)) !== null) {
      const tok = mm[0];
      const v = tok.startsWith("$") ? parseInt(tok.slice(1), 16) : /h$/i.test(tok) ? parseInt(tok, 16) : parseInt(tok, 10);
      const before = ops.slice(0, mm.index);
      // A bit number goes round within 0 to 7; an IM mode within 0 to 2.
      if (["BIT", "SET", "RES", "IM"].includes(mn) && before.trim() === "") {
        const nv = mn === "IM" ? (v + 1) % 3 : (v + 1) & 7;
        put(`${mn} number ${tok} to ${nv}`, lead + mnRaw + gap + before + String(nv) + ops.slice(mm.index + tok.length) + trail);
        continue;
      }
      put(`${mn} constant ${tok} to ${v + 1}`, lead + mnRaw + gap + before + `$${((v + 1) & 0xffff).toString(16).toUpperCase()}` + ops.slice(mm.index + tok.length) + trail);
    }
  });
  return out;
}

if (process.argv[1] && process.argv[1].endsWith("mutate.mjs")) {
  const [, , hole, file, outFile] = process.argv;
  const source = readFileSync(resolve(file), "latin1");
  const all = mutants(source);
  const fresh = hole === "decode" ? decodeCases(20000, 7001) : hole === "succ" ? succCases(20000, 7003) : null;
  const rows = { hole, file, mutants: all.length, stillborn: 0, killedByCases: 0, killedByProbe: 0, survivors: [], killers: {} };
  for (const mu of all) {
    const r = score(hole, mu.text, { firstFailure: true });
    if (!r.assembled || r.error) { rows.stillborn += 1; continue; }
    if (r.failed > 0 || r.budgets.length) {
      rows.killedByCases += 1;
      const k = r.failures[0]?.case ?? `budget: ${r.budgets[0]}`;
      rows.killers[k] = (rows.killers[k] ?? 0) + 1;
      continue;
    }
    if (fresh) {
      const z = assembleAt({ "CAND.ASM": Buffer.from(mu.text) }, "CAND.ASM", ORIGIN);
      if (probe(hole, z, fresh, { firstFailure: true }).disagreements > 0) { rows.killedByProbe += 1; rows.survivors.push({ line: mu.line, what: mu.what, fate: "survived the cases, killed by fresh cases" }); continue; }
    }
    rows.survivors.push({ line: mu.line, what: mu.what, fate: "survived both: a candidate equivalent" });
  }
  const live = rows.mutants - rows.stillborn;
  rows.scoreCases = +(rows.killedByCases / live).toFixed(4);
  rows.scoreWithProbe = +((rows.killedByCases + rows.killedByProbe) / live).toFixed(4);
  if (outFile) writeFileSync(resolve(outFile), JSON.stringify(rows, null, 1) + "\n");
  console.log(JSON.stringify({ ...rows, survivors: rows.survivors.length }));
}
