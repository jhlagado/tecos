// The starter card's volumes, file for file (KD-527): SYSTEM, ASM and BASIC
// each hold the core set and their own files, WORK holds none, nothing on
// the card is compiled from a source the card ships, and every file is
// source, a program or a service, CAVERNS.TXT, the adventure's rules and
// commands, aside. CMDR, TED and TAS are the exception KD-537 makes: each
// holds the source of a program on A:, and no program. Their full rebuild on
// the card is tools/source-volumes-check.mjs, run for a release. Each volume's
// workflows run where its files are: TAS SAMPLE on SYSTEM and ASM and TAS then
// SNAKE9.MN3 on ASM. LIVE HELLO, BASEC BOUNCE and BASEC CAVERNS have their own
// tests (test/starter.test.mjs, test/caverns.test.mjs). Emulator evidence;
// external files are pinned in test/inputs.json.

import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync, readdirSync } from "node:fs";
import { resolve } from "node:path";
import { test } from "node:test";
import assert from "node:assert/strict";
import { ROOT, boot, starterOn, volume } from "./lib/fixtures.mjs";
import { BASE, BASEC, BOUNCE, LIFE, RTL } from "./lib/basec.mjs";
import { check } from "./lib/inputs.mjs";
import { lcdRows, runFor } from "./lib/mon3.mjs";
import { parseContainer } from "../tools/lib/container.mjs";

const PINS = [BASEC, RTL, BASE, BOUNCE, LIFE];
const skip = PINS.find((p) => p.skip)?.skip ?? false;

const CORE = ["STARTUP.CMD", "HELP.COM", "SHELL.COM", "VDP.SVC", "GLCD.SVC", "MON3.SVC", "TAS.COM", "TED.COM", "CMDR.COM", "LIVE.SVC", "LIVEED.SVC", "LIVEOV1.SVC", "LIVEOV2.SVC", "LIVEOV3.SVC", "LIVEOV4.SVC", "LIVEDBG.SVC", "LIVEIDX.SVC", "LIVEDSK.SVC", "LIVESAV.SVC", "LIVE.HLP", "LIVEX.COM"];
const OWN = {
  SYSTEM: ["SAMPLE.ASM", "DIGTONE.INC", "HELLO.COM", "HELLO.TBG"],
  WORK: null,
  ASM: ["SAMPLE.ASM", "DIGTONE.INC", "DEMO.ASM", "RTC.INC", "LIFE.ASM", "HELLO3.ASM", "M3DEMO.ASM", "SNAKE9.ASM"],
  BASIC: ["BASE.COM", "BASEC.COM", "BASEC.RTL", "TIMES.BAS", "LIFE.BAS", "BOUNCE.BAS", "CAVERNS.BAS", "CAVERNS.TXT"],
};
const SOURCE = { CMDR: "apps/cmdr/src", TED: "apps/ted/src", TAS: "apps/tas/src" };
// Each source file by its name on the card, with the path it comes from.
const sourcesOf = (label) => new Map([
  ...readdirSync(resolve(ROOT, SOURCE[label])).filter((n) => n !== "editor-symbols.json").map((n) => [n.toUpperCase(), `${SOURCE[label]}/${n}`]),
  ...(label === "CMDR" ? [["ABI.INC", "src/abi.inc"]] : []),
]);

// Each kind of file the card may hold, by type. STARTUP.CMD is the shell's
// source of commands, a TBG the program's debug record from TAS, and
// LIVE.HLP the help that LIVEDBG.SVC shows.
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

test("each volume holds exactly the core set and its own files, WORK none and a source volume its sources and BUILD.CMD", { skip, timeout: 300_000 }, () => {
  PINS.forEach(check);
  const image = starter();
  assert.deepEqual(labels(image), [...Object.keys(OWN), ...Object.keys(SOURCE)], "the volumes, in order");
  for (const [label, own] of Object.entries(OWN)) {
    assert.deepEqual(names(image, label), own === null ? [] : [...CORE, ...own].sort(), `${label}'s directory`);
  }
  for (const label of Object.keys(SOURCE)) {
    assert.deepEqual(names(image, label), [...sourcesOf(label).keys(), "BUILD.CMD"].sort(), `${label}'s directory`);
  }
});

const text = (image, label, name) => Buffer.from(volume(image, label).read(name)).toString("latin1").split("\x1a", 1)[0];

