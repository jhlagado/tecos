// KG-TC6: what happens around Commander's launch and return when the
// program or the line does something else: Ctrl+C, a BDOS error, TED, a
// program that submits its own line, a startup script, a conditional piece,
// a read-only system volume, a volume changed by the line and a resident
// service. Each test says whether Commander comes back and shows the disk
// and the prompt are sound when it does not. Emulator evidence on the LCD
// with the matrix keyboard.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { KEY, bytes, enter, launch, press, quit, rows, tcCard, tcMachine, waiting } from "./lib/cmdr.mjs";
import { withTransient } from "./lib/transient.mjs";
import { service, volume } from "./lib/fixtures.mjs";
import { TED } from "./lib/apps.mjs";

const z = (s) => [...s].map((c) => c.charCodeAt(0));
const row = (mark, name, size) => `${mark}${name.padEnd(12)} ${String(size).padStart(6)}`;
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const PROGS = {
  "RET.COM": Uint8Array.from([0x1e, 0x72, 0x0e, 0x02, 0xcd, 0x05, 0x00, 0xc9]), // prints r
  "LINE.COM": Uint8Array.from([0x11, 0x09, 0x01, 0x0e, 0x0a, 0xcd, 0x05, 0x00, 0xc9, 0x10, 0x00, ...new Array(16).fill(0)]), // reads a line
  "SEL.COM": Uint8Array.from([0x1e, 0x03, 0x0e, 0x0e, 0xcd, 0x05, 0x00, 0xc9]), // selects D:, which is not mounted
  "CHAIN.COM": Uint8Array.from([0x11, 0x0d, 0x01, 0x0e, 0x1a, 0xcd, 0x05, 0x00, 0x0e, 0x2f, 0xcd, 0x05, 0x00, ...z("ECHO CHAINED"), 0]), // function 47
  "FAIL.COM": Uint8Array.from([0x11, 0x00, 0xff, 0x0e, 0x6c, 0xcd, 0x05, 0x00, 0xc9]), // return code FF00h
};
/** The resident pages, lowest first. */
function owners(m) {
  const out = [];
  for (let p = m.read(m.sym("SVCHEAD")); p; p = m.read((p << 8) + 8)) out.push({ page: p, name: String.fromCharCode(...Array.from({ length: 8 }, (_, i) => m.read((p << 8) + 17 + i))).trim() });
  return out;
}

const NOTE = Buffer.from("note\r\n\x1a".padEnd(128, "\x1a"));

function card({ a = {}, avol = {}, shell = true } = {}) {
  const image = tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "A1.TXT": bytes(128), ...a }, ...avol },
    { geometry: "G1M", label: "WORK", mount: "B", files: { ...PROGS, "NOTE.TXT": NOTE } },
    { geometry: "G1M", label: "MORE", mount: "-", files: {} },
  ]);
  volume(image, "MORE").write("OTHER.TXT", NOTE);
  return shell ? withTransient(image) : image;
}

function machine(opt) {
  const m = tcMachine(card(opt));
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
  press(m, key, undefined, () => m.cycles - from > 2_000_000 && waiting(m));
}

/** Ctrl+Enter opens the command line. */
function commandLine(m) {
  press(m, KEY.ENTER, KEY.CTRL, waiting);
}
/** Run until the prompt waits and Commander does not. */
function prompt(m, what) {
  const from = m.cycles;
  m.runUntil(() => m.cycles - from > 3_000_000 && m.ready(), 400_000_000, what);
  assert.ok(!waiting(m), `${what}: Commander is not running`);
}

/** The prompt still takes a line, and Commander starts again from it. */
function sound(m) {
  const before = m.text(0).length;
  enter(m, "ECHO still here");
  m.runUntil(() => /still here\r\n[A-P]:\w*>$/.test(m.text(before)), 100_000_000, "ECHO at the prompt");
  launch(m, "A:CMDR");
  assert.equal(rows(m)[3], "→B:WORK     A:SYSTEM", "Commander again, from the program's drive");
  assert.equal(rows(m)[0], row(">", "RET.COM", 128), "and the drive reads");
  press(m, KEY.TAB);
  assert.match(rows(m)[0], /^>[A-Z0-9]+\.[A-Z]+ +\d+$/, "the system volume reads too");
  quit(m);
  assert.deepEqual(m.violations, []);
}

test("a BDOS error in a program waits for a key and ends the line at the prompt", () => {
  const m = machine();
  press(m, KEY.TAB);
  to(m, "SEL.COM");
  const before = m.text(0).length;
  press(m, KEY.ENTER, undefined, () => /Bdos Err On D: Select/.test(m.text(before)) && m.waitingForInput());
  m.typeMatrix(" ");
  prompt(m, "the select error");
  assert.match(m.text(before), /Select\r\nB:WORK>$/);
  sound(m);
});

