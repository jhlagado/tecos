// KG-TC6: Commander's launch and return. Enter on a .COM or .CMD file
// hands the ROM one line through function 47 with the panel's drive made
// current. A program returns to Commander with the cursor on the program.
// A script runs at the prompt. Ctrl with Enter shows the line first with
// the other panel's file as its parameter. Enter on a data file edits it. These
// tests run with SHELL.COM selected and, once, at the ROM's own prompt. The
// ROM splits the line at each "!". Emulator evidence on the LCD with the matrix keyboard.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, bytes, failReads, inEditor, launch, measure, press, quit, rows, tcCard, tcMachine, waiting } from "./lib/cmdr.mjs";
import { ROOT } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";
import { mon3Service } from "../tools/lib/mon3.mjs";

const row = (mark, name, size) => `${mark}${name.padEnd(12)} ${String(size).padStart(6)}`;
const cost = (what, t) => console.log(`TC run cost ${what}: ${JSON.stringify({ ms: +(t.cycles / 4000).toFixed(1), reads: t.reads, writes: t.writes })}`);

// Three ways home: RET, JP 0 and BDOS 0, each after printing its mark.
const mark = (ch, ...end) => Uint8Array.from([0x1e, ch.charCodeAt(0), 0x0e, 0x02, 0xcd, 0x05, 0x00, ...end]);
const PROGS = { "RET.COM": mark("r", 0xc9), "JP0.COM": mark("j", 0xc3, 0x00, 0x00), "BDOS0.COM": mark("b", 0x0e, 0x00, 0xcd, 0x05, 0x00) };
const SCRIPT = Buffer.from("ECHO from the script\r\n\x1a".padEnd(128, "\x1a"));

function machine({ shell = true, a = {}, b = {} } = {}) {
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "A1.TXT": bytes(128), ...a } },
    { geometry: "G1M", label: "WORK", mount: "B", files: { ...PROGS, "NOTE.TXT": Buffer.from("note\r\n\x1a".padEnd(128, "\x1a")), "S.CMD": SCRIPT, ...b } },
  ]);
  const m = tcMachine(shell ? withTransient(image) : image);
  launch(m);
  return m;
}

/** Put the active panel's cursor on NAME. */
function to(m, name) {
  press(m, KEY.LEFT, KEY.CTRL);
  for (let i = 0; i < 40 && !rows(m).some((r) => r.startsWith(`>${name}`)); i += 1) press(m, KEY.DOWN);
  assert.ok(rows(m).some((r) => r.startsWith(`>${name}`)), `${name} under the cursor`);
}

/** Press KEY and run until TC waits again after leaving. */
function away(m, key = KEY.ENTER) {
  const from = m.cycles;
  return measure(m, () => press(m, key, undefined, () => m.cycles - from > 2_000_000 && waiting(m)));
}

/** Ctrl+Enter opens the command line. */
function commandLine(m) {
  press(m, KEY.ENTER, KEY.CTRL, waiting);
}
const typed = (m) => m.text(0).split(/\r\n/).filter((l) => />/.test(l)).map((l) => l.trim());

test("Enter runs a program on its panel's drive and returns to both panels with the cursor on it, however it ends", () => {
  for (const [name, ch] of [["RET.COM", "r"], ["JP0.COM", "j"], ["BDOS0.COM", "b"]]) {
    const m = machine();
    press(m, KEY.TAB);
    to(m, name);
    const before = m.text(0).length;
    const t = away(m);
    cost(`Enter on ${name} and back`, t);
    const out = m.text(before);
    const prog = name.slice(0, -4);
    assert.match(out, new RegExp(`A:SYSTEM>B:\\r\\nB:WORK>${prog}\\.COM\\r\\n${ch}\\r\\nB:WORK>A:CMDR A: B:${name.replace(".", "\\.")}`), name);
    assert.ok(rows(m).includes(row(">", name, 128)), `${name} under the cursor again`);
    press(m, KEY.TAB);
    assert.equal(rows(m)[3], "→A:SYSTEM     B:WORK", "the left panel as it was");
    press(m, KEY.TAB);
    to(m, name);
    away(m); // and again from the restored Commander
    assert.ok(rows(m).includes(row(">", name, 128)), `${name} a second time`);
    quit(m);
    assert.deepEqual(m.violations, [], name);
  }
});

