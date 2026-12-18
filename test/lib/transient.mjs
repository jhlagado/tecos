// The transient prompt for application tests: A:SHELL.COM from
// programs/shell.asm in SHELL.SVC's place, and the evidence that a machine
// runs it rather than a resident shell.

import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { relative, resolve } from "node:path";
import { assembleProgram } from "../../tools/lib/assemble.mjs";
import { transientShell } from "../../tools/transient.mjs";
import { ROOT, startupFile, volume } from "./fixtures.mjs";

export const SHELL_COM = await transientShell();

// SHELL.COM's sources: programs/shell.asm and the handlers it shares with SHELL.SVC.
const SOURCES = ["programs/shell.asm", "services/shellkey.asm", "services/shellio.asm", "services/shelldir.asm", "services/shellcmd.asm"];

/**
 * SHELL.COM with EDITS, each [old, new] standing once in its sources
 * together: a mutant, built beside the build (as test/lib/shell.mjs's
 * shellVariant is for SHELL.SVC).
 */
export async function transientVariant(edits) {
  const files = Object.fromEntries(SOURCES.map((n) => [n, readFileSync(resolve(ROOT, n), "utf8")]));
  for (const [old, now] of edits) {
    const hits = SOURCES.filter((n) => files[n].includes(old));
    const count = hits.reduce((k, n) => k + files[n].split(old).length - 1, 0);
    assert.equal(count, 1, `the edit's text stands once: ${old}`);
    files[hits[0]] = files[hits[0]].replace(old, now);
  }
  const dir = resolve(ROOT, "build/shell-variants", `com-${createHash("sha256").update(JSON.stringify(edits)).digest("hex").slice(0, 16)}`);
  for (const [n, text] of Object.entries(files)) {
    mkdirSync(resolve(dir, n, ".."), { recursive: true });
    writeFileSync(resolve(dir, n), text.replace('%INCLUDE "../src/abi.inc"', `%INCLUDE "${relative(resolve(dir, n, ".."), resolve(ROOT, "src/abi.inc"))}"`));
  }
  return (await assembleProgram(resolve(dir, "programs/shell.asm"))).bytes;
}

/** IMAGE with A:SHELL.COM and a STARTUP.CMD of SHELL.COM, then LINES. */
export function withTransient(image, ...lines) {
  const a = volume(image, "A");
  a.write("SHELL.COM", SHELL_COM);
  a.write("STARTUP.CMD", startupFile("SHELL.COM", ...lines));
  return image;
}

/** Counts M's reloads of A:SHELL.COM after a program ends; returns the count's reader. */
export function reloads(m) {
  const load = m.sym("tsLoad");
  const step = m.step.bind(m);
  let n = 0;
  m.step = () => {
    if (m.pc === load) n++;
    return step();
  };
  return () => n;
}

/** The names of M's resident services, lowest page first (as test/lib/shell.mjs's owners). */
function residents(m) {
  const out = [];
  for (let p = m.read(m.sym("SVCHEAD")); p; p = m.read((p << 8) + 8)) out.push(String.fromCharCode(...Array.from({ length: 8 }, (_, i) => m.read((p << 8) + 17 + i))).trim());
  return out;
}

/** True when M's prompt is the transient: STPOS bit 0 set and no SHELL page resident. */
export const transient = (m) => (m.read(m.sym("STPOS")) & 1) === 1 && !residents(m).includes("SHELL");
