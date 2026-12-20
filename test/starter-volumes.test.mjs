// The starter card's volumes, file for file (KD-527): SYSTEM, ASM and BASIC
// each hold the core set and their own files, WORK holds none, nothing on
// the card is compiled from a source the card ships, and every file is
// source, a program or a service, CAVERNS.TXT, the adventure's rules and
// commands, aside. Each volume's workflows run where its files are: TAS
// SAMPLE on SYSTEM and ASM, TAS then MRUN for SNAKE9 on ASM, and TED's
// build key on BASIC. LIVE HELLO, BAZC BOUNCE and BAZC CAVERNS have their
// own tests (test/starter.test.mjs, test/caverns.test.mjs). Emulator
// evidence; external programs are pinned in test/inputs.json.

import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { test } from "node:test";
import assert from "node:assert/strict";
import { ROOT, boot, fnPress, starterOn, volume } from "./lib/fixtures.mjs";
import { check, pinned } from "./lib/inputs.mjs";
import { lcdRows, runFor } from "./lib/mon3.mjs";
import { parseContainer } from "../tools/lib/container.mjs";

const PINS = ["TED.COM", "LIVE TAS.COM", "BAZC.COM", "BAZC.RTL", "BAZ.COM", "BOUNCE.BAS", "LIFE.BAS", "MON3.SVC", "MRUN.COM"].map(pinned);
const skip = PINS.find((p) => p.skip)?.skip ?? false;

const CORE = ["STARTUP.CMD", "SHELL.COM", "VDP.SVC", "GLCD.SVC", "MON3.SVC", "MRUN.COM", "TAS.COM", "TED.COM", "CMDR.COM", "LIVE.SVC", "LIVEED.SVC", "LIVEDBG.SVC", "LIVEDSK.SVC", "LIVEDBG.HLP", "LIVEX.COM"];
const OWN = {
  SYSTEM: ["SAMPLE.ASM", "DIGTONE.INC", "HELLO.COM", "HELLO.TBG"],
  WORK: null,
  ASM: ["SAMPLE.ASM", "DIGTONE.INC", "DEMO.ASM", "RTC.INC", "LIFE.ASM", "HELLO3.ASM", "M3DEMO.ASM", "SNAKE9.ASM"],
  BASIC: ["BAZ.COM", "BAZC.COM", "BAZC.RTL", "TIMES.BAS", "LIFE.BAS", "BOUNCE.BAS", "CAVERNS.BAS", "CAVERNS.TXT"],
};

// Each kind of file the card may hold, by type. STARTUP.CMD is the shell's
// source of commands, a TBG the program's debug record from TAS, and
// LIVEDBG.HLP the help that LIVEDBG.SVC shows.
const KIND = {
  ASM: "source", INC: "source", BAS: "source", CMD: "source",
  COM: "program", BIN: "program", TBG: "program", RTL: "program",
  SVC: "service", HLP: "service",
};
const EXCEPTIONS = ["CAVERNS.TXT"];

let card;
/** The starter card, built once by tools/media.mjs. */
function starter() {
  if (!card) {
    execFileSync(process.execPath, ["tools/media.mjs"], { cwd: ROOT, stdio: "ignore" });
    card = new Uint8Array(readFileSync(resolve(ROOT, "dist/starter.img")));
  }
  return card;
}
const names = (image, label) => volume(image, label).list().map((f) => f.name).sort();
const labels = (image) => parseContainer(image).volumes.map((v) => v.label);
const stem = (name) => name.split(".")[0];

test("each volume holds exactly the core set and its own files, WORK none", { skip, timeout: 300_000 }, () => {
  PINS.forEach(check);
  const image = starter();
  assert.deepEqual(labels(image), Object.keys(OWN), "the four volumes, in order");
  for (const [label, own] of Object.entries(OWN)) {
    assert.deepEqual(names(image, label), own === null ? [] : [...CORE, ...own].sort(), `${label}'s directory`);
  }
});

test("no file on the card is other than source, a program or a service, CAVERNS.TXT aside, and none is compiled from a source the card ships", { skip, timeout: 300_000 }, () => {
  PINS.forEach(check);
  const image = starter();
  const sources = new Set();
  for (const label of labels(image)) {
    for (const name of names(image, label)) {
      if (/\.(ASM|BAS)$/.test(name)) sources.add(stem(name));
      if (EXCEPTIONS.includes(name)) continue;
      assert.ok(KIND[name.split(".")[1]], `${label}:${name} is source, a program or a service`);
    }
  }
  for (const label of labels(image)) {
    for (const name of names(image, label)) {
      if (/\.(COM|BIN)$/.test(name)) assert.ok(!sources.has(stem(name)), `${label}:${name} is built from ${stem(name)}'s source on the card`);
    }
  }
});

