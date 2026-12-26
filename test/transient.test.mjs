import assert from "node:assert/strict";
import { test } from "node:test";
import { transientShell } from "../tools/lib/starter.mjs";
import { ROOT, service, volume } from "./lib/fixtures.mjs";
import { at, code, shellCard, shellMachine, word } from "./lib/shell.mjs";
import { createContainer } from "../tools/lib/container.mjs";

const shell = await transientShell(ROOT);
const said = text => (text.match(/\nSAY\r/g) ?? []).length;

function card(files = {}, startup = ["SHELL.COM"]) {
  return shellCard({ "SHELL.COM": shell, ...files }, { startup });
}

test("the CCP retains history and applies separator and error rules", () => {
  const m = shellMachine(card());
  for (const [line, n] of [
    ["F &SAY &SAY !SAY", 1], ["FE &SAY", 0], ["ONE &&SAY", 1],
    ["SHELL.COM!SAY", 1], ["SHELL &SAY", 1],
    ["F &!SAY", 1], ["OK\t&SAY", 1], ["!!  SAY! !SAY!", 2],
    ["OK&SAY", 0], ["&SAY!SAY", 0], ["NOSUCH &SAY", 0],
  ]) assert.equal(said(at(m, line)), n, line);
  assert.equal(code(m), 0xff00);
  assert.match(at(m, "ECHO /M:&HE000"), /\n\/M:&HE000\r/);
  assert.equal(said(at(m, "say!say")), 2);
  assert.equal(said(at(m, "\x1b[A")), 2);
  assert.equal(said(at(m, "SAY!".repeat(31) + "SAY")), 32);
});

test("a missing shell cannot restart from stale TPA bytes", () => {
  const m = shellMachine(card());
  at(m, "ERA SHELL.COM");
  assert.equal(m.read(m.sym("STPOS")) & 1, 0);
  assert.equal(said(at(m, "SAY!SAY")), 2);
  assert.equal(said(at(m, "SAY")), 1);
});

test("internal loads leave COMVEC armed for the application", async () => {
  const arm = await service("comhook");
  const m = shellMachine(card({ "ARM.SVC": arm, "STEP.COM": Uint8Array.of(0xc9) }));
  at(m, "ARM.SVC");
  const hook = word(m, m.sym("CVSLOT"));
  assert.ok(hook);
  at(m, "ECHO ready!TYPE HELLO.TXT");
  assert.equal(word(m, m.sym("CVSLOT")), hook);
  m.type("STEP X\r");
  m.runUntil(() => m.pc === 0x100, 50_000_000, "STEP.COM");
  assert.equal(word(m, 0x120), 0x100);
  assert.equal(word(m, 0x122), 0x180);
  assert.equal(m.read(0x124), "X".charCodeAt(0));
  assert.equal(word(m, m.sym("CVSLOT")), 0);
  m.runUntil(() => m.ready(), 50_000_000, "the restored shell");
  assert.equal(said(at(m, "SAY!SAY")), 2);
});

test("unmarked COMs and a copy on another drive do not select a prompt", () => {
  const legacy = shellMachine(card({ "SHELL.COM": Uint8Array.of(0x1e, 42, 0x0e, 2, 0xcd, 5, 0, 0xc9) }));
  assert.match(legacy.text(0), /\n\*\r/);
  assert.equal(legacy.read(legacy.sym("STPOS")) & 1, 0);
  assert.equal(said(at(legacy, "SAY!SAY")), 2);
  const image = card({}, []);
  volume(image, "B").write("SHELL.COM", shell);
  const m = shellMachine(image);
  at(m, "B:SHELL.COM");
  assert.equal(m.read(m.sym("STPOS")) & 1, 0);
  assert.equal(said(at(m, "SAY!SAY")), 2);
  at(m, "B:");
  at(m, "A:SHELL.COM");
  assert.equal(said(at(m, "SAY!SAY")), 2);
});

