// The paths the shell's utilities rest on. The ROM folds every piece it
// runs to upper case and clears the result code before it, so SHELL.COM
// takes its tail as given and leaves success as the ROM set it. These
// tests give a lower-case tail by each route that reaches SHELL.COM, a
// utility after a failing piece, a listing stopped at [more] with handler
// frames on the shell's stack, REN's refusals and drives and COPY's
// refusals, and lower-case operands under SHELL.SVC, whose ECHO and PAUSE
// keep their case. Emulator evidence.

import assert from "node:assert/strict";
import { test } from "node:test";
import { transientShell } from "../tools/transient.mjs";
import { startupFile, volume } from "./lib/fixtures.mjs";
import { at, chain, code, hellos, shellCard, shellMachine } from "./lib/shell.mjs";

const shell = await transientShell();
const said = (text) => (text.match(/\nSAY\r/g) ?? []).length;
const ROW = /\r\nHELLO\.TXT +128\r/;
const WIDE = /\r\nHELLO\.TXT\r/;

/** SHELL.COM selected by STARTUP.CMD, with no SHELL.SVC: the card. */
const comCard = (files = {}, startup = ["SHELL.COM"]) => shellCard({ "SHELL.COM": shell, ...files }, { startup, shell: null });
/** SHELL.SVC resident, SHELL.COM beside it: the card. */
const svcCard = (files = {}) => shellCard({ "SHELL.COM": shell, ...files });

/** M's output for LINE without the line's own echo, the next prompt kept. */
const body = (m, line) => at(m, line).replace(/^[^\r]*\r/, "");

test("a lower-case tail reaches SHELL.COM's utilities as an upper-case one does, typed, after ! and &, from a script and through BDOS 47", () => {
  const m = shellMachine(comCard({
    "L.CMD": startupFile("dir /w hello.txt", "type hello.txt", "dir hello.txt"),
    "CH.COM": chain("dir /w hello.txt !type hello.txt &dir hello.txt"),
  }));
  for (const [lower, upper] of [
    ["dir /w hello.txt", "DIR /W HELLO.TXT"], ["dir hello.txt", "DIR HELLO.TXT"],
    ["type hello.txt", "TYPE HELLO.TXT"], ["dir /w", "DIR /W"], ["services", "SERVICES"],
  ]) {
    assert.equal(body(m, lower), body(m, upper), lower);
    assert.equal(code(m), 0, lower);
  }
  for (const line of ["L.CMD", "CH", "OK !dir /w hello.txt &type hello.txt &dir hello.txt"]) {
    const t = at(m, line);
    assert.match(t, WIDE, line);
    assert.equal(hellos(t), 1, line);
    assert.match(t, ROW, line);
    assert.doesNotMatch(t, /\?\r/, `${line}: nothing refused`);
    assert.equal(code(m), 0, line);
  }
  const t = at(m, "copy hello.txt b:hi.txt &ren b:lo.txt=b:hi.txt &type b:lo.txt &era b:lo.txt &type b:lo.txt");
  assert.match(t, /\r\nCOPIED 0001\r/);
  assert.equal(hellos(t), 1, "copied and renamed");
  assert.match(t, /\r\nNO FILE/, "erased");
  assert.equal(code(m), 0xff00);
  assert.deepEqual(m.violations, []);
});

test("STARTUP.CMD's lower-case lines reach SHELL.COM's utilities", () => {
  const m = shellMachine(comCard({}, ["SHELL.COM", "dir /w hello.txt", "type hello.txt"]));
  const t = m.text(0);
  assert.match(t, WIDE);
  assert.equal(hellos(t), 1);
  assert.doesNotMatch(t, /(DIR|TYPE|HELLO\.TXT)\?/);
  assert.equal(code(m), 0);
});

test("A:SHELL.COM with a lower-case tail runs its utility with SHELL.COM selected and under a resident shell", () => {
  for (const [name, m] of [["SHELL.COM", shellMachine(comCard())], ["SHELL.SVC", shellMachine(svcCard())]]) {
    for (const line of ["a:shell.com dir /w hello.txt", "a:shell.com dir hello.txt", "a:shell.com type hello.txt", "shell dir /w hello.txt"]) {
      const t = at(m, line);
      assert.ok(WIDE.test(t) || ROW.test(t) || hellos(t) === 1, `${name}: ${line}`);
      assert.doesNotMatch(t, /\?\r/, `${name}: ${line}: nothing refused`);
      assert.equal(code(m), 0, `${name}: ${line}`);
    }
    assert.equal(body(m, "a:shell.com dir /w hello.txt"), body(m, "A:SHELL.COM DIR /W HELLO.TXT"), name);
    assert.deepEqual(m.violations, [], name);
  }
});

