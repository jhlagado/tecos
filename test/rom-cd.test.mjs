// Bare-ROM directory selection and recovery, using real command input and
// card state rather than the text of the typed command as the oracle.
import { test } from "node:test";
import assert from "node:assert/strict";
import { createContainer } from "../tools/lib/container.mjs";
import { boot, romFor, volume } from "./lib/fixtures.mjs";
import { at, code, find, romMutant, shellCard, shellMachine, word } from "./lib/shell.mjs";

const card = () => createContainer([
  { geometry: "G1M", label: "SYSTEM", mount: "A" },
  { geometry: "G8M", label: "WORK", mount: "B" },
  { geometry: "G1M", label: "PROJECTS", mount: "C" },
  { geometry: "G1M", label: "GAMES" },
  { geometry: "G1M", label: "SPARE" },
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

test("RIG3 bare CD lists and queries the selected directories", () => {
  const m = boot(card());
  command(m, "CD ?", /SYSTEM +A:\r\nWORK +B:\r\nPROJECTS +C:\r\nGAMES *\r\nSPARE/);
  command(m, "CD", /\r\nA:SYSTEM\r\nA:SYSTEM>$/);
  command(m, "CD C:", /\r\nC:PROJECTS\r\nA:SYSTEM>$/);
  command(m, "CD D:", /\r\nD:\r\nA:SYSTEM>$/);
  assert.deepEqual(selections(m), [1, 2, 3, 0]);
});

test("RIG3 bare CD changes the presented directory while retaining the drive", () => {
  const m = boot(card());
  command(m, "B:", /B:WORK>$/);
  command(m, "cd games", /^\r\nB:GAMES>$/);
  assert.deepEqual(selections(m), [1, 4, 3, 0]);
  command(m, "CD D:SPARE", /\r\nD:SPARE\r\nB:GAMES>$/);
  assert.deepEqual(selections(m), [1, 4, 3, 5]);
  assert.equal(m.read(4), 1);
});

test("RIG3 bare CD of its existing selection does not reset the disk", () => {
  const m = boot(card()), original = m.step.bind(m);
  let resets = 0;
  m.step = () => {
    if (m.pc === m.sym("BENTRY") && m.cpu.cpu.c === 37) resets += 1;
    return original();
  };
  command(m, "CD SYSTEM", /^\r\nA:SYSTEM>$/);
  assert.equal(resets, 0);
  command(m, "CD D:GAMES", /\r\nD:GAMES\r\n/);
  assert.equal(resets, 1);
  command(m, "CD D:GAMES", /\r\nD:GAMES\r\n/);
  assert.equal(resets, 1);
});

for (const [line, body] of [
  ["CD NOPE", /NOPE\?/],
  ["CD ABCDEFGHIJKL", /CD\?/],
  ["CD E:GAMES", /CD\?/],
  ["CD GAMES X", /CD\?/],
  ["CD ? X", /CD\?/],
  ["CD D:WORK", /WORK is on B:/],
]) test(`RIG3 bare ${line} refuses without changing selections`, () => {
  const m = boot(card());
  command(m, line, body, 0xff00);
  assert.deepEqual(selections(m), [1, 2, 3, 0]);
  assert.equal(m.read(4), 0);
});

test("RIG3 bare CD respects an old card's smaller drive slot", () => {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G1M", label: "PROJECTS", mount: "C" },
    { geometry: "G8M", label: "WORK" },
  ]);
  const m = boot(image), before = selections(m);
  command(m, "CD C:WORK", /\r\nCD FAILED\r\n/, 0xff00);
  assert.deepEqual(selections(m), before);
  command(m, "CD C:", /\r\nC:PROJECTS\r\n/);
});

test("RIG3 bare CD retains its selection when a data-prerequisite flush fails", () => {
  const image = card(), a = volume(image, "A");
  const main = romFor().symbols.get("MAINLOOP");
  a.write("WR.COM", Uint8Array.from([
    0x11, 0x5c, 0x00, 0x0e, 22, 0xcd, 0x05, 0x00, 0x06, 32,
    0xc5, 0x11, 0x5c, 0x00, 0x0e, 21, 0xcd, 0x05, 0x00, 0xc1, 0x10, 0xf4,
    0xc3, main & 0xff, main >> 8,
  ]));
  // Boot after installing WR so the guest's directory cache sees the file.
  const guest = boot(image), sd = guest.sd, commit = sd.commitWrite.bind(sd);
  let refuse = false;
  sd.commitWrite = () => {
    if (!refuse) return commit();
    sd.writeState = null;
    sd.pendingResponse = [0x0d, 0xff];
    sd.delayBytes = 1;
  };
  guest.mark = guest.output.length;
  guest.type("WR W.DAT\r");
  guest.runUntil(() => guest.pc === main, 400_000_000, "WR's direct return before input");
  refuse = true;
  guest.runUntil(() => guest.ready() && /\r\nA:\S*>$/.test(guest.text(guest.mark)), 400_000_000, "input with failed pending writes");
  const before = selections(guest);
  command(guest, "CD D:SPARE", /\r\nCD FAILED\r\n/, 0xff00);
  assert.deepEqual(selections(guest), before);
  refuse = false;
  command(guest, "CD D:SPARE", /\r\nD:SPARE\r\n/);
  assert.equal(selections(guest)[3], 5);
});

