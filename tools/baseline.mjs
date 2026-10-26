#!/usr/bin/env node
// The baseline that needs no machine time: TAS.COM and TDB.COM built and
// hashed; the byte and text oracles run on every corpus debug file, in
// memory, writing nothing; and H1's reference reproduced, desktop Atom's
// outputs for every corpus program against the hashes the corpus manifest
// pins. Prints one JSON object; writes it too when given a path.
//
//   node tools/baseline.mjs [OUT.json]

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync, readdirSync, existsSync, writeFileSync } from "node:fs";
import { join, resolve } from "node:path";
import { ROOT } from "./tecos.mjs";
import { desktopAtom } from "./desktop.mjs";
import { MANIFEST, runProgram } from "./oracles.mjs";
import { buildTdb } from "./build-tdb.mjs";

const sha = (b) => createHash("sha256").update(b).digest("hex");
const out = { artifacts: {}, oracles: { programs: 0, passing: 0, failing: [] }, h1Reference: { outputs: 0, same: 0, differ: [] } };

execFileSync(resolve(ROOT, "tools/build-tas.sh"), { stdio: "pipe" });
const tas = readFileSync(resolve(ROOT, "build/tas/TAS.COM"));
out.artifacts["TAS.COM"] = { bytes: tas.length, sha256: sha(tas) };
const t = buildTdb();
const tdb = readFileSync(resolve(ROOT, "build/tdb/TDB.COM"));
out.artifacts["TDB.COM"] = { bytes: tdb.length, sha256: sha(tdb), resident: t.resident };

for (const p of MANIFEST.programs) {
  const path = resolve(ROOT, "evidence/t1/dbg", `${p.name.replace("/", "-")}.DBG`);
  if (!existsSync(path)) continue;
  const { bytes, text } = runProgram(p, readFileSync(path));
  out.oracles.programs += 1;
  if (bytes.same && text.failures.length === 0) out.oracles.passing += 1;
  else out.oracles.failing.push(p.name);
}

const sources = (p) => {
  if (p.name.startsWith("suite/")) return { [p.entry]: readFileSync(resolve(ROOT, "corpus/suite", p.entry)) };
  const out = {};
  const walk = (dir, rel) => {
    for (const e of readdirSync(dir, { withFileTypes: true })) {
      const r = rel ? `${rel}/${e.name}` : e.name;
      if (e.isDirectory()) walk(join(dir, e.name), r);
      else out[r] = readFileSync(join(dir, e.name));
    }
  };
  walk(resolve(ROOT, "corpus", p.name), "");
  return out;
};
for (const p of MANIFEST.programs) {
  for (const [fmt, want] of Object.entries(p.outputs ?? {})) {
    const name = `OUT.${fmt}`;
    const d = desktopAtom(sources(p), p.entry, [name], { target: p.target, defines: p.defines });
    const got = d.outputs[name];
    out.h1Reference.outputs += 1;
    if (got && got.length === want.bytes && sha(got) === want.sha256) out.h1Reference.same += 1;
    else out.h1Reference.differ.push(`${p.name} ${fmt}`);
  }
}

console.log(JSON.stringify(out, null, 1));
if (process.argv[2]) writeFileSync(resolve(process.argv[2]), JSON.stringify(out, null, 1) + "\n");
