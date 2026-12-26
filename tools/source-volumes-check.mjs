#!/usr/bin/env node
// The source volumes on the card media builds, checked by building on it. A
// board with the VDP and the matrix keyboard mounts each volume by name on C:,
// runs BUILD with the card's own TAS and compares the result with the program
// on A:, over whole records. Run npm run media first.
//
//   node tools/source-volumes-check.mjs [LABEL ...]
//
// Prints one line of JSON a volume and exits 1 if any differs. With no LABEL,
// the volumes are built at once, each in a process of its own of about 140 MB.

import { spawn } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, boot, volume } from "../test/lib/fixtures.mjs";
import { SOURCE_VOLUMES } from "./lib/source-volumes.mjs";

const LABELS = SOURCE_VOLUMES.map((v) => v.label);
const sha = (b) => createHash("sha256").update(b).digest("hex");

/** BUILD on LABEL's volume, compared with A:'s program. */
function rebuild(label) {
  const card = new Uint8Array(readFileSync(resolve(ROOT, "dist/starter.img")));
  const m = boot(card, { tms: true, matrix: true, glcd: false, width: 40 });
  const rows = () => m.screen().filter((l) => l.trim());
  // TEXT typed at the prompt, run to the next one, PROMPT: the seconds it took.
  const line = (text, prompt, cycles) => {
    const from = m.cycles;
    m.enqueueInput(`${text}\r`, "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && m.ready() && rows().at(-1)?.trimEnd() === prompt), cycles, text);
    return Math.round((m.cycles - from) / 4e6);
  };
  line(`cd C:${label}`, "A:SYSTEM>", 200_000_000);
  line("C:", `C:${label}>`, 200_000_000);
  const seconds = line("build", `C:${label}>`, 12_000_000_000);
  const v = volume(card, label);
  const got = v.find(`${label}.COM`) && v.read(`${label}.COM`);
  const ok = !!got && Buffer.from(got).equals(Buffer.from(volume(card, "A").read(`${label}.COM`))) && m.violations.length === 0;
  console.log(JSON.stringify({ label, ok, seconds, sha256: got && sha(got), ...(ok ? {} : { screen: rows().slice(-6) }) }));
  return ok;
}

const asked = process.argv.slice(2);
const unknown = asked.find((l) => !LABELS.includes(l));
if (unknown) throw new Error(`no source volume ${unknown}`);
if (asked.length) {
  if (!asked.map(rebuild).every(Boolean)) process.exitCode = 1;
} else {
  for (const label of LABELS) {
    spawn(process.execPath, [import.meta.filename, label], { stdio: "inherit" }).on("close", (code) => code && (process.exitCode = 1));
  }
}