test("RIG3 reset recovery restores SYSTEM and starts SHELL.COM again", () => {
  const image = shellCard({}, { image: card() });
  const m = boot(image);
  assert.equal(m.read(m.sym("STPOS")) & 1, 1, "SHELL.COM selected");
  // GAMES has no SHELL.COM: the next prompt's load is refused, with FF00h, and
  // the selection cleared.
  assert.match(command(m, "CD A:GAMES", /A:GAMES>$/, 0xff00), /SHELL\.COM\?/);
  assert.equal(m.read(m.sym("STPOS")) & 1, 0, "the bare prompt on GAMES");
  const mark = m.output.length;
  m.reset();
  m.runUntil(() => m.ready() && /\r\nA:\S*>$/.test(m.text(mark)), 900_000_000, "bare CCP after reset");
  assert.equal(m.read(m.sym("STPOS")) & 1, 0, "a recognised reset keeps GAMES on A:");
  assert.equal(selections(m)[0], 4);
  command(m, "CD ?", /SYSTEM/);
  command(m, "CD A:SYSTEM", /^\r\nA:SYSTEM>$/);
  assert.equal(m.read(4) >> 4, 0);
  assert.equal(selections(m)[0], 1);
  command(m, "A:SHELL.COM", /A:SYSTEM>$/);
  assert.equal(m.read(m.sym("STPOS")) & 1, 1, "SHELL.COM by name");
  const powered = boot(image);
  assert.equal(selections(powered)[0], 1, "power cycle uses the card defaults");
  assert.equal(powered.read(powered.sym("STPOS")) & 1, 1, "and SHELL.COM again");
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
function hits(m, pc, f) {
  let n = 0;
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === pc) n += 1;
    return step();
  };
  try {
    f();
  } finally {
    m.step = step;
  }
  return n;
}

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
function driveChangeScript(rom) {
  const lines = ["ECHO one", "B:", ...Array.from({ length: 4 }, (_, i) => `; ${"-".repeat(60)} ${i}`), "ECHO two", "A:"];
  return runAll(shell({ files: { "S.CMD": script(...lines) }, opts: rom ?? {} }), "S.CMD");
}

test("S2-7 a script that changes drive reads every line from its own drive", () => {
  assert.match(driveChangeScript(), /one\r\n[\s\S]*B:WORK>[\s\S]*two\r\n[\s\S]*A:SYSTEM>$/);
});

test("S2-7 mutant: M5, the script's FCB left on drive 0, reads its next record from the new drive", () => {
  // CMDSCR's JR NZ,CMDS1 made JR: a NAME.CMD with no drive keeps drive 0.
  const rom = romMutant((b, at) => { b[find(b, at("CMDSCR"), [0x7e, 0xb7, 0x20, null], 24) + 2] = 0x18; });
  assert.doesNotMatch(driveChangeScript(rom), /two\r\n/);
});

test("S2-7 mutant: without the script-drive refusal, CD of the script's own drive is taken", () => {
  // RCDNAM's JP Z,BADCMD after CP B made NOPs.
  const rom = romMutant((b, at) => {
    const i = find(b, at("RCDNAM"), [0xb8, 0xca, null, null], 32);
    b.fill(0, i + 1, i + 4);
  });
  const m = shell({ files: { "G.CMD": script("CD A:GAMES", "ECHO after") }, opts: rom });
  assert.doesNotMatch(runAll(m, "G.CMD"), /CD\?/);
});

test("S2-7 CD in STARTUP.CMD", () => {
  const m = shell({ startup: ["CD C:GAMES", "ECHO after"], opts: { noWait: true } });
  m.runUntil(() => m.ready() && quiet(m) && P.test(m.text(0)), 900_000_000, "the startup file's end");
  assert.match(m.text(0), /C:GAMES\r\n[\s\S]*after\r\n/);
});

test("S2-8 the prompt shows the drive and its volume, and d:> for a blank label", () => {
  const m = shell();
  assert.match(m.text(0), /\r\nA:SYSTEM>$/, "the first prompt");
  run(m, "B:");
  run(m, "CD GAMES");
  assert.match(m.text(m.mark), /\r\nB:GAMES>$/);
  // A drive with no volume: its label blank in the ROM's table (ABI 5.6).
  for (let i = 0; i < 11; i += 1) m.write(m.sym("RLBL") + 11 + i, 0x20);
  assert.match(run(m, ""), /\r\nB:>$/, "d:>");
});

test("S2-8 no prompt reads the volume labels, and CD alone reads the five and is refused the sixth", () => {
  const m = shell();
  const desc = m.sym("VSDSC");
  assert.equal(hits(m, desc, () => ["ECHO a", "", "B:", "DIR"].forEach((l) => run(m, l))), 0);
  assert.equal(hits(m, desc, () => run(m, "CD")), 6);
});
