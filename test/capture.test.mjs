// tools/capture.mjs, the book's capture tool: "@press X" sends a key with no
// wait for a prompt (KB-25), so a line can be built a key at a time, and
// "@fn D" and "@arrow KEYS" press the matrix's Fn chords and arrow keys.

import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, VDP_SVC, program, standardCard, startupFile, volume } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";

test("capture follows named prompts after a drive change and CD A:, then BASIC's own startup after reset", () => {
  const out = execFileSync(process.execPath, [resolve(ROOT, "tools/capture.mjs"), "--", "B:", "A:", "CD A:BASIC", "@reset"], { encoding: "utf8", timeout: 120_000 });
  assert.match(out, /B:WORK>A:/);
  assert.match(out, /A:BASIC>\n/);
  assert.match(out, /A: BASIC *\n[^]*A:BASIC>SHELL\.COM\n[^]*A:BASIC>\n$/, "the reset keeps BASIC on A:, whose STARTUP.CMD starts the transient shell");
});

test("@press sends a key and goes on without a prompt: D, I, R, then Return run DIR (KB-25)", () => {
  const dir = mkdtempSync(resolve(ROOT, "build/capture-"));
  const card = resolve(dir, "card.img");
  writeFileSync(card, withTransient(standardCard())); // DIR is the transient shell's
  const out = execFileSync(process.execPath, [resolve(ROOT, "tools/capture.mjs"), "--rom", resolve(ROOT, "build/tecos/tecos.rom"), "--card", card, "--", "@press D", "@press I", "@press R", "^M"], { encoding: "utf8" });
  rmSync(dir, { recursive: true });
  assert.match(out, /A(:\S*)?>DIR\n/, "the three keys made one line");
  assert.match(out, /A(:\S*)?>DIR\n\nSHELL\.COM +\d+\nSTARTUP\.CMD +\d+\n2 files, \d+ bytes\n\d+ free on A:SYSTEM\nA(:\S*)?>\n$/, "and Return ran it, on a card of the shell alone");
  assert.doesNotMatch(out, /@PRESS/i);
});

test("@fn and @arrow press the matrix's Fn chords and arrow keys: F1 and Left reach a program, Up recalls a line", async () => {
  const dir = mkdtempSync(resolve(ROOT, "build/capture-"));
  const card = resolve(dir, "card.img");
  const image = standardCard();
  volume(image, "A").write("KEYS.COM", (await program("keys")).bytes);
  volume(image, "A").write("VDP.SVC", VDP_SVC); // the VDP board's console
  volume(image, "A").write("STARTUP.CMD", startupFile("VDP.SVC"));
  writeFileSync(card, image);
  const run = (...lines) => execFileSync(process.execPath, [resolve(ROOT, "tools/capture.mjs"), "--rom", resolve(ROOT, "build/tecos/tecos.rom"), "--card", card, "--board", "vdp", "--", ...lines], { encoding: "utf8", timeout: 120_000 });
  const keys = run("@start KEYS", "@fn 1", "@arrow L", "@run 20");
  const history = run("ECHO ONE", "@arrow U", "^M");
  rmSync(dir, { recursive: true });
  assert.match(keys, /1B 4F 50 1B 5B 44 /, "F1 as ESC O P, then Left as ESC [ D, from Fn+1 and the Left key");
  assert.match(history, /A(:\S*)?>ECHO ONE\nONE\n[^]*A(:\S*)?>ECHO ONE\nONE\n/, "Up brings ECHO ONE back, and Return runs it again");
  assert.throws(() => execFileSync(process.execPath, [resolve(ROOT, "tools/capture.mjs"), "--", "@fn 1"], { encoding: "utf8", stdio: "pipe", timeout: 120_000 }), /matrix keyboard needs --board vdp, both, glcd or lcd/);
});

