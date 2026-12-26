// Bare-ROM directory selection and recovery, using real command input and
// card state rather than the text of the typed command as the oracle.
import { test } from "node:test";
import assert from "node:assert/strict";
import { createContainer } from "../tools/lib/container.mjs";
import { boot } from "./lib/fixtures.mjs";
import { at, code, shellCard, shellMachine } from "./lib/shell.mjs";

const card = () => createContainer([
  { geometry: "G2M", label: "SYSTEM", mount: "A" },
  { geometry: "G8M", label: "WORK", mount: "B" },
  { geometry: "G2M", label: "PROJECTS", mount: "C" },
  { geometry: "G2M", label: "GAMES" },
  { geometry: "G2M", label: "SPARE" },
], { drives: 4 });
const selections = (m) => Array.from({ length: 4 }, (_, i) => m.read(m.sym("DRVIDX") + i));
function command(m, line, body, result = 0) {
  const text = at(m, line);
  const output = text.slice(text.indexOf("\r") + 1);
  assert.match(output, body, `output after the echo of ${line}`);
  assert.equal(code(m), result, `${line}: return code`);
  assert.deepEqual(m.violations, []);
  return output;
}

for (const [line, body] of [
  ["CD NOPE", /NOPE\?/],
  ["CD ABCDEFGHIJKL", /CD\?/],
  ["CD E:GAMES", /CD\?/],
  ["CD GAMES X", /CD\?/],
  ["CD ? X", /CD\?/],
  ["CD D:WORK", /WORK is on B:/],
]) if (["CD NOPE", "CD D:WORK"].includes(line)) test(`RIG3 bare ${line} refuses without changing selections`, () => {
  const m = boot(card());
  command(m, line, body, 0xff00);
  assert.deepEqual(selections(m), [1, 2, 3, 0]);
  assert.equal(m.read(4), 0);
});

// The ROM's CD, scripts and prompt under SHELL.COM, from the shell's second
// stage: each line is SHELL.COM's, handed to the ROM through function 47.

const P = /\r\n\d*[A-P](:\S*)?>$/;
const script = (...lines) => Buffer.from(lines.map((l) => `${l}\r\n`).join("") + "\x1a", "latin1");
/** The four-drive card with SHELL.COM, FILES on A:, and STARTUP's lines after SHELL.COM; OPTS for the machine. */
const shell = ({ files = {}, startup = [], image = card(), opts = {} } = {}) =>
  shellMachine(shellCard(files, { image, startup: ["SHELL.COM", ...startup] }), opts);
const run = (m, line) => at(m, line, { re: P });
/** No ROM script open and no piece of a line left. */
const quiet = (m) => !m.read(m.sym("SOPEN")) && !m.read(m.sym("TsPos"));
/** Type LINE and run until it and every line it started are done. */
function runAll(m, line) {
  m.mark = m.output.length;
  m.type(`${line}\r`);
  m.runUntil(() => m.ready() && quiet(m) && P.test(m.text(m.mark)), 900_000_000, line);
  return m.text(m.mark);
}
/** How often M's PC is at PC while F runs. */

test("S2-6 CD A: takes another volume onto A: and back under SHELL.COM", () => {
  const m = shell();
  run(m, "B:");
  assert.match(run(m, "CD A:WORK"), /\r\nWORK is on B:\r\n/);
  run(m, "CD B:GAMES");
  assert.match(run(m, "CD A:WORK"), /\r\nA:WORK\r\n/);
  assert.match(run(m, "SAY"), /\r\nSAY\?\r\n/, "a command on SYSTEM is gone with it");
  run(m, "CD A:SYSTEM");
  assert.doesNotMatch(run(m, "SAY"), /SAY\?/, "and back");
});

test("S2-7 CD of the script's own drive is refused and the script goes on", () => {
  const m = shell({ files: { "G.CMD": script("CD A:GAMES", "ECHO after", "CD D:GAMES", "ECHO done") } });
  const t = runAll(m, "G.CMD");
  assert.match(t, /CD\?\r\n[\s\S]*after\r\n[\s\S]*D:GAMES\r\n[\s\S]*done\r\n/);
  assert.match(run(m, "CD"), /\r\nA:SYSTEM\r\n/);
});

/** A script of more than one record that changes drive: what of it runs, on ROM (a mutant's image and symbols). */

test("S2-7 CD in STARTUP.CMD", () => {
  const m = shell({ startup: ["CD C:GAMES", "ECHO after"], opts: { noWait: true } });
  m.runUntil(() => m.ready() && quiet(m) && P.test(m.text(0)), 900_000_000, "the startup file's end");
  assert.match(m.text(0), /C:GAMES\r\n[\s\S]*after\r\n/);
});