test("each source volume's files are the utility's own sources with CR LF, and its BUILD.CMD names A:'s TAS and the shipped program's hash", { skip, timeout: 300_000 }, () => {
  PINS.forEach(check);
  const image = starter();
  const { revision } = JSON.parse(readFileSync(resolve(ROOT, "dist/starter.recipe.json"), "utf8"));
  for (const [label, entry] of [["CMDR", "TC"], ["TED", "TED"], ["TAS", "TAS"]]) {
    for (const [name, path] of sourcesOf(label)) {
      assert.ok(text(image, label, name) === readFileSync(resolve(ROOT, path), "latin1").replace(/\n/g, "\r\n"), `${label}:${name} is ${path}`);
    }
    const lines = text(image, label, "BUILD.CMD").trimEnd().split("\r\n");
    assert.deepEqual(lines.filter((l) => !l.startsWith(";")), [`A:TAS ${entry} ${label}.COM`], "one command");
    assert.ok(lines[0].endsWith(`starter ${revision}`), "the starter's revision");
    const shipped = readFileSync(resolve(ROOT, `dist/files/${label}.COM`));
    const hash = createHash("sha256").update(shipped).digest("hex");
    assert.ok(lines.map((l) => l.slice(2)).join("").includes(hash), `${label}.COM's SHA-256`);
    assert.ok(lines.some((l) => l.endsWith(` ${shipped.length}`)), `${label}.COM's length in bytes`);
  }
});

/** What a source volume of IMAGE holds that isn't source, as LABEL:NAME. */
const notSource = (image) => Object.keys(SOURCE).flatMap((label) =>
  names(image, label).filter((n) => KIND[n.split(".")[1]] !== "source").map((n) => `${label}:${n}`));

test("no source volume ships a program, and one added to any of them is caught", { skip, timeout: 300_000 }, () => {
  PINS.forEach(check);
  assert.deepEqual(notSource(starter()), []);
  for (const label of Object.keys(SOURCE)) {
    for (const type of ["COM", "SVC", "HLP", "RTL"]) {
      const image = Uint8Array.from(starter());
      volume(image, label).write(`${label}.${type}`, Uint8Array.of(0xc9));
      assert.deepEqual(notSource(image), [`${label}:${label}.${type}`]);
    }
  }
});

// The short half of the source volumes' check: a source that can't build.
// TAS stops on its first line, so this takes seconds where a build takes minutes.
test("a source volume mounts by name on C:, and BUILD on a source with an unknown instruction shows the error and leaves the old program", { skip, timeout: 300_000 }, () => {
  PINS.forEach(check);
  const image = Uint8Array.from(starter());
  const ted = volume(image, "TED");
  const old = Buffer.alloc(1024, 0x5a);
  ted.write("TED.COM", old);
  ted.write("TED.ASM", Buffer.from(`  frob a\r\n${text(image, "TED", "TED.ASM")}\x1a`, "latin1"));
  const m = boot(image);
  assert.match(m.command("CD C:TED"), /A:SYSTEM>$/);
  assert.match(m.command("C:"), /C:TED>$/);
  // The script's own prompt comes first, so the end is the prompt after the error.
  m.command("BUILD", { prompt: /A:TAS TED TED\.COM\r\n[\s\S]*TED\.ASM:1:3: unknown instruction[\s\S]*\r\nC:TED>$/, maxCycles: 400_000_000 });
  assert.ok(old.equals(Buffer.from(volume(image, "TED").read("TED.COM"))), "the old TED.COM");
  assert.deepEqual(m.violations, []);
});

test("no file on the card is other than source, a program or a service, CAVERNS.TXT aside, and none is compiled from a source the card ships, but for the source volumes", { skip, timeout: 300_000 }, () => {
  PINS.forEach(check);
  const image = starter();
  const sources = new Set();
  for (const label of labels(image)) {
    for (const name of names(image, label)) {
      if (/\.(ASM|BAS)$/.test(name) && !SOURCE[label]) sources.add(stem(name));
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

test("on ASM, TAS SNAKE9 SNAKE9.MN3 builds Snake9, and MON3.SVC then SNAKE9.MN3 plays it on the 8x8 display", { skip, timeout: 1_800_000 }, () => {
  PINS.forEach(check);
  const image = starterOn("ASM", Uint8Array.from(starter()));
  const m = boot(image);
  assert.match(m.command("TAS SNAKE9 SNAKE9.MN3", { maxCycles: 3_000_000_000 }), /SNAKE9\.MN3 written/, "TAS builds the game");
  assert.ok(names(image, "A").includes("SNAKE9.MN3"), "SNAKE9.MN3 on ASM");
  assert.match(m.command("MON3.SVC"), /A:ASM>$/, "the standalone service installs");
  let rgb = 0;
  const write = m.cpu.hardware.ioWrite;
  m.cpu.hardware.ioWrite = (port, value) => {
    if (RGB.has(port & 0xff)) rgb += 1;
    write(port, value);
  };
  const from = m.output.length;
  m.type("SNAKE9.MN3\r");
  m.runUntilChecked(() => /Tutankhamen's Snake/.test(lcdRows(m).join(" | ")), 400_000_000, "Snake9's title on the LCD");
  runFor(m, 8_000_000);
  assert.ok(rgb > 4096, `the game drives the 8x8 display: ${rgb} writes`);
  assert.doesNotMatch(m.text(from), /\?\r\n|not found|error/i, "the ROM found and ran it");
  assert.deepEqual(m.violations, []);
});