test("Enter from the left panel names it first, and Tab shows the right one", () => {
  const m = machine({ a: { "RET.COM": PROGS["RET.COM"] } });
  to(m, "RET.COM");
  let before = m.text(0).length;
  away(m);
  assert.match(m.text(before), /A:SYSTEM>A:\r\nA:SYSTEM>RET\.COM\r\nr\r\nA:SYSTEM>A:CMDR A:RET\.COM B:/);
  assert.ok(rows(m).includes(row(">", "RET.COM", 128)));
  press(m, KEY.TAB);
  assert.equal(rows(m)[3], " A:SYSTEM    →B:WORK");
  quit(m);
  assert.deepEqual(m.violations, []);
});

for (const shell of [true, false]) test(`Enter runs a .CMD script and leaves its prompt ${shell ? "under SHELL.COM" : "under the CCP"}`, () => {
  const m = machine({ shell });
  press(m, KEY.TAB);
  to(m, "S.CMD");
  const before = m.text(0).length;
  press(m, KEY.ENTER, undefined, () => m.ready() && /from the script/.test(m.text(before)));
  assert.match(m.text(before), /A:SYSTEM>B:\r\nB:WORK>S\.CMD\r\n[^]*from the script/);
  assert.doesNotMatch(m.text(before), /CMDR/);
  assert.deepEqual(m.violations, []);
});

test("Enter on another kind of file edits it, and on an empty panel does nothing", () => {
  const m = machine();
  press(m, KEY.TAB);
  to(m, "NOTE.TXT");
  press(m, KEY.ENTER, undefined, waiting);
  assert.ok(inEditor(m), "the editor");
  assert.equal(rows(m)[0], "note".padEnd(20));
  press(m, KEY.ESC, undefined, waiting);
  quit(m);
  const empty = tcMachine(withTransient(tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G1M", label: "WORK", mount: "B", files: {} },
  ])));
  launch(empty);
  press(empty, KEY.TAB);
  const before = empty.text(0).length;
  press(empty, KEY.ENTER);
  assert.equal(empty.text(before), "", "nothing run");
  quit(empty);
});

test("Ctrl with Enter offers the other panel's file, takes typing and Backspace, and Escape runs nothing", () => {
  const m = machine();
  press(m, KEY.TAB);
  to(m, "RET.COM");
  commandLine(m);
  assert.deepEqual(rows(m), ["Run".padEnd(20), "RET.COM A:A1.TXT_".padEnd(20), "".padEnd(20), "Enter yes  Esc no".padEnd(20)]);
  let before = m.text(0).length;
  press(m, KEY.ESC);
  assert.equal(m.text(before), "", "nothing run");
  assert.ok(rows(m).includes(row(">", "RET.COM", 128)), "the panel again");
  commandLine(m);
  m.typeMatrix("\b\b\b\b\b\bb2.dat /x");
  m.runUntil(() => waiting(m), 100_000_000, "typed");
  assert.equal(rows(m)[1], "RET.COM A:b2.dat /x_".padEnd(20));
  m.typeMatrix(" 012345678901234567890123456");
  m.runUntil(() => waiting(m), 100_000_000, "typed");
  assert.deepEqual(rows(m).slice(1, 3), ["RET.COM A:b2.dat /x ", "0123456789012345678_"], "39 characters at most");
  before = m.text(0).length;
  away(m);
  assert.match(m.text(before), /B:WORK>RET\.COM A:b2\.dat \/x 0123456789012345678\r\nr\r\nB:WORK>A:CMDR A: B:RET\.COM/);
  assert.ok(rows(m).includes(row(">", "RET.COM", 128)));
  quit(m);
  assert.deepEqual(m.violations, []);
});

