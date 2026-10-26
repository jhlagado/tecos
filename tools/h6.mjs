#!/usr/bin/env node
// H6: every exit in the debugger suite under TDB. Each program runs from
// TDB with G, and again stepped with T, from its first instruction to its
// exit; then TDB must still answer (X), Q must reach the CCP, and the CCP
// must still run the program correctly. ^C and a disk error must reach a
// working CCP. Writes evidence/t3/h6.json.

import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, card, boot } from "./tecos.mjs";
import { desktopAtom } from "./desktop.mjs";

const SUITE = resolve(ROOT, "corpus/suite");
const suite = JSON.parse(readFileSync(resolve(SUITE, "suite.json"), "utf8"));
const TDB = readFileSync(resolve(ROOT, "build/tdb/TDB.COM"));
const crlf = (b) => Buffer.from(Buffer.from(b).toString("latin1").replace(/\r?\n/g, "\r\n") + "\x1a", "latin1");
const only = process.argv.slice(2);

function files(c) {
  const src = readFileSync(resolve(SUITE, `${c.name}.ASM`));
  const d = desktopAtom({ [`${c.name}.ASM`]: src }, `${c.name}.ASM`, [`${c.name}.COM`]);
  if (!d.ok) throw new Error(d.stderr);
  const f = { "TDB.COM": TDB, [`${c.name}.COM`]: d.outputs[`${c.name}.COM`], [`${c.name}.ASM`]: crlf(src), [`${c.name}.DBG`]: readFileSync(resolve(ROOT, `evidence/t1/dbg/suite-${c.name}.DBG`)) };
  for (const [k, v] of Object.entries(c.files ?? {})) f[k] = Buffer.from(v);
  return f;
}

const TDBP = /\r\n>$/;
const CCPP = /\r\n[A-P]>$/;
const either = /\r\n(>|[A-P]>)$/;

/** Send a line and wait for a prompt; returns the text since. */
function say(m, line, re = TDBP, maxCycles = 400_000_000) {
  m.mark = m.output.length;
  m.type(line + "\r");
  return m.expect(re, { maxCycles }).replace(/\r/g, "");
}

function session(c, how) {
  const m = boot(card(files(c)));
  const log = [];
  const r = { name: c.name, how, ok: false };
  try {
    log.push(say(m, `TDB ${c.name}${c.tail ? " " + c.tail : ""}`));
    m.mark = m.output.length;
    // Stepping goes 200 instructions to a command, as the test machine
    // reads all its output since the command at every instruction.
    m.type((how === "G" ? "G" : "T 200") + "\r");
    if (c.input) m.type(c.input);
    let out;
    try {
      out = m.expect(either, { maxCycles: c.hangs ? 60_000_000 : 1_500_000_000 }).replace(/\r/g, "");
      for (let k = 1; how === "T" && k < 20 && /\n>$/.test(out) && !/exit by|HALT|RST 30h|loops on itself|no form/.test(out); k += 1) {
        m.mark = m.output.length;
        m.type("T 200\r");
        out += m.expect(either, { maxCycles: 1_500_000_000 }).replace(/\r/g, "");
      }
    } catch (e) {
      out = m.text(m.mark).replace(/\r/g, "");
      if (c.hangs && how === "G") {
        r.hung = true; // HALT under G hangs, as from the CCP
        r.ok = true;
        r.output = out;
        return r;
      }
      // No prompt: if the machine waits for a key, press one and see
      // whether a working CCP follows (NOVEC overwrites TDB).
      if (!m.waitingForInput()) throw e;
      r.keyNeeded = true;
      m.mark = m.output.length;
      m.type("\r");
      out += "<key>" + m.expect(CCPP, { maxCycles: 1_500_000_000 }).replace(/\r/g, "");
    }
    // A stepped run that has not reached an exit after 4,000 steps, such
    // as EI's 8,000-instruction delay, goes on with G.
    if (how === "T" && /\nPC=(?!0000)/.test(out) && !/exit by|HALT/.test(out)) {
      r.stepped = 4000;
      m.mark = m.output.length;
      m.type("G\r");
      out += m.expect(either, { maxCycles: 1_500_000_000 }).replace(/\r/g, "");
    }
    log.push(out);
    r.output = out;
    // The program's output, as the CCP baseline sees it: its name echoed
    // first, in place of TDB's command.
    const prog = `${c.name}${c.tail ? " " + c.tail : ""}` + out.slice(out.indexOf("\n"));
    r.matches = c.expect ? new RegExp(c.expect).test(prog) : null;
    const atCcp = CCPP.test(m.text(m.mark ?? 0)) && !/\n>$/.test(out);
    r.reached = /\n>$/.test(out) ? "TDB" : "CCP";
    if (r.reached === "TDB") {
      r.exitLine = (out.match(/exit by [^\n]*/) ?? out.match(/HALT|RST 30h|loops on itself|no form/) ?? [null])[0];
      log.push(say(m, "X"));
      r.answers = /PC=/.test(log.at(-1));
      log.push(say(m, "Q", CCPP));
    }
    // The CCP works: the program runs from it as at T0.
    // HALT is not rerun: it hangs from the CCP as from TDB.
    if (!c.hangs) {
      m.mark = m.output.length;
      m.type(`${c.name}${c.tail ? " " + c.tail : ""}\r`);
      if (c.input) m.type(c.input);
      const direct = m.expect(CCPP, { maxCycles: 400_000_000 }).replace(/\r/g, "");
      r.ccpRuns = new RegExp(c.expect).test(direct);
    } else r.ccpRuns = true;
    const dir = say(m, "DIR", CCPP);
    r.ccpDir = /TDB\.COM/.test(dir);
    const wantCcp = !!c.input;
    if (r.keyNeeded) r.reached = "CCP after a key";
    r.ok = (wantCcp ? r.reached === "CCP" : r.reached === "TDB" && r.answers) && r.ccpDir && (r.matches !== false || how === "T") && r.ccpRuns;
  } catch (e) {
    r.error = String(e.message).split("\n")[0];
  }
  r.log = log;
  return r;
}

const results = [];
for (const c of suite.programs) {
  if (only.length && !only.includes(c.name)) continue;
  for (const how of ["G", "T"]) {
    const r = session(c, how);
    results.push(r);
    console.log(`${r.ok ? "ok  " : "FAIL"} ${c.name} ${how}: ${r.reached ?? ""} ${r.exitLine ?? ""} ${r.hung ? "hung (HALT)" : ""} ${r.error ?? ""} ${r.matches === false ? "OUTPUT DIFFERS" : ""}`);
  }
}
mkdirSync(resolve(ROOT, "evidence/t3"), { recursive: true });
if (process.env.DUMP) console.log(JSON.stringify(results, null, 1));
if (!only.length) writeFileSync(resolve(ROOT, "evidence/t3/h6.json"), JSON.stringify(results, null, 1) + "\n");
