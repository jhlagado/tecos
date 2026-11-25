#!/usr/bin/env node
// The TED and TAS loop on TEC-OS's emulator, on the card tools/demo-card.sh
// makes: TED HELLO.ASM, an error typed, F9 back at its line and column with
// TAS's message, the fix, F9, F5 running HELLO and waiting for a key, and
// TED back at the same place. It drives TEC-OS's own Machine, with the PICO9918
// and the matrix keyboard, as tools/capture.mjs --board pico does; capture.mjs
// itself waits for a CCP prompt after every line, and TED shows none. Each step
// prints the screen and TED's cursor.
//
//   node demo/loop.mjs > demo/loop.txt

import { existsSync, readFileSync } from "node:fs";
import { resolve, dirname } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const T = resolve(ROOT, "build/demo/tec-os");
const { Machine, symbolsFromD8 } = await import(pathToFileURL(resolve(T, "host/machine.mjs")).href);
const { fontBytes } = await import(pathToFileURL(resolve(T, "tools/lib/font.mjs")).href);
Machine.font = fontBytes(T);
// The ROM by the name the TEC-OS commit gives it: one tecos.rom from KS36a, a profile's before.
const romPath = ["dist/tecos.rom", "dist/tecos-debug80.rom", "build/tecos/tecos.rom", "build/debug80/tecos.rom"].map((p) => resolve(T, p)).find((p) => existsSync(p));
const rom = readFileSync(romPath);
const symbols = symbolsFromD8(JSON.parse(readFileSync(romPath.replace(/\.rom$/, ".d8.json"), "utf8")));
const card = new Uint8Array(readFileSync(resolve(ROOT, "build/demo/card.img")));
const ted = Object.fromEntries(readFileSync(resolve(ROOT, "build/ted/ted.sym"), "latin1").split("\n").map((l) => l.trim().split(/\s+/)).filter((p) => p.length === 2).map(([a, n]) => [n, parseInt(a, 16)]));
const m = new Machine({ rom, symbols, sdImage: card, clock: new Date(2026, 10, 1, 12, 0, 0), tms: true, matrix: true });

// Each wait's limit, in T-states: 100 seconds of the 4 MHz machine. A screen that never comes
// ends the run with the screen as it stands, not a spin.
const LIMIT = 400_000_000;
const via = () => (m.videoConsole() ? "matrix" : "serial");
const screen = () => m.screen(m.read(0x48) || 80).map((r) => r.trimEnd()).join("\n").replace(/\n+$/, "");
const settle = () => { m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput()), LIMIT, "input"); const end = m.cycles + 8_000_000; m.runUntil(() => m.cycles >= end, LIMIT, "a pause"); };
const until = (what, test) => m.runUntil(() => (m.pumpInput(), !m.pending?.length && m.waitingForInput() && test()), LIMIT, what);
const type = (s) => { m.enqueueInput(s, via()); settle(); };
// Fn with a digit on the matrix keyboard, which TEC-OS sends as that
// function key: Fn+9 is F9, Fn+5 F5.
const fn = (d) => {
  const key = 0x13 + d;
  m.tec1g.applyMatrixKey(0, 2, true);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, true);
  m.runUntil(() => m.read(m.sym("KBLAST")) === key, LIMIT, `Fn+${d}`);
  m.tec1g.applyMatrixKey(key >> 3, key & 7, false);
  m.tec1g.applyMatrixKey(0, 2, false);
  settle();
};
process.on("uncaughtException", (e) => {
  console.log(`=== stopped: ${String(e.message).split("\n")[0]}\n${screen()}\n`);
  process.exit(1);
});
const word = (a) => m.read(a) | (m.read(a + 1) << 8);
const place = () => `cursor ${word(ted.CURSOR)}, top ${word(ted.TOP)}`;
const status = () => screen().split("\n").filter(Boolean).at(-1) ?? "";
const inTed = () => /^(TED|EDIT) /.test(status());
const show = (title) => console.log(`=== ${title} (${place()})\n${screen()}\n`);

m.runUntil(() => m.ready() && /A>$/.test(m.text(0)), LIMIT, "the first prompt");
type("TED HELLO.ASM\r");
until("TED's screen", inTed);
show("TED HELLO.ASM");
type(" LD A,256\r");
show("an error typed at the top");
let mark = m.output.length;
fn(9);
until("the failed build's return", () => /written|:\d+:\d+:/.test(m.text(mark)) && inTed() && /operands/.test(status()));
show("F9: back at the error's line and column, with TAS's message");
// The matrix keyboard has no Delete key, so the fix is a ; at the cursor, which
// TED left on the bad operand's column: the line becomes a comment.
type(";");
show("the fix: a ; at the cursor makes the line a comment");
mark = m.output.length;
fn(9);
until("the good build's return", () => /written/.test(m.text(mark)) && inTed());
show("F9: a good build, back at the place");
const before = place();
mark = m.output.length;
fn(5);
until("the program and the wait", () => /Press a key/.test(m.text(mark)));
console.log(`=== F5: HELLO ran, and TED waits for a key\n${screen()}\n`);
type(" ");
until("TED again", inTed);
show("a key: TED back");
console.log(place() === before ? `The same place as before F5: ${before}.` : `NOT the same place: ${before} before, ${place()} after.`);