for (const shell of [true, false]) test(`Ctrl+Enter restores an empty panel after running a free command ${shell ? "under SHELL.COM" : "under the CCP"}`, () => {
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G1M", label: "WORK", mount: "B", files: {} },
  ]);
  const m = tcMachine(shell ? withTransient(image) : image);
  launch(m);
  press(m, KEY.TAB);
  const before = m.text(0).length;
  commandLine(m);
  assert.equal(rows(m)[1], "_".padEnd(20));
  press(m, KEY.ENTER);
  assert.equal(m.text(before), "", "empty line runs nothing");
  commandLine(m);
  m.typeMatrix("echo empty");
  away(m);
  assert.match(m.text(before), /B:WORK>echo empty\r\nempty\r\n/);
  assert.equal(rows(m)[3], " A:SYSTEM    →B:WORK");
  quit(m);
});

test("a selected script can be replaced with a program and an explicit script association runs directly", () => {
  const m = machine({ a: { "TC.EXT": text("TXT=S.CMD\r\n") } });
  press(m, KEY.TAB);
  to(m, "S.CMD");
  commandLine(m);
  assert.match(rows(m)[1], /^S\.CMD/);
  m.typeMatrix("\b".repeat(rows(m)[1].indexOf("_")) + "RET.COM");
  const before = m.text(0).length;
  away(m);
  assert.match(m.text(before), /B:WORK>RET\.COM\r\nr\r\n/);
  assert.ok(rows(m).includes(row(">", "S.CMD", 128)));

  to(m, "NOTE.TXT");
  const script = m.text(0).length;
  press(m, KEY.ENTER, undefined, () => m.ready() && /from the script/.test(m.text(script)));
  assert.match(m.text(script), /B:WORK>S\.CMD/);
  assert.ok(!waiting(m), "Enter on a script association returns to the prompt");
});

test("Ctrl+U leaves the prefilled command alone and Ctrl+Enter on an ordinary file starts blank", () => {
  const m = machine();
  press(m, KEY.TAB);
  to(m, "RET.COM");
  commandLine(m);
  const line = rows(m)[1];
  assert.match(line, /^RET\.COM/);
  const before = m.text(0).length;
  press(m, "\x15");
  assert.equal(rows(m)[1], line);
  press(m, KEY.ESC);
  assert.equal(m.text(before), "", "nothing run");
  assert.ok(rows(m).includes(row(">", "RET.COM", 128)));
  to(m, "NOTE.TXT");
  commandLine(m);
  assert.equal(rows(m)[1], "_".padEnd(20));
  const script = m.text(0).length;
  m.typeMatrix("s.cmd");
  press(m, KEY.ENTER, undefined, () => m.ready() && /from the script/.test(m.text(script)));
  assert.match(m.text(script), /B:WORK>s\.cmd/);
  assert.ok(!waiting(m), "an explicit script leaves TC and runs at the prompt");
});

