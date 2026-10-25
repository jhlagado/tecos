#!/usr/bin/env node
// Symbol capacity at TEC-OS's BDOS: the most global labels each assembler
// takes before it reports that memory ran out. Writes evidence/t1/capacity.json.

import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, card, boot, run } from "./tecos.mjs";

const source = (n) => {
  const lines = ["        ORG     $0100"];
  for (let i = 0; i < n; i += 1) lines.push(`L${String(i).padStart(4, "0")}:  NOP`);
  lines.push("        RET");
  return Buffer.from(lines.join("\n") + "\n");
};

function assembles(com, bytes, n) {
  const m = boot(card({ [`${com}.COM`]: bytes, "CAP.ASM": source(n) }));
  const r = run(m, `${com} CAP CAP.COM`, { maxCycles: 40_000_000_000 });
  return { ok: /written/.test(r.output), output: r.output.replace(/\r/g, "").trim().split("\n").slice(1).join(" | "), seconds: r.seconds };
}

const rows = [];
for (const [com, file, around] of [["ATOM", "build/atom/ATOM.COM", 1422], ["TAS", "build/tas/TAS.COM", Number(process.argv[2] ?? 1352)]]) {
  const bytes = readFileSync(resolve(ROOT, file));
  for (const n of [around, around + 1]) {
    const r = assembles(com, bytes, n);
    rows.push({ assembler: com, labels: n, ...r });
    console.log(`${com} ${n} labels: ${r.ok ? "assembled" : r.output} (${r.seconds} s)`);
  }
}
mkdirSync(resolve(ROOT, "evidence/t1"), { recursive: true });
writeFileSync(resolve(ROOT, "evidence/t1/capacity.json"), JSON.stringify({ what: "the most global labels each assembles at TEC-OS's BDOS: n assembles and n+1 runs out of memory", rows }, null, 1) + "\n");
