#!/usr/bin/env node
// Assemble every debugger-suite program with desktop Atom and run it from the
// CCP on the machine, without a debugger: the baseline each TDB run is
// compared with. Writes evidence/t0/suite-ccp.json.

import { readFileSync, readdirSync, writeFileSync, mkdirSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, card, boot, run } from "./tecos.mjs";
import { desktopAtom } from "./desktop.mjs";

const SUITE = resolve(ROOT, "corpus/suite");
const cases = JSON.parse(readFileSync(resolve(SUITE, "suite.json"), "utf8"));
const results = [];
for (const c of cases.programs) {
  const src = readFileSync(resolve(SUITE, `${c.name}.ASM`));
  const d = desktopAtom({ [`${c.name}.ASM`]: src }, `${c.name}.ASM`, [`${c.name}.COM`]);
  if (!d.ok) throw new Error(`${c.name}: ${d.stderr}`);
  const files = { [`${c.name}.COM`]: d.outputs[`${c.name}.COM`], ...(c.files ?? {}) };
  for (const [k, v] of Object.entries(files)) if (typeof v === "string") files[k] = Buffer.from(v);
  const image = card(files);
  const m = boot(image);
  let r;
  try {
    if (c.input !== undefined) {
      m.counters.reset();
      m.mark = m.output.length;
      m.type(`${c.name}${c.tail ? " " + c.tail : ""}\r`);
      m.type(c.input);
      const out = m.expect(/\r\n[A-P]>$/, { maxCycles: 400_000_000 });
      r = { output: out, cycles: m.counters.cycles };
    } else {
      r = run(m, `${c.name}${c.tail ? " " + c.tail : ""}`, { maxCycles: c.hangs ? 40_000_000 : 400_000_000 });
    }
  } catch (e) {
    r = { error: String(e.message).split("\n")[0] };
  }
  const output = r.output?.replace(/\r/g, "").trim() ?? null;
  const ok = c.hangs ? !!r.error : output !== null && new RegExp(c.expect).test(output);
  results.push({ name: c.name, class: c.class, ok, output, error: r.error ?? null, cycles: r.cycles ?? null, bytes: d.outputs[`${c.name}.COM`].length });
  console.log(`${ok ? "ok  " : "FAIL"} ${c.name}: ${output ?? r.error}`.replace(/\n/g, " | "));
}
mkdirSync(resolve(ROOT, "evidence/t0"), { recursive: true });
writeFileSync(resolve(ROOT, "evidence/t0/suite-ccp.json"), JSON.stringify(results, null, 1) + "\n");
if (results.some((r) => !r.ok)) process.exit(1);