test("TED opens a file by TC.EXT and by Ctrl with Enter on TED.COM, and Ctrl+Q returns to Commander", () => {
  const ted = new Uint8Array(readFileSync(TED.path));
  const m = machine({ a: { "TED.COM": ted, "TC.EXT": Buffer.from("TXT=TED $\r\n\x1a".padEnd(128, "\x1a")) } });
  const inTed = () => m.waitingForInput() && rows(m)[0].startsWith("note") && /^NOTE +F1 Help/.test(rows(m)[3]);
  const out = () => {
    const from = m.cycles;
    m.typeMatrix("\x11", 4_000_000_000);
    m.runUntil(() => m.cycles - from > 2_000_000 && waiting(m), 400_000_000, "Commander after TED");
  };
  press(m, KEY.TAB);
  to(m, "NOTE.TXT");
  let before = m.text(0).length;
  press(m, KEY.ENTER, undefined, inTed);
  assert.match(m.text(before), /B:WORK>TED B:NOTE\.TXT\r\n/, "TC.EXT's command with the file");
  out();
  assert.match(m.text(before), /B:WORK>A:CMDR A: B:NOTE\.TXT\r\n/);
  assert.ok(rows(m).includes(row(">", "NOTE.TXT", 128)), "the cursor on the file again");

  press(m, KEY.TAB); // the left panel, with NOTE.TXT under the right one's cursor
  to(m, "TED.COM");
  commandLine(m);
  assert.equal(rows(m)[1], "TED.COM B:NOTE.TXT_".padEnd(20));
  before = m.text(0).length;
  press(m, KEY.ENTER, undefined, inTed);
  assert.match(m.text(before), /A:SYSTEM>TED\.COM B:NOTE\.TXT\r\n/);
  out();
  assert.match(m.text(before), /A:SYSTEM>A:CMDR A:TED\.COM B:\r\n/);
  assert.ok(rows(m).some((r) => r.startsWith(">TED.COM")), "the cursor on TED.COM again");
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("an & piece typed after the program runs only when it succeeds, a ! piece always, and Commander returns each time", () => {
  const m = machine();
  press(m, KEY.TAB);
  for (const [name, tail, shown] of [
    ["RET.COM", " &echo yes", /RET\.COM\r\nr\r\nB:WORK>echo yes\r\nyes\r\nB:WORK>A:CMDR A: B:RET\.COM\r\n$/],
    ["FAIL.COM", " &echo no", /B:WORK>FAIL\.COM\r\nB:WORK>A:CMDR A: B:FAIL\.COM\r\n$/],
    ["FAIL.COM", " !echo always", /B:WORK>FAIL\.COM\r\nB:WORK>echo always\r\nalways\r\nB:WORK>A:CMDR A: B:FAIL\.COM\r\n$/],
  ]) {
    to(m, name);
    commandLine(m);
    m.typeMatrix("\b".repeat(rows(m)[1].indexOf("_") - name.length) + tail);
    m.runUntil(() => waiting(m), 100_000_000, "the line typed");
    assert.equal(rows(m)[1] + rows(m)[2], `${name}${tail}_`.padEnd(40));
    const before = m.text(0).length;
    away(m);
    assert.match(m.text(before), shown, `${name}${tail}`);
    assert.ok(rows(m).includes(row(">", name, 128)), `${name} under the cursor again`);
  }
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("a line that puts another volume on the panel's drive returns to that volume with the cursor on its first file", () => {
  const m = machine();
  press(m, KEY.TAB);
  to(m, "RET.COM");
  commandLine(m);
  m.typeMatrix("\b".repeat(rows(m)[1].indexOf("_") - "RET.COM".length) + " !cd b:more");
  m.runUntil(() => waiting(m), 100_000_000, "the line typed");
  const before = m.text(0).length;
  away(m);
  assert.match(m.text(before), /B:WORK>cd b:more\r\nB:MORE>A:CMDR A: B:RET\.COM\r\n$/);
  assert.deepEqual(rows(m), [row(">", "OTHER.TXT", 128), " ".repeat(20), " ".repeat(20), " A:SYSTEM    →B:MORE"]);
  press(m, KEY.TAB);
  assert.ok(rows(m).some((r) => r.startsWith(">A1.TXT") || r.startsWith(">CMDR.COM") || r.startsWith(">SHELL.COM")), "the left panel lists the system volume");
  quit(m);
  assert.deepEqual(m.violations, []);
});

test("Enter loads a selected .SVC on the active drive and returns to the same file", async () => {
  const image = card();
  const body = await service("res");
  const work = volume(image, "WORK");
  work.write("RES.SVC", body);
  work.write("RES.COM", PROGS["RET.COM"]);
  const m = tcMachine(image);
  launch(m);
  const top = word(m, 6);
  press(m, KEY.TAB);
  to(m, "RES.SVC");
  const before = m.text(0).length;
  away(m);
  assert.match(m.text(before), /B:WORK>RES\.SVC\r\n[^]*B:WORK>A:CMDR A: B:RES\.SVC\r\n/);
  assert.ok(rows(m).includes(row(">", "RES.SVC", Math.ceil(body.length / 128) * 128)));
  assert.equal(word(m, 6), (top & 0xff00) - 0x100, "the service has taken a resident page");
  assert.deepEqual(owners(m), [{ page: word(m, 6) >> 8, name: "RES" }]);
  quit(m);
  assert.deepEqual(m.violations, []);
});