test("ROM script commands survive EXIT, and shell utilities work by explicit name", () => {
  const m = shellMachine(card());
  assert.match(at(m, "CLS", { re: /A:SYSTEM>$/ }), /\x1b\[H\x1b\[2JA:SYSTEM>$/);
  assert.match(at(m, "DIR /W HELLO.TXT"), /\nHELLO\.TXT\r/);
  at(m, "EXIT");
  assert.match(at(m, "DIR"), /DIR\?/);
  assert.match(at(m, "CLS"), /CLS\?/);
  assert.match(at(m, "ECHO Mixed Case"), /\nMixed Case\r/);
  assert.match(at(m, "A:SHELL.COM DIR HELLO.TXT"), /HELLO\.TXT +128/);
  assert.equal(m.read(m.sym("STPOS")) & 1, 0);
});

test("startup PAUSE before shell selection resumes or cancels both suffix and script", () => {
  for (const key of ["x", "\x03"]) {
    const m = shellMachine(card({}, ["ECHO Mixed Case!PAUSE Wait!SAY", "SAY", "SHELL.COM"]), { noWait: true });
    m.runUntil(() => m.text(0).endsWith("\r\nWait"), 100_000_000, "startup pause");
    assert.match(m.text(0), /\nMixed Case\r/);
    m.type(key);
    m.runUntil(() => m.ready(), 100_000_000, "startup completion");
    assert.equal(said(m.text(0)), key === "x" ? 2 : 0);
    assert.equal(m.read(m.sym("STPOS")) & 1, Number(key === "x"));
    assert.equal(code(m), key === "x" ? 0 : 0xff00);
  }
});

test("a TS2 shell cannot report a successful copy by returning at 0100h", () => {
  const m = shellMachine(card({ "SHELL.COM": Uint8Array.of(0xc9, 84, 83, 2) },
    ["SHELL.COM", "COPY GONE.TXT B: &ECHO FalseSuccess !ECHO recovered"]));
  assert.doesNotMatch(m.text(0), /FalseSuccess/);
  assert.match(m.text(0), /SHELL\.COM\?[\s\S]*\nrecovered\r/);
  assert.equal(m.read(m.sym("STPOS")) & 1, 0);
});

// DIR with each file's size, PAUSE in a script and a program's tail, from
// the shell's second stage, on the starter card's four drives.

const P = /\r\n\d*[A-P](:\S*)?>$/;
const script = (...lines) => Buffer.from(lines.map(l => `${l}\r\n`).join("") + "\x1a", "latin1");
/** The starter card's volumes on four drives: SYSTEM A:, WORK B:, PROJECTS C:, GAMES and SPARE on none. */
const four = () => createContainer([
  { geometry: "G1M", label: "SYSTEM", mount: "A" },
  { geometry: "G8M", label: "WORK", mount: "B" },
  { geometry: "G1M", label: "PROJECTS", mount: "C" },
  { geometry: "G1M", label: "GAMES" },
  { geometry: "G1M", label: "SPARE" },
], { drives: 4 });
/** A four-drive card with SHELL.COM (or SHELL, a variant), FILES on A: and STARTUP's lines after SHELL.COM. */
const machine = ({ files = {}, startup = [], image = four(), shell: com = shell, opts = {} } = {}) =>
  shellMachine(shellCard({ ...files, "SHELL.COM": com }, { image, startup: ["SHELL.COM", ...startup] }), opts);
const quiet = m => !m.read(m.sym("SOPEN")) && !m.read(m.sym("TsPos"));

/**
 * DIR's rows as [name.type, size], past the pager's [more] and its erasing.
 * A row is twenty columns: the name in twelve, the size in eight. A line
 * that looks like a row and isn't that wide fails here, so no row is lost.
 */

/** Type LINE and run to the prompt, answering each [more] with a space. */

/** The starter card's A: files, a sparse file and BIG.DAT of four G8M entries on B:, under SHELL (a variant's file). */

/** WORK on B: with F00.DAT to F29.DAT of 200 bytes, a hidden HID.SYS and BIG.DAT of 100 KiB. */

/** P.CMD's PAUSE (TEXT after it if given) then ECHO two, answered with KEY: the text and the code. */
function pause(key, { text = "", opts } = {}) {
  const m = machine({ files: { "P.CMD": script("ECHO one", `PAUSE${text}`, "ECHO two") }, opts });
  m.mark = m.output.length;
  m.type("P.CMD\r");
  const prompt = text ? new RegExp(`${text.trim()}$`) : /\[more\]$/;
  m.runUntil(() => prompt.test(m.text(m.mark)), 400_000_000, "PAUSE");
  m.type(key);
  m.runUntil(() => m.ready() && quiet(m) && P.test(m.text(m.mark)), 900_000_000, "after PAUSE");
  return { text: m.text(m.mark), code: code(m) };
}

test("S2-10 PAUSE in a script waits at [more] or its text and goes on at a key", () => {
  const r = pause("x");
  assert.match(r.text, /one\r\n[\s\S]*PAUSE[\s\S]*\[more\][\s\S]*two\r\nA:SYSTEM>$/);
  assert.equal(r.code, 0);
  assert.match(pause("x", { text: " Change the card" }).text, /\r\nChange the card[\s\S]*two\r\n/, "PAUSE text shows the text");
});

test("S2-10 ^C at PAUSE ends the script with FF00h", () => {
  const r = pause("\x03");
  assert.doesNotMatch(r.text, /two/);
  assert.equal(r.code, 0xff00);
});