/** LINE typed on the matrix, run until DONE holds of the screen's rows; the rows. */
function run(m, line, done, what, cycles = 3_000_000_000) {
  const screen = () => m.screen().map((l) => l.trimEnd());
  m.typeMatrix(`${line}\r`);
  m.runUntilChecked(() => done(screen()), cycles, what);
  return screen();
}

for (const label of ["SYSTEM", "ASM"]) {
  test(`on ${label}, TAS SAMPLE builds SAMPLE, which runs and returns to the prompt`, { skip, timeout: 900_000 }, () => {
    PINS.forEach(check);
    const image = starterOn(label, Uint8Array.from(starter()));
    const m = boot(image, { tms: true, matrix: true });
    run(m, "tas sample", (s) => m.ready() && s.some((l) => /^SAMPLE\.COM written/.test(l)), "TAS's build");
    const s = run(m, "sample", (s) => m.ready() && s.includes("Back to the prompt."), "SAMPLE's run", 400_000_000);
    assert.match(s.join("\n"), new RegExp(`Hello from Tecos\\.\\nScreen: \\d+ by \\d+\\nBack to the prompt\\.\\n\\nA:${label}>`));
    assert.deepEqual(m.violations, []);
  });
}

// The 8x8 display's ports: row select, red, green and blue.
const RGB = new Set([0x05, 0x06, 0xf8, 0xf9]);

test("on ASM, TAS SNAKE9 SNAKE9.BIN builds Snake9, and MON3.SVC then MRUN SNAKE9.BIN plays it on the 8x8 display", { skip, timeout: 1_800_000 }, () => {
  PINS.forEach(check);
  const image = starterOn("ASM", Uint8Array.from(starter()));
  const m = boot(image);
  assert.match(m.command("TAS SNAKE9 SNAKE9.BIN", { maxCycles: 3_000_000_000 }), /SNAKE9\.BIN written/, "TAS builds the game");
  assert.ok(names(image, "A").includes("SNAKE9.BIN"), "SNAKE9.BIN on ASM");
  assert.match(m.command("MON3.SVC"), /A:ASM>$/, "the standalone service installs");
  let rgb = 0;
  const write = m.cpu.hardware.ioWrite;
  m.cpu.hardware.ioWrite = (port, value) => {
    if (RGB.has(port & 0xff)) rgb += 1;
    write(port, value);
  };
  const from = m.output.length;
  m.type("MRUN SNAKE9.BIN\r");
  m.runUntilChecked(() => /Tutankhamen's Snake/.test(lcdRows(m).join(" | ")), 400_000_000, "Snake9's title on the LCD");
  runFor(m, 8_000_000);
  assert.ok(rgb > 4096, `the game drives the 8x8 display: ${rgb} writes`);
  assert.doesNotMatch(m.text(from), /\?\r\n|not found|error/i, "MRUN found and ran it");
  assert.deepEqual(m.violations, []);
});

test("on BASIC, TED TIMES.BAS and its build key, F9, build TIMES.COM with BAZC and come back to TED", { skip, timeout: 900_000 }, () => {
  PINS.forEach(check);
  const image = starterOn("BASIC", Uint8Array.from(starter()));
  const m = boot(image, { tms: true, matrix: true });
  const status = () => m.screen()[23];
  const keys = (s, what, done) => {
    m.enqueueInput(s, "matrix");
    m.runUntilChecked(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && done()), 100_000_000, what);
  };
  keys("ted times.bas\r", "TED", () => /TED +TIMES\.BAS/.test(status()));
  const mark = m.output.length;
  fnPress(m, 9);
  keys("", "the build's return", () => /TED\r\n/.test(m.text(mark)) && /TED\.PRJ: TIMES\.BAS/.test(status()));
  assert.match(m.text(mark), /A:BASIC>A:BAZC TIMES\.BAS\r\n(?:[|\/\\-]\x08)*COM written\r\n/, "BAZC from BASIC");
  assert.ok(names(image, "A").includes("TIMES.COM"), "TIMES.COM on BASIC");
  assert.ok(!names(image, "A").includes("TED.ERR"), "no TED.ERR");
  keys("\x11", "the prompt", () => /A:BASIC>$/.test(m.text(mark)));
  assert.deepEqual(m.violations, []);
});