test("@fn, @arrow and @press reach a program that reads the matrix itself, each key going down and coming up", async () => {
  // MATRIX.COM polls port FEh and prints a key's number as it goes down (+)
  // and comes up (-): Fn is 02h, 8 is 1Bh, Down 04h and r 35h.
  const dir = mkdtempSync(resolve(ROOT, "build/capture-"));
  const card = resolve(dir, "card.img");
  const image = standardCard();
  volume(image, "A").write("MATRIX.COM", (await program("matrix")).bytes);
  volume(image, "A").write("VDP.SVC", VDP_SVC); // the VDP board's console
  volume(image, "A").write("STARTUP.CMD", startupFile("VDP.SVC"));
  writeFileSync(card, image);
  const out = execFileSync(process.execPath, [resolve(ROOT, "tools/capture.mjs"), "--rom", resolve(ROOT, "build/tecos/tecos.rom"), "--card", card, "--board", "vdp", "--", "@start MATRIX", "@fn 8", "@arrow D", "@press r", "@run 20"], { encoding: "utf8", timeout: 120_000 });
  rmSync(dir, { recursive: true });
  assert.match(out, /MATRIX\n\+02 \+1B -02 -1B \+04 -04 \+35 -35 \n/, "Fn with 8 held together and released, then Down, then r, each released before the next");
});

test("@arrow delivers the whole sequence while TED redraws (LBD-12)", (t) => {
  const dir = mkdtempSync(resolve(ROOT, "build/capture-"));
  t.after(() => rmSync(dir, { recursive: true }));
  const card = resolve(dir, "card.img");
  const image = new Uint8Array(readFileSync(resolve(ROOT, "dist/starter.img")));
  const lines = [
    "  org $0100", "", "; Print one line to the console.",
    "; Takes nothing. Returns to the CCP.", "; Changes AF, BC, DE and HL.",
    "", "START:", "  ld de,MSG      ; Text for BDOS.", "  ld c,9         ; $ ends the text.",
    "  call 5", "  ret            ; CCP warm boot.", "",
    'MSG: db "Hello from Tecos",13,10,"$"', "",
  ];
  volume(image, "B").write("BANNER.ASM", Buffer.from(lines.join("\r\n") + "\x1a"));
  writeFileSync(card, image);
  const out = execFileSync(process.execPath, [resolve(ROOT, "tools/capture.mjs"), "--card", card, "--board", "vdp", "--screen", "--", "@start A:TED B:BANNER.ASM", `@arrow ${"D".repeat(12)}`, `@arrow ${"R".repeat(25)}`], { encoding: "utf8", timeout: 120_000 });
  assert.match(out, /TED +BANNER\.ASM +L13 C26  F1 Help\n$/, "twelve Down and twenty-five Right keys reached TED");
});

test("--card none reaches DIAG's prompt, R retry>, and stops there with the LCD's rows (KE-172), the LCD blank", () => {
  const out = execFileSync(process.execPath, [resolve(ROOT, "tools/capture.mjs"), "--rom", resolve(ROOT, "build/tecos/tecos.rom"), "--card", "none", "--lcd"], { encoding: "utf8", timeout: 120_000 });
  assert.match(out, /R retry> /, "the diagnostic prompt");
  assert.match(out, /\n--- LCD\n/, "and the LCD's rows");
  assert.doesNotMatch(out, /CARD\?/, "with no status row: the ROM keeps none");
});

for (const width of [40, 32]) {
  test(`--screen dumps a ${width}-column screen as ${width}-column rows (KE-189)`, () => {
    const dir = mkdtempSync(resolve(ROOT, "build/capture-"));
    const card = resolve(dir, "card.img");
    const image = withTransient(standardCard()); // DIR /W is the transient shell's
    volume(image, "A").write("VDP.SVC", VDP_SVC); // CON CRT loads it
    writeFileSync(card, image);
    const out = execFileSync(process.execPath, [resolve(ROOT, "tools/capture.mjs"), "--rom", resolve(ROOT, "build/tecos/tecos.rom"), "--card", card, "--board", "vdp", "--screen", "--", `CON CRT ${width}`, "DIR /W"], { encoding: "utf8", timeout: 120_000 });
    rmSync(dir, { recursive: true });
    const rows = out.split("--- screen\n")[1].split("\n");
    assert.ok(rows.every((r) => r.length <= width), `no row past ${width} columns`);
    assert.ok(rows.includes("A:SYSTEM>DIR /W") && rows.includes("SHELL.COM STARTUP.CMD VDP.SVC"), `each line its own row:\n${rows.join("\n")}`);
  });
}