test("a program that deletes a file, another or itself, returns to the same panels without it", () => {
  // Delete B:NAME through an FCB, then return.
  const era = (name) => {
    const [n, e] = name.split(".");
    const fcb = [2, ...(n.padEnd(8) + e.padEnd(3)).split("").map((c) => c.charCodeAt(0)), ...new Array(24).fill(0)];
    return Uint8Array.from([0x11, 0x09, 0x01, 0x0e, 0x13, 0xcd, 0x05, 0x00, 0xc9, ...fcb]);
  };
  const m = machine({ b: { "ERA.COM": era("RET.COM"), "SELF.COM": era("SELF.COM") } });
  press(m, KEY.TAB);
  to(m, "ERA.COM");
  away(m);
  assert.ok(rows(m).includes(row(">", "ERA.COM", 128)), "its own name still there");
  press(m, KEY.LEFT, KEY.CTRL);
  for (let i = 0; i < 12; i += 1) {
    assert.ok(!rows(m).some((r) => r.includes("RET.COM")), "RET.COM gone from the list");
    press(m, KEY.DOWN);
  }
  to(m, "SELF.COM");
  away(m);
  assert.equal(rows(m)[0].slice(0, 1), ">", "the cursor on the first file");
  assert.equal(rows(m)[3], " A:SYSTEM    →B:WORK", "the same panels, the right one active");
  press(m, KEY.DOWN);
  for (let i = 0; i < 12; i += 1) {
    assert.ok(!rows(m).some((r) => r.includes("SELF.COM")), "SELF.COM gone from the list");
    press(m, KEY.DOWN);
  }
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("both panels on one drive come back on that drive, and a script runs though a program has its name", () => {
  const m = tcMachine(withTransient(tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "A1.TXT": bytes(128) } },
    { geometry: "G1M", label: "WORK", mount: "B", files: { ...PROGS, "S.CMD": SCRIPT, "S.COM": PROGS["RET.COM"] } },
  ])));
  launch(m, "CMDR B: B:RET.COM");
  const before = m.text(0).length;
  away(m);
  assert.match(m.text(before), /B:WORK>RET\.COM\r\nr\r\nB:WORK>A:CMDR B: B:RET\.COM/);
  assert.ok(rows(m).includes(row(">", "RET.COM", 128)));
  press(m, KEY.TAB);
  assert.equal(rows(m)[3], "→B:WORK       B:WORK", "B: on both");
  to(m, "S.CMD");
  const at = m.text(0).length;
  press(m, KEY.ENTER, undefined, () => m.ready() && /from the script/.test(m.text(at)));
  assert.doesNotMatch(m.text(at), /\nr\r/, "S.COM did not run");
});

test("Ctrl with Enter before the other panel has been shown offers no parameter", () => {
  const m = machine({ a: { "RET.COM": PROGS["RET.COM"] } });
  to(m, "RET.COM");
  commandLine(m);
  assert.equal(rows(m)[1], "RET.COM _".padEnd(20));
  press(m, KEY.ESC);
  quit(m);
});

test("with no shell on the card Enter still runs a program and returns: the ROM splits the line", () => {
  const m = machine({ shell: false });
  press(m, KEY.TAB);
  to(m, "JP0.COM");
  const before = m.text(0).length;
  away(m);
  assert.match(m.text(before), /JP0\.COM\r\nj\r\n[^]*A:CMDR A: B:JP0\.COM/);
  assert.ok(rows(m).includes(row(">", "JP0.COM", 128)));
  quit(m);
  assert.deepEqual(m.violations, []);
});

// MON-3 programs: the ROM loads one at 4000h and starts it under MON3.SVC,
// which has to be in memory already.

const text = (s) => Buffer.from((s + "\x1a").padEnd(Math.ceil((s.length + 1) / 128) * 128, "\x1a"));
const NOTE = text("note\r\n");
const MON3 = Uint8Array.from(await mon3Service(ROOT));
// MON-3's software ID through RST 10h, kept at 7000h, then RET.
const GUEST = Uint8Array.from([0x0e, 0x00, 0xd7, 0x7e, 0x32, 0x00, 0x70, 0xc9]);

/** A machine at its prompt, with MON3.SVC loaded or not, and then Commander. */
function mon3Machine(loaded, a = {}) {
  const m = tcMachine(withTransient(tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "MON3.SVC": MON3, "HERE.MN3": GUEST, ...a } },
    { geometry: "G1M", label: "WORK", mount: "B", files: { "GAME.MN3": GUEST, "NOTE.TXT": NOTE } },
  ])));
  if (loaded) m.command("MON3.SVC");
  launch(m);
  return m;
}

