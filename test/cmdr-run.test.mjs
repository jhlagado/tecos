// KG-TC6: Commander's launch and return. Enter on a .COM or .CMD file
// hands the ROM one line through function 47 with the panel's drive made
// current. A program returns to Commander with the cursor on the program.
// A script runs at the prompt. Ctrl with Enter shows the line first with
// the other panel's file as its parameter. Enter on a data file edits it. These
// tests run with SHELL.COM selected and, once, at the ROM's own prompt. The
// ROM splits the line at each "!". Emulator evidence on the LCD with the matrix keyboard.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, bytes, inEditor, launch, measure, press, quit, rows, tcCard, tcMachine, waiting } from "./lib/cmdr.mjs";
import { ROOT } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";
import { mon3Service } from "../tools/lib/mon3.mjs";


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

// MON-3 programs: the ROM loads one at 4000h and starts it under MON3.SVC,
// which has to be in memory already.

const text = (s) => Buffer.from((s + "\x1a").padEnd(Math.ceil((s.length + 1) / 128) * 128, "\x1a"));
const NOTE = text("note\r\n");
const MON3 = Uint8Array.from(await mon3Service(ROOT));
// MON-3's software ID through RST 10h, kept at 7000h, then RET.
const GUEST = Uint8Array.from([0x0e, 0x00, 0xd7, 0x7e, 0x32, 0x00, 0x70, 0xc9]);

/** A machine at its prompt, with MON3.SVC loaded or not, and then Commander. */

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
