#!/usr/bin/env node
// TDB's load time: TDB NAME from CR to the first prompt on the serial
// console, the stop's seven lines included, against NAME run from the CCP.
// Run from the repository's root; prints a JSON row a program.

import { readFileSync, readdirSync } from "node:fs";
import { join, resolve } from "node:path";
import { card, boot, figures } from "./tecos.mjs";
import { desktopAtom } from "./desktop.mjs";
const M = JSON.parse(readFileSync("corpus/manifest.json", "utf8"));
const out = [];
for (const [name, as] of [["suite/SEQ", "SEQ"], ["probe", "PROBE"], ["copy", "COPY"]]) {
  const p = M.programs.find((x) => x.name === name);
  const src = p.name.startsWith("suite/") ? { [p.entry]: readFileSync(resolve("corpus/suite", p.entry)) } : Object.fromEntries(readdirSync(resolve("corpus", p.name)).map((n) => [n, readFileSync(join("corpus", p.name, n))]));
  const d = desktopAtom(src, p.entry, ["OUT.COM"], { target: p.target });
  const key = name.replace("/", "-");
  const files = { "TDB.COM": readFileSync("build/tdb/TDB.COM"), [`${as}.COM`]: d.outputs["OUT.COM"], [`${as}.DBG`]: readFileSync(`evidence/t1/dbg/${key}.DBG`) };
  for (const [n, t] of Object.entries(JSON.parse(readFileSync(`evidence/t1/dbg/${key}.sources.json`, "utf8")))) files[n.toUpperCase()] = Buffer.from(t + "\x1a", "latin1");
  const m = boot(card(files));
  const timed = (line) => { m.type(line); m.counters.reset(); m.mark = m.output.length; m.type("\r"); m.expect(/\r\n(>|[A-P]>)$/, { maxCycles: 2_000_000_000 }); return figures(m); };
  const direct = timed(as);
  const tdb = timed(`TDB ${as}`);
  out.push({ program: name, comBytes: d.outputs["OUT.COM"].length, dbgBytes: files[`${as}.DBG`].length, tdbSeconds: tdb.seconds, tdbBlockReads: tdb.blockReads, ccpRunSeconds: direct.seconds });
  console.log(JSON.stringify(out.at(-1)));
}