/** Enter on the file under the cursor: how often its first instruction ran, and what was printed. */
function guest(m) {
  const before = m.text(0).length, step = m.step.bind(m);
  let ran = 0;
  m.write(0x7000, 0);
  m.step = () => {
    if (m.pc === 0x4000 && GUEST.every((b, i) => m.read(0x4000 + i) === b)) ran += 1;
    return step();
  };
  away(m);
  m.step = step;
  return { ran, out: m.text(before) };
}

for (const loaded of [true, false]) test(`Enter on an MN3 file ${loaded ? "runs it under MON3.SVC" : "without MON3.SVC shows the ROM's refusal"} and returns with the cursor on it, whatever TC.EXT says`, () => {
  for (const a of [{}, { "TC.EXT": text("MN3=RET.COM $\r\n*=RET.COM $\r\n") }]) {
    const m = mon3Machine(loaded, a);
    for (const [name, drive, line] of [["HERE.MN3", "A:SYSTEM", "A:CMDR A:HERE.MN3 B:"], ["GAME.MN3", "B:WORK", "A:CMDR A: B:GAME.MN3"]]) {
      if (name === "GAME.MN3") press(m, KEY.TAB);
      to(m, name);
      const { ran, out } = guest(m);
      assert.equal(ran, loaded ? 1 : 0, `${name}: ${JSON.stringify(out)}`);
      if (loaded) assert.doesNotMatch(out, /\?/, name);
      else assert.ok(out.includes(`${drive}>${name}\r\nMON3?\r\n`), `${name}: ${JSON.stringify(out)}`);
      assert.ok(out.includes(`${drive}>${line}`), `${name}: ${JSON.stringify(out)}`);
      assert.ok(rows(m).includes(row(">", name, 128)), `${name} under the cursor again`);
    }
    press(m, KEY.TAB);
    assert.equal(rows(m)[3], "→A:SYSTEM     B:WORK", "the same panels");
    quit(m);
    assert.deepEqual(m.violations, []);
  }
});

// The ROM tries COM, SVC, MN3 and CMD in turn for a bare name, so Commander's
// line always has the type.
test("Enter on each of GAME.COM, GAME.SVC, GAME.MN3 and GAME.CMD side by side runs that one", () => {
  const m = tcMachine(withTransient(tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "MON3.SVC": MON3 } },
    { geometry: "G1M", label: "WORK", mount: "B", files: { "GAME.CMD": SCRIPT, "GAME.COM": PROGS["RET.COM"], "GAME.MN3": GUEST, "GAME.SVC": MON3 } },
  ])));
  m.command("MON3.SVC");
  launch(m);
  press(m, KEY.TAB);
  // The program's mark, how often the MN3 file ran, and the script's line, which stays at the prompt.
  for (const [name, com, mn3] of [["GAME.COM", true, 0], ["GAME.MN3", false, 1], ["GAME.SVC", false, 0]]) {
    to(m, name);
    const { ran, out } = guest(m), what = `${name}: ${JSON.stringify(out)}`;
    assert.ok(out.includes(`B:WORK>${name}\r\n`), what);
    assert.doesNotMatch(out, /\?/, what);
    assert.equal(/\r\nr\r\n/.test(out), com, what);
    assert.equal(ran, mn3, what);
    assert.doesNotMatch(out, /from the script/, what);
  }
  to(m, "GAME.CMD");
  const before = m.text(0).length;
  press(m, KEY.ENTER, undefined, () => m.ready() && /from the script/.test(m.text(before)));
  assert.match(m.text(before), /B:WORK>GAME\.CMD\r\n[^]*from the script/);
  assert.doesNotMatch(m.text(before), /\r\nr\r\n/);
  assert.deepEqual(m.violations, []);
});

// Registered applications: TC.EXT on TC's own drive gives a command for a
// file type, each $ the file with its drive.

