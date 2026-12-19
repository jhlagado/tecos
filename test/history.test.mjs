// Command-line history at the prompt, the ROM's: HistBuf in its workspace,
// newest first, each line with its zero, recalled by Up and Down in the
// ROM's line editor (BDOS 10), kept under the shell as at the bare prompt.
// Emulator evidence, on the serial console.

import { test } from "node:test";
import assert from "node:assert/strict";
import { boot, standardCard, volume } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";
import { lineText } from "./lib/line.mjs";

const UP = "\x1b[A";
const DOWN = "\x1b[B";

/** The line in function 10's buffer, once the editor waits for a key. */
function held(m) {
  const a = m.sym("CINLP");
  const b = m.sym("CINWE");
  m.runUntil(() => m.pc >= a && m.pc < b, 50_000_000, "the line editor's next key");
  return lineText(m);
}

/** HistBuf's size, and the longest line it keeps. */
const SIZE = 95, LONGEST = 93;

/** The kept lines from the newest back, read from HistBuf to its two zeros. */
function lines(m) {
  const at = m.sym("HISTBUF");
  const out = [];
  let t = "";
  for (let i = 0; i < SIZE + 2; i += 1) {
    const c = m.read(at + i);
    if (c !== 0) t += String.fromCharCode(c);
    else if (t === "") break;
    else out.push(t), (t = "");
  }
  return out;
}

function session(lines_) {
  const m = boot(withTransient(standardCard()), { ram96: true });
  for (const l of lines_) m.command(l);
  return m;
}

test("SH11 Up recalls the lines typed at the prompt, newest first, and Down steps forward", () => {
  const m = session(["dir", "con", "era x.y", "stat"]);
  m.mark = m.output.length;
  m.type(UP);
  assert.equal(held(m), "stat");
  m.type(UP);
  assert.equal(held(m), "era x.y");
  m.type(UP + UP + UP + UP);
  assert.equal(held(m), "dir", "at the oldest, Up stays");
  m.type(DOWN);
  assert.equal(held(m), "con");
  m.type(DOWN + DOWN + DOWN);
  assert.equal(held(m), "", "past the newest, an empty line");
  m.type(DOWN);
  assert.equal(held(m), "");
  m.type(UP + "\x08" + "u");
  assert.equal(held(m), "stau", "a recalled line can be edited");
  m.type("\r");
  m.expect(/\r\nA(:\S*)?>$/);
  assert.deepEqual(lines(m).slice(0, 2), ["stau", "stat"]);
  assert.equal(m.sysCtrl & 0x04, 0, "EXPAND 0 back in view");
  assert.deepEqual(m.violations, []);
});

test("SH11 a recalled line takes the place of the one shown, which is cleared from the screen", () => {
  const m = session(["type " + "a".repeat(40), "dir"]);
  m.mark = m.output.length;
  m.type(UP + UP);
  held(m);
  assert.equal(m.text(m.mark), "dir" + "\b".repeat(3) + " ".repeat(3) + "\b".repeat(3) + "type " + "a".repeat(40));
});

test("SH11 over many lines the ring wraps and every recall is a whole line", () => {
  let x = 12345;
  const rnd = (n) => ((x = (x * 1103515245 + 12345) & 0x7fffffff), x % n);
  const typed = [];
  for (let i = 0; i < 40; i += 1) {
    const len = i % 7 === 3 ? 70 + rnd(30) : 1 + rnd(25);
    let t = "z";
    while (t.length < len) t += "abcdefghijklmnopqrstuvwxyz0123456789"[rnd(36)];
    typed.push(t);
  }
  const m = boot(withTransient(standardCard()), { ram96: true });
  const stored = [];
  for (const t of typed) {
    m.command(t);
    if (t.length <= LONGEST) stored.push(t);
    const want = [];
    let used = 0;
    for (let i = stored.length - 1; i >= 0 && (used += stored[i].length + 1) <= SIZE; i -= 1) want.push(stored[i]);
    assert.deepEqual(lines(m), want, `after ${JSON.stringify(t)}`);
  }
});

test("SH11 a line of 93 is kept with its zero and drops the older lines; one of 94 is not", () => {
  const long = "z" + "y".repeat(LONGEST - 1);
  const m = session(["dir", long]);
  assert.deepEqual(lines(m), [long], "93 and its zero: dir pushed out");
  m.command("stat");
  m.command("z" + "x".repeat(LONGEST));
  assert.deepEqual(lines(m), ["stat"], "94 not kept");
});

test("SH11 a repeated line is kept again, and an empty line is not kept", () => {
  const m = session(["dir", "dir", "stat", ""]);
  assert.deepEqual(lines(m), ["stat", "dir", "dir"]);
});

test("SH11 a program's function 10 ignores Up and its line is not stored", () => {
  const image = standardCard();
  // LD DE,0180h; LD C,10; CALL 5; RET, with a 20-byte buffer at 0180h.
  const com = new Uint8Array(0x81);
  com.set([0x11, 0x80, 0x01, 0x0e, 0x0a, 0xcd, 0x05, 0x00, 0xc9]);
  com[0x80] = 20;
  volume(image, "A").write("ASK.COM", com);
  const m = boot(withTransient(image), { ram96: true });
  m.command("dir");
  m.mark = m.output.length;
  m.type("ask\r");
  held(m);
  m.type(UP + "x\r");
  // ASK's buffer is read at its RET, before SHELL.COM is loaded over it.
  m.runUntil(() => m.pc === 0x108 && m.read(0x100) === 0x11, 50_000_000, "ASK's RET");
  assert.equal(m.read(0x181), 1);
  assert.equal(m.read(0x182), 0x78);
  m.expect(/\r\nA(:\S*)?>$/);
  assert.deepEqual(lines(m), ["ask", "dir"]);
});

test("SH11 the ring is kept by warm boot and emptied by cold boot", () => {
  const m = session(["dir", "type nested.txt", "exit"]);
  m.mark = m.output.length;
  m.type(UP + UP);
  assert.equal(held(m), "type nested.txt");
  m.type("\x08".repeat(15) + "\x03");
  m.expect(/\r\nA(:\S*)?>$/);
  m.type(UP);
  assert.equal(held(m), "exit", "kept across ^C");
  m.reset();
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 80_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "the shell's prompt");
  m.type(UP);
  assert.equal(held(m), "", "cold boot empties it: the shell is installed afresh");
});