test("SHELL.COM's utility after a failing piece: & skips it, ! runs it, and its success lets the next & run", () => {
  const m = shellMachine(comCard());
  let t = at(m, "F & DIR HELLO.TXT");
  assert.doesNotMatch(t, ROW, "skipped");
  assert.equal(code(m), 0xff00, "the failure kept");
  t = at(m, "F &dir /w hello.txt !SAY");
  assert.doesNotMatch(t, WIDE, "skipped");
  assert.equal(said(t), 1);
  t = at(m, "F!DIR HELLO.TXT");
  assert.match(t, ROW, "run");
  assert.equal(code(m), 0, "the utility's success");
  for (const line of ["F !DIR HELLO.TXT &SAY", "F !dir /w hello.txt &SAY", "F !TYPE HELLO.TXT &SAY", "F !SERVICES &SAY", "F !CLS &SAY"]) {
    assert.equal(said(at(m, line)), 1, line);
    assert.equal(code(m), 0, line);
  }
  for (const line of ["TYPE NONE.TXT &SAY", "DIR /W NONE.TXT &SAY", "DIR A B &SAY", "COPY NONE.TXT B: &SAY", "ERA NONE.TXT &SAY"]) {
    assert.equal(said(at(m, line)), 0, line);
    assert.equal(code(m), 0xff00, line);
  }
  assert.deepEqual(m.violations, []);
});

/** A card with 150 files on B: for a listing longer than a page, SHELL.COM's or SHELL.SVC's. */
function longCard(make) {
  const image = make();
  const b = volume(image, "B");
  for (let i = 0; i < 150; i += 1) b.write(`FILE${String(i).padStart(4, "0")}.DAT`, new Uint8Array(128));
  return image;
}

/** LINE, stopped with KEY at its first [more]: the text after the key. */
function stopped(m, line, key) {
  m.mark = m.output.length;
  m.type(`${line}\r`);
  m.runUntil(() => /\[more\]$/.test(m.text(m.mark)), 900_000_000, `[more] in ${line}`);
  const from = m.output.length;
  m.type(key);
  m.runUntil(() => m.ready() && /\r\n\d*[A-P](:\S*)?>$/.test(m.text(from)), 900_000_000, `the prompt after ${line}`);
  return m.text(from);
}

test("DIR and DIR /W stopped at [more] return through the shell's stack: Q goes on with the line and Ctrl+C drops it", () => {
  for (const [name, make, lines] of [["SHELL.COM", () => comCard(), ["DIR B: &SAY", "DIR /W B: &SAY"]], ["SHELL.SVC", () => svcCard(), ["DIR B: &SAY"]]]) {
    const m = shellMachine(longCard(make));
    for (const line of lines) {
      let t = stopped(m, line, "q");
      assert.doesNotMatch(t, /FILE0149/, `${name}: ${line}: stopped`);
      assert.doesNotMatch(t, /files,/, `${name}: ${line}: no summary`);
      assert.equal(said(t), 1, `${name}: ${line}: Q stops the listing alone`);
      assert.equal(code(m), 0, `${name}: ${line}`);
      t = stopped(m, line, "\x03");
      assert.doesNotMatch(t, /FILE0149/, `${name}: ${line}: stopped`);
      assert.equal(said(t), 0, `${name}: ${line}: Ctrl+C drops the rest`);
    }
    assert.equal(said(at(m, "SAY")), 1, `${name}: the shell goes on`);
    assert.deepEqual(m.violations, [], name);
  }
});

const esc = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
/** LINE's output holds TEXT on a row of its own, and its code is CODE. */
function says(m, line, text, want) {
  const t = at(m, line);
  assert.match(t, new RegExp(`\\r\\n${esc(text)}\\r\\n`), line);
  assert.equal(code(m), want, line);
  return t;
}