const EXT = "; comment lines match no type\r\nTXT=RET.COM $ /Q\r\nbas=ret.com $\r\nX=JP0.COM $ $\r\n=BDOS0.COM $\r\nLNG=RET.COM $ 012345678901234567890123456789\r\n";

test("Enter on a data file runs the command TC.EXT gives its type and comes back to the file", () => {
  const b = { "GAME.BAS": NOTE, "Z.X": NOTE, "README": NOTE, "LOCK.TXT": { bytes: NOTE, readOnly: true } };
  for (const [name, line] of [
    ["NOTE.TXT", "RET.COM B:NOTE.TXT /Q\r\nr"],
    ["LOCK.TXT", "RET.COM B:LOCK.TXT /Q\r\nr"],
    ["GAME.BAS", "ret.com B:GAME.BAS\r\nr"], // the line as TC.EXT has it
    ["Z.X", "JP0.COM B:Z.X B:Z.X\r\nj"],
    ["README", "BDOS0.COM B:README\r\nb"],
  ]) {
    const m = machine({ a: { "TC.EXT": text(EXT) }, b });
    press(m, KEY.TAB);
    to(m, name);
    const before = m.text(0).length;
    const t = away(m);
    if (name === "NOTE.TXT") cost("Enter on a registered file and back", t);
    assert.ok(m.text(before).includes(`B:WORK>${line}\r\nB:WORK>A:CMDR A: B:${name}`), `${name}: ${JSON.stringify(m.text(before))}`);
    assert.ok(rows(m).some((r) => r.startsWith(`>${name}`)), `${name} under the cursor again`);
    quit(m);
    assert.deepEqual(m.violations, [], name);
  }
});

test("a type TC.EXT does not list, a longer type, a command too long and TC.EXT itself are edited", () => {
  const m = machine({ a: { "TC.EXT": text(EXT) }, b: { "A.DAT": NOTE, "B.XY": NOTE, "C.LNG": NOTE } });
  press(m, KEY.TAB);
  for (const name of ["A.DAT", "B.XY", "C.LNG"]) {
    to(m, name);
    const before = m.text(0).length;
    press(m, KEY.ENTER, undefined, waiting);
    assert.ok(inEditor(m), `${name}: the editor`);
    assert.equal(m.text(before), "", `${name}: nothing run`);
    press(m, KEY.ESC, undefined, waiting);
  }
  press(m, KEY.TAB);
  to(m, "TC.EXT");
  press(m, KEY.ENTER, undefined, waiting);
  assert.ok(inEditor(m), "TC.EXT in the editor");
  assert.equal(rows(m)[0], "; comment lines matc");
  press(m, KEY.ESC, undefined, waiting);
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("a * line takes every other type, Ctrl with Enter shows the command first and E still edits", () => {
  const m = machine({ a: { "TC.EXT": text("TXT=RET.COM $\r\n*=JP0.COM $\r\n") }, b: { "A.DAT": NOTE } });
  press(m, KEY.TAB);
  to(m, "A.DAT");
  let before = m.text(0).length;
  away(m);
  assert.ok(m.text(before).includes("B:WORK>JP0.COM B:A.DAT\r\nj"), JSON.stringify(m.text(before)));
  to(m, "NOTE.TXT");
  commandLine(m);
  assert.deepEqual(rows(m), ["Run".padEnd(20), "RET.COM B:NOTE.TXT_".padEnd(20), "".padEnd(20), "Enter yes  Esc no".padEnd(20)]);
  m.typeMatrix(" /w");
  m.runUntil(() => waiting(m), 100_000_000, "typed");
  before = m.text(0).length;
  away(m);
  assert.ok(m.text(before).includes("B:WORK>RET.COM B:NOTE.TXT /w\r\nr\r\nB:WORK>A:CMDR A: B:NOTE.TXT"), JSON.stringify(m.text(before)));
  assert.ok(rows(m).some((r) => r.startsWith(">NOTE.TXT")));
  press(m, KEY.EDIT, undefined, waiting);
  assert.ok(inEditor(m), "E edits whatever is registered");
  press(m, KEY.ESC, undefined, waiting);
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("a read-only program runs, and a card read refused while TC.EXT is read falls back to the editor", () => {
  const m = machine({ a: { "TC.EXT": text(EXT) }, b: { "RO.COM": { bytes: PROGS["RET.COM"], readOnly: true } } });
  press(m, KEY.TAB);
  to(m, "RO.COM");
  const before = m.text(0).length;
  away(m);
  assert.ok(m.text(before).includes("B:WORK>RO.COM\r\nr"), JSON.stringify(m.text(before)));
  to(m, "NOTE.TXT");
  const fault = failReads(m, (n) => n === 1);
  const at = m.text(0).length;
  press(m, KEY.ENTER, undefined, waiting);
  fault.heal();
  assert.equal(m.text(at), "", "nothing run");
  assert.ok(inEditor(m), "the editor");
  press(m, KEY.ESC, undefined, waiting);
  to(m, "NOTE.TXT");
  away(m); // the card healed: the command again
  assert.ok(rows(m).some((r) => r.startsWith(">NOTE.TXT")));
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("TC.EXT past 1,024 bytes counts whole lines only, an empty command edits and a tab is a space", () => {
  // The TXT line starts before byte 1,024 and ends after it; BAS ends exactly there.
  const fill = (n) => "; filler line\r\n".repeat(80).slice(0, n - 2) + "\r\n";
  const cut = fill(1024 - 8) + "TXT=RET.COM $\r\nDAT=JP0.COM $\r\n";
  const exact = fill(1024 - 15) + "BAS=RET.COM $\r\nDAT=JP0.COM $\r\n";
  assert.equal(cut.indexOf("TXT="), 1016);
  assert.equal(exact.indexOf("DAT="), 1024);
  const none = "x".repeat(1100); // no line end at all
  for (const [ext, name, runs] of [
    [cut, "NOTE.TXT", null], [cut, "A.DAT", null],
    [exact, "GAME.BAS", "RET.COM B:GAME.BAS\r\nr"], [exact, "A.DAT", null],
    [none, "NOTE.TXT", null],
    ["TXT=\r\nDAT=RET.COM\t$\r\n", "NOTE.TXT", null],
    ["TXT=\r\nDAT=RET.COM\t$\r\n", "A.DAT", "RET.COM B:A.DAT\r\nr"],
    ["TXT= \t \r\n*=RET.COM $\r\n", "NOTE.TXT", null], // blanks alone are no command, and the line still takes its type
    ["DAT= \tRET.COM $\r\n", "A.DAT", "RET.COM B:A.DAT\r\nr"], // blanks before the command are dropped
    ["DAT=JP0.COM $", "A.DAT", "JP0.COM B:A.DAT\r\nj"], // no line end, and the text's own 1Ah
    ["", "NOTE.TXT", null],
  ]) {
    const m = machine({ a: { "TC.EXT": text(ext) }, b: { "A.DAT": NOTE, "GAME.BAS": NOTE } });
    press(m, KEY.TAB);
    to(m, name);
    const before = m.text(0).length;
    const what = `${name} with ${JSON.stringify(ext.slice(-30))}`;
    if (runs) {
      away(m);
      assert.ok(m.text(before).includes(`B:WORK>${runs}`), `${what}: ${JSON.stringify(m.text(before))}`);
    } else {
      press(m, KEY.ENTER, undefined, waiting);
      assert.ok(inEditor(m), `${what}: the editor`);
      assert.equal(m.text(before), "", `${what}: nothing run`);
      press(m, KEY.ESC, undefined, waiting);
    }
    quit(m);
    assert.deepEqual(m.violations, [], what);
  }
});