test("REN refuses a missing or doubled = and a blank after it, and takes one drive for both names, under either shell", () => {
  for (const [name, make] of [["SHELL.COM", () => comCard()], ["SHELL.SVC", () => svcCard()]]) {
    const image = make();
    volume(image, "B").write("OLD.TXT", new Uint8Array(128));
    const m = shellMachine(image);
    for (const [line, refusal] of [
      ["REN =B", "=B?"], ["REN A==B", "A==B?"], ["REN A=\tB", "A=?"], ["REN A= B", "A=?"],
      ["REN A", "A?"], ["REN A=", "A=?"], ["REN", "?"], ["REN A=B C", "A=B?"], ["REN A=*.TXT", "A=*.TXT?"],
      ["REN B:X.TXT=C:Y.TXT", "B:X.TXT=C:Y.TXT?"], ["ren =b", "=B?"], ["ren a==b", "A==B?"],
    ]) says(m, line, refusal, 0xff00);
    const quiet = (line) => {
      const t = body(m, line).replace(/\r\n\d*[A-P](:\S*)?>$/, "");
      assert.doesNotMatch(t, /[^\r\n]/, `${name}: ${line} is quiet`);
      assert.equal(code(m), 0, `${name}: ${line}`);
    };
    quiet("REN B:NEW.TXT=OLD.TXT");
    assert.match(at(m, "DIR B:NEW.TXT"), /\r\nNEW\.TXT +128\r/, name);
    assert.match(at(m, "DIR B:OLD.TXT"), /\r\n0 files, 0 bytes\r/, name);
    quiet("ren b:old.txt=new.txt");
    assert.match(at(m, "DIR B:OLD.TXT"), /\r\nOLD\.TXT +128\r/, `${name}: OLD's drive, NEW's`);
    quiet("ren new.txt=b:old.txt");
    assert.match(at(m, "DIR B:NEW.TXT"), /\r\nNEW\.TXT +128\r/, `${name}: NEW's drive, OLD's`);
    says(m, "REN B:NEW.TXT=B:NEW.TXT", "FILE EXISTS", 0xff00);
    says(m, "REN B:Q.TXT=NONE.TXT", "NO FILE", 0xff00);
    assert.deepEqual(m.violations, [], name);
  }
});

test("SHELL.COM's COPY refuses a missing source, the same file, a wild or empty name and text after the destination", () => {
  const m = shellMachine(comCard());
  says(m, "COPY NONE.TXT B:", "NO SOURCE", 0xff00);
  for (const line of [
    "COPY HELLO.TXT HELLO.TXT", "COPY HELLO.TXT A:", "COPY *.TXT B:", "COPY HELLO.TXT B:*.TXT",
    "COPY", "COPY HELLO.TXT", "COPY HELLO.TXT B: JUNK", "copy hello.txt a:hello.txt",
  ]) says(m, line, "COPY?", 0xff00);
  says(m, "copy hello.txt b:", "COPIED 0001", 0);
  assert.equal(hellos(at(m, "TYPE B:HELLO.TXT")), 1);
  assert.deepEqual(m.violations, []);
});

test("SHELL.SVC takes lower-case operands as upper-case ones, and ECHO after a built-in keeps its case", () => {
  const m = shellMachine(svcCard());
  for (const [lower, upper] of [
    ["dir /w hello.txt", "DIR /W HELLO.TXT"], ["dir hello.txt", "DIR HELLO.TXT"], ["type hello.txt", "TYPE HELLO.TXT"],
    ["dir none.txt", "DIR NONE.TXT"], ["ren =b", "REN =B"], ["copy hello.txt hello.txt", "COPY HELLO.TXT HELLO.TXT"],
    ["era none.txt", "ERA NONE.TXT"], ["services", "SERVICES"],
  ]) assert.equal(body(m, lower), body(m, upper), lower);
  let t = at(m, "copy hello.txt b:hi.txt &ren b:lo.txt=b:hi.txt &type b:lo.txt &del b:lo.txt &type b:lo.txt");
  assert.match(t, /\r\nCOPIED 0001\r/);
  assert.equal(hellos(t), 1, "copied and renamed");
  assert.match(t, /\r\nNO FILE/, "deleted");
  t = at(m, "dir hello.txt !ECHO Mixed Case &type hello.txt");
  assert.match(t, ROW);
  assert.equal(hellos(t), 1);
  assert.match(t, /\r\nMixed Case\r/, "ECHO's text as typed");
  t = at(m, "ECHO Mixed Case !dir hello.txt");
  assert.match(t, /\r\nMixed Case\r/, "ECHO's text as typed");
  assert.match(t, ROW);
  assert.deepEqual(m.violations, []);
});

test("SHELL.COM leaves ECHO's text after a utility in its case", () => {
  const m = shellMachine(comCard());
  const t = at(m, "dir hello.txt !ECHO Mixed Case");
  assert.match(t, ROW);
  assert.match(t, /\r\nMixed Case\r/);
  assert.deepEqual(m.violations, []);
});

test("DIR refuses a switch other than /W under either shell, as the parser refuses a slash", () => {
  for (const [name, make] of [["SHELL.COM", () => comCard()], ["SHELL.SVC", () => svcCard()]]) {
    const m = shellMachine(make());
    for (const line of ["DIR /X", "DIR /", "dir /x", "DIR /X HELLO.TXT", "DIR //W"]) says(m, line, "DIR?", 0xff00);
    assert.match(at(m, "DIR HELLO.TXT"), ROW, name);
    assert.equal(code(m), 0, name);
    assert.deepEqual(m.violations, [], name);
  }
});
