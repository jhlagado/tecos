import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { transientShell } from "../tools/lib/starter.mjs";
import { GLCD_SVC, ROOT, VDP_SVC, service, standardCard, startupFile, volume } from "./lib/fixtures.mjs";
import { check, pinned } from "./lib/inputs.mjs";
import { pendingSayFiles, pendingSayFailure } from "./lib/pending-say.mjs";
import { lineCount, lineMax } from "./lib/line.mjs";
import { program } from "./lib/fixtures.mjs";
import { LINEP, at, chain, code, find, owners, romMutant, shellCard, shellMachine, word } from "./lib/shell.mjs";
import { transientVariant } from "./lib/transient.mjs";
import { createContainer } from "../tools/lib/container.mjs";

const shell = await transientShell(ROOT);
const tas = pinned("TAS.COM");
const said = text => (text.match(/\nSAY\r/g) ?? []).length;

function card(files = {}, startup = ["SHELL.COM"]) {
  return shellCard({ "SHELL.COM": shell, ...files }, { startup });
}

test("RET, JP 0 and BDOS 0 resume a chain after overwriting the shell", () => {
  for (const exit of [[0xc9], [0xc3, 0, 0], [0x0e, 0, 0xcd, 5, 0]]) {
    const image = card({ "DONE.COM": Buffer.concat([Buffer.from(exit), Buffer.alloc(4096, 0xa5)]) });
    const m = shellMachine(image);
    const top = word(m, 6);
    m.type("DONE B:ONE.TXT TWO.DAT &SAY\r");
    m.runUntil(() => m.pc === 0x100, 50_000_000, "application entry");
    assert.equal(word(m, m.cpu.cpu.sp), 0);
    assert.equal(word(m, m.sym("CURDMA")), 0x80);
    assert.equal(m.read(0x5c), 2);
    assert.equal(m.read(0x6c), 0);
    assert.equal(Buffer.from(Array.from({ length: m.read(128) }, (_, i) => m.read(129 + i))).toString(), " B:ONE.TXT TWO.DAT");
    assert.equal(m.read(0x1000), 0xa5);
    assert.equal(word(m, 6), top);
    const from = m.output.length;
    m.runUntil(() => m.ready(), 100_000_000, "shell after warm boot");
    assert.equal(said(m.text(from)), 1);
    assert.equal(said(at(m, "SAY!SAY")), 2);
    assert.deepEqual(owners(m), []);
    assert.deepEqual(m.violations, []);
  }
});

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

test("function 47 replaces the line, Ctrl+C abandons it and scripts continue", () => {
  const m = shellMachine(card({
    "NEXT.COM": chain("F &SAY !SAY"), "LINE.COM": LINEP,
    "RUN.CMD": startupFile("NEXT!SAY", "LINE!SAY", "TYPE HELLO.TXT"),
  }));
  const from = m.output.length;
  m.type("RUN.CMD\r");
  m.runUntil(() => m.waitingForInput() && lineMax(m) === 20, 100_000_000, "LINE");
  m.type("\x03");
  m.runUntil(() => m.ready(), 100_000_000, "script completion");
  assert.equal(said(m.text(from)), 1);
  assert.match(m.text(from), /hello\r\nthere/);
  assert.equal(said(at(m, "OK &SAY")), 1);
});

test("COPY, detailed DIR, REN, TYPE, DEL and wide DIR work across drives", () => {
  const m = shellMachine(card());
  assert.match(at(m, "COPY HELLO.TXT B: &B:!DIR HELLO.TXT"), /HELLO\.TXT +128/);
  assert.match(at(m, "REN HI.TXT=HELLO.TXT &TYPE HI.TXT"), /hello\r\nthere/);
  const wide = at(m, "DIR /W HI.TXT");
  assert.match(wide, /HI\.TXT/);
  assert.doesNotMatch(wide, /HI\.TXT +128/);
  assert.equal(said(at(m, "DEL HI.TXT &SAY")), 1);
  assert.equal(said(at(m, "TYPE HI.TXT &SAY")), 0);
  assert.equal(said(at(m, "COPY MISSING.TXT B: &SAY")), 0);
});

test("the shell takes no resident page with each display installed and EXIT retains the driver", () => {
  for (const [display, file, opts] of [["GLCD", GLCD_SVC, { matrix: true, glcd: true }], ["VDP", VDP_SVC, { matrix: true, tms: true }]]) {
    const driver = display + ".SVC";
    const m = shellMachine(card({ [driver]: file }, ["SHELL.COM", driver]), opts);
    const top = word(m, 6);
    const before = owners(m);
    assert.deepEqual(before.map(o => o.name), [display]);
    assert.match(at(m, "SERVICES"), new RegExp(display + " +[0-9]"));
    assert.equal(said(at(m, "SAY!SAY")), 2);
    at(m, "EXIT");
    assert.equal(m.read(m.sym("STPOS")) & 1, 0);
    assert.equal(said(at(m, "SAY!SAY")), 2);
    assert.equal(word(m, 6), top);
    assert.deepEqual(owners(m), before);
    at(m, "A:SHELL.COM");
    assert.equal(said(at(m, "SAY!SAY")), 2);
    assert.deepEqual(m.violations, []);
  }
});

test("a missing shell cannot restart from stale TPA bytes", () => {
  const m = shellMachine(card());
  at(m, "ERA SHELL.COM");
  assert.equal(m.read(m.sym("STPOS")) & 1, 0);
  assert.equal(said(at(m, "SAY!SAY")), 2);
  assert.equal(said(at(m, "SAY")), 1);
});

test("TAS assembles, runs and reopens a COM, then a failed build skips the old executable", { skip: tas.skip }, () => {
  check(tas);
  const image = card({ "TAS.COM": readFileSync(tas.path) });
  const a = volume(image, "A");
  const source = 'ORG $100\nLD DE,MSG\nLD C,9\nCALL 5\nRET\nMSG: DB "WORKING$"\n';
  a.write("GOOD.ASM", Buffer.from(source), { text: true });
  a.write("BAD.ASM", Buffer.from(source.replace("CALL 5", "CALL UNKNOWN")), { text: true });
  const m = shellMachine(image);
  assert.match(at(m, "TAS GOOD &GOOD"), /\nWORKING\r/);
  const failed = at(m, "TAS BAD &GOOD");
  assert.match(failed, /undefined symbol UNKNOWN/);
  assert.doesNotMatch(failed, /WORKING/);
  assert.equal(code(m), 0xff00);
  assert.match(at(shellMachine(image.slice()), "GOOD"), /\nWORKING\r/);
});

test("the starter boots with SHELL.COM and nothing resident", () => {
  const image = readFileSync(new URL("../dist/starter.img", import.meta.url));
  const m = shellMachine(image);
  assert.ok(m.text(0).endsWith("A:SYSTEM>"));
  assert.deepEqual(owners(m), []);
  assert.doesNotMatch(m.text(0), /(?:GLCD|VDP)\.SVC\?/);
  assert.match(at(m, "TYPE MISSING.TXT !ECHO ready"), /\nready\r/);
});

test("a native chain finishes before attempting to restore a damaged prompt", () => {
  for (const bad of [Buffer.alloc(0), Buffer.from([0xc9]), shell.slice(0, 128)]) {
    const image = standardCard([{ geometry: "G1M", label: "OTHER" }]);
    volume(image, "OTHER").write("SHELL.COM", bad);
    const m = shellMachine(shellCard({ "SHELL.COM": shell }, { startup: ["SHELL.COM"], image }));
    const out = at(m, "CD A:OTHER!ECHO continued");
    assert.match(out, /\ncontinued/);
    if (bad.length !== 1) {
      assert.match(out, /SHELL\.COM\?/);
      assert.equal(code(m), 0xff00);
    }
    assert.equal(m.read(m.sym("STPOS")) & 1, 0);
    assert.match(at(m, "ECHO safe"), /\nsafe/);
  }
});

test("resetting discards a pending suffix", () => {
  const m = shellMachine(card({ "LINE.COM": LINEP }));
  m.type("LINE!SAY\r");
  m.runUntil(() => m.waitingForInput() && lineMax(m) === 20, 100_000_000, "LINE");
  assert.notEqual(m.read(m.sym("TsPos")), 0);
  m.reset();
  m.runUntil(() => m.ready(), 200_000_000, "cold prompt");
  assert.equal(said(m.text(0)), 0);
  assert.equal(said(at(m, "SAY!SAY")), 2);
});

test("a warm boot during prompt input cannot turn a character count into a suffix", () => {
  const m = shellMachine(card());
  at(m, "ECHO ECHO leak");
  m.type("12345");
  m.runUntil(() => m.waitingForInput() && lineCount(m) === 5, 20_000_000, "partial line");
  const from = m.output.length;
  m.cpu.cpu.pc = 0;
  m.runUntil(() => m.ready(), 100_000_000, "warm prompt");
  assert.doesNotMatch(m.text(from), /leak/);
  assert.equal(said(at(m, "SAY!SAY")), 2);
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

test("failed warm flush drops the suffix and preserves the write across shell reload", () => {
  const image = card(pendingSayFiles());
  const m = shellMachine(image);
  const fault = pendingSayFailure(m, image);
  const out = at(m, "SAY!SAY!TYPE HELLO.TXT");
  assert.match(out, /Write pending/);
  assert.equal(said(out), 1);
  assert.doesNotMatch(out, /hello\r\nthere/);
  fault.assertPending();
  fault.release();
  at(m, "");
  fault.assertRecovered();
});

test("STARTUP.CMD loads drivers and COMs even if the selected shell is missing", () => {
  for (const present of [true, false]) {
    const image = shellCard({
      "SHELL.COM": present ? shell : null,
      "VDP.SVC": VDP_SVC,
      "NEXT.COM": chain("SAY"),
    }, { startup: ["SHELL.COM", "VDP.SVC", "NEXT.COM", "SAY!SAY", "F &SAY", "SAY.COM"] });
    const m = shellMachine(image, { matrix: true, tms: true });
    const text = m.text(0);
    assert.equal(m.read(m.sym("STPOS")) & 1, Number(present));
    assert.equal(m.read(m.sym("SOPEN")), 0);
    assert.deepEqual(owners(m).map(o => o.name), ["VDP"]);
    assert.equal(said(text), 4, text);
    if (!present) assert.match(text, /SHELL\.COM\?/);
    assert.equal(said(at(m, "SAY.COM")), 1, "warm boot leaves startup finished");
    assert.deepEqual(owners(m).map(o => o.name), ["VDP"]);
    assert.deepEqual(m.violations, []);
  }
});

test("one prompt load after startup and after a native chain, no callback header required", () => {
  const m = shellMachine(card({ "NEXT.COM": chain("SAY!SAY") }, ["SHELL.COM", "ECHO Start!SAY"]));
  const load = m.sym("tsLoad");
  const step = m.step.bind(m);
  let count = 0;
  m.step = () => {
    if (m.pc === load) count++;
    return step();
  };
  m.reset();
  m.runUntil(() => m.ready(), 200_000_000, "interactive COM");
  assert.equal(count, 1);
  assert.equal(said(at(m, "SAY!F &SAY !NEXT!SAY")), 3);
  assert.equal(count, 2);
  // This replacement has only a BDOS 47 call. Its line must run before
  // any attempt to restore it. EXIT avoids requesting another line.
  const other = shellMachine(card({ "SHELL.COM": chain("SAY!EXIT") }));
  assert.equal(said(other.text(0)), 1);
  assert.equal(other.read(other.sym("STPOS")) & 1, 0);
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

test("a minimal replacement shell needs only BDOS 2, 9, 10, 26, 47 and 108", async () => {
  const min = (await program("minshell")).bytes;
  assert.equal(min.length, 99, "one record");
  const image = shellCard({ "SHELL.COM": min, "RUN.CMD": startupFile("SAY", "SAY") }, { startup: ["SHELL.COM"] });
  const m = shellMachine(image, { noWait: true });
  // Every BDOS call made from the replacement's own image while it is loaded.
  const calls = new Set(), step = m.step.bind(m);
  const loaded = () => min.every((b, i) => i >= 8 || m.read(0x100 + i) === b);
  let from = 0;
  m.step = () => {
    // A call or a jump to 0005h from inside the image.
    if (m.pc === 5 && from >= 0x100 && from < 0x100 + min.length && loaded()) calls.add(m.cpu.cpu.c);
    from = m.pc;
    return step();
  };
  const re = /\r\nmin>$/;
  m.runUntil(() => m.waitingForInput() && re.test(m.text(0)), 900_000_000, "the replacement's prompt");
  const top = word(m, 6);
  const selected = () => m.read(m.sym("STPOS")) & 1;
  assert.equal(said(at(m, "SAY!F &SAY !SAY", { re })), 2);
  assert.equal(said(at(m, "RUN", { re })), 2, "a script runs under it");
  assert.match(at(m, "ECHO Mixed", { re }), /\nMixed\r/);
  // A full line ends the input without Return.
  m.mark = m.output.length;
  m.type(`ECHO ${"x".repeat(122)}`);
  m.runUntil(() => m.waitingForInput() && re.test(m.text(m.mark)), 900_000_000, "the prompt after a line of 127 characters");
  assert.match(m.text(m.mark), new RegExp(`\\n${"x".repeat(122)}\\r`), "a line of 127 characters");
  assert.match(at(m, "DIR /W", { re }), /^DIR \/W\r\r\nDIR \/W\?\r\n\r\nmin>$/);
  assert.equal(code(m), 0xff00);
  assert.match(at(m, "A:SHELL.COM TYPE X", { re }), /\nTYPE X\?\r/, "an explicit utility");
  assert.equal(code(m), 0xff00);
  assert.equal(said(at(m, "DIR &SAY !SAY", { re })), 1);
  assert.equal(said(at(m, "", { re })), 0);
  assert.equal(said(at(m, "\x1b[A", { re })), 1, "history at the first BDOS 10");
  // One Ctrl+C keeps the shell: three prompt loads in a row with no line
  // leave it (shell-repairs.test.mjs). The Return after it is an empty line.
  at(m, "\x03", { re });
  assert.equal(selected(), 1, "Ctrl+C at its prompt loads it again");
  assert.equal(word(m, 6), top);
  assert.match(at(m, "EXIT"), /\r\nA:\S*>$/);
  assert.equal(selected(), 0);
  assert.match(at(m, "A:SHELL.COM", { re }), re);
  assert.equal(selected(), 1);
  assert.deepEqual([...calls].sort((a, b) => a - b), [2, 9, 10, 26, 47, 108]);
  for (const exit of [[0xc9], [0xc3, 0, 0], [0x0e, 0, 0xcd, 5, 0]]) {
    const left = shellMachine(card({ "SHELL.COM": Uint8Array.from(exit) }));
    assert.equal(left.read(left.sym("STPOS")) & 1, 0, "a return without a line leaves the shell");
    assert.equal(said(at(left, "SAY")), 1);
  }
  assert.deepEqual(owners(m), []);
  assert.deepEqual(m.violations, []);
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
const run = (m, line) => at(m, line, { re: P });
const quiet = m => !m.read(m.sym("SOPEN")) && !m.read(m.sym("TsPos"));

// SP: makes the FCB's file and writes its record 1000 by BDOS 34, then
// closes it: a sparse file. S35: BDOS 35 on the FCB.
const SP = Uint8Array.from([0x11, 0x5c, 0x00, 0x0e, 22, 0xcd, 0x05, 0x00, 0x21, 0xe8, 0x03, 0x22, 0x7d, 0x00, 0xaf, 0x32, 0x7f, 0x00,
  0x11, 0x5c, 0x00, 0x0e, 34, 0xcd, 0x05, 0x00, 0x11, 0x5c, 0x00, 0x0e, 16, 0xcd, 0x05, 0x00, 0xc9]);
// The shell's next load parses its own empty tail into 005Ch, so S35 copies
// the result to 7000h-7002h, above anything SHELL.COM touches.
const S35 = Uint8Array.from([0x11, 0x5c, 0x00, 0x0e, 35, 0xcd, 0x05, 0x00, 0x2a, 0x7d, 0x00, 0x22, 0x00, 0x70, 0x3a, 0x7f, 0x00, 0x32, 0x02, 0x70, 0xc9]);
const bdos35 = (m, name) => (run(m, `S35 ${name}`), m.read(0x7000) | (m.read(0x7001) << 8) | (m.read(0x7002) << 16));
/**
 * DIR's rows as [name.type, size], past the pager's [more] and its erasing.
 * A row is twenty columns: the name in twelve, the size in eight. A line
 * that looks like a row and isn't that wide fails here, so no row is lost.
 */
function rows(t) {
  const found = [];
  for (const l of t.replaceAll("[more]\r      \r", "").split(/\r\n|\r/)) {
    const spaced = /^[^:>\x00-\x1f]*\S[^:>\x00-\x1f]* +\d+$/.test(l);
    const touching = /^[^ .:>\x00-\x1f]{1,8}\.[^ .:>\x00-\x1f]{3}\d+$/.test(l);
    if (!spaced && !touching) continue;
    assert.equal(l.length, 20, `a row's width: ${JSON.stringify(l)}`);
    assert.match(l.slice(12), /^ *\d{1,8}$/, "the size's eight columns");
    found.push([l.slice(0, 12).trimEnd(), +l.slice(12)]);
  }
  return found;
}

/** Type LINE and run to the prompt, answering each [more] with a space. */
function listing(m, line) {
  m.mark = m.output.length;
  m.type(`${line}\r`);
  const more = () => /\[more\]$/.test(m.text(m.mark));
  for (;;) {
    m.runUntil(() => (m.waitingForInput() && more()) || (m.ready() && P.test(m.text(m.mark))), 20_000_000_000, line);
    if (!more()) return m.text(m.mark);
    const len = m.output.length;
    m.type(" ");
    m.runUntil(() => m.output.length > len + 12, 400_000_000, "[more]");
  }
}

/** The starter card's A: files, a sparse file and BIG.DAT of four G8M entries on B:, under SHELL (a variant's file). */
function sized(com) {
  const image = four();
  const a = volume(image, "A");
  const starter = new Uint8Array(readFileSync(new URL("../dist/starter.img", import.meta.url)));
  const s = volume(starter, "A");
  for (const f of s.list()) a.write(f.name, s.read(f.name));
  volume(image, "B").write("BIG.DAT", new Uint8Array(100 * 1024).fill(2));
  const m = machine({ image, files: { "SP.COM": SP, "S35.COM": S35 }, shell: com });
  run(m, "SP X.DAT");
  return m;
}

test("S2-9 DIR's sizes are BDOS 35's", () => {
  const m = sized();
  const list = rows(listing(m, "DIR"));
  assert.ok(list.length > 15, `${list.length} rows`);
  for (const [name, size] of list) assert.equal(size, bdos35(m, name) * 128, name);
  assert.deepEqual(rows(run(m, "DIR X.DAT")), [["X.DAT", 128128]], "the sparse file");
  assert.equal(bdos35(m, "X.DAT") * 128, 128128);
  assert.deepEqual(rows(run(m, "DIR B:BIG.DAT")), [["BIG.DAT", 102400]], "four G8M entries");
});

test("S2-9 mutant: the marks pass left out sizes the sparse file and BIG.DAT from their first entries", async () => {
  const m = sized(await transientVariant([["  or (hl)        ; marked\n  ld (hl),a      ; set", "  or (hl)        ; marked\n  nop"]]));
  assert.notDeepEqual(rows(run(m, "DIR X.DAT")), [["X.DAT", 128128]]);
  assert.notDeepEqual(rows(run(m, "DIR B:BIG.DAT")), [["BIG.DAT", 102400]]);
});

test("S2-9 DIR's summary counts the rows and sums their sizes", () => {
  const m = sized();
  const t = listing(m, "DIR");
  const list = rows(t);
  // After [more] the pager returns to column 0 with a CR alone.
  const sum = /\r\n?(\d+) files, (\d+) bytes\r\n/.exec(t);
  assert.ok(sum, t.slice(-120));
  assert.deepEqual([+sum[1], +sum[2]], [list.length, list.reduce((s, [, n]) => s + n, 0)], "the count and the rows' sum");
  assert.match(run(m, "DIR X.DAT"), /\r\n1 file, 128128 bytes\r\n/, "singular for one");
});

test("S2-9 DIR's free space is the card's, with the drive's volume", () => {
  const m = sized();
  assert.match(listing(m, "DIR"), /\r\n\d+ free on A:SYSTEM\r\n/);
  // B: as the PC wrote it, untouched since: BDOS 46's records times 128 are the card's free blocks.
  const free = /\r\n(\d+) free on B:WORK\r\n/.exec(run(m, "DIR B:BIG.DAT"));
  assert.ok(free, "the drive's volume");
  assert.equal(+free[1], volume(m.sdImage, "B").freeBytes(), "the card's free bytes");
});

/** WORK on B: with F00.DAT to F29.DAT of 200 bytes, a hidden HID.SYS and BIG.DAT of 100 KiB. */
function onB() {
  const image = four();
  const b = volume(image, "B");
  for (let i = 0; i < 30; i += 1) b.write(`F${String(i).padStart(2, "0")}.DAT`, new Uint8Array(200).fill(1));
  b.write("HID.SYS", new Uint8Array(300), { system: true });
  b.write("BIG.DAT", new Uint8Array(100 * 1024).fill(2));
  return machine({ image });
}

test("S2-9 DIR takes a pattern and a drive, passes over a hidden file and pauses at [more]", () => {
  const m = onB();
  const t = run(m, "DIR b:f1?.dat");
  assert.equal(rows(t).length, 10);
  assert.ok(rows(t).every(([n, s]) => /^F1\d\.DAT$/.test(n) && s === 256), t);
  assert.match(t, /\r\n10 files, 2560 bytes\r\n/);
  assert.match(run(m, "DIR B:HID.SYS"), /\r\n0 files, 0 bytes\r\n/, "a SYS file is passed over");
  assert.ok(!rows(listing(m, "DIR B:*.*")).some(([n]) => n === "HID.SYS"));
  m.mark = m.output.length;
  m.type("DIR B:\r");
  m.runUntil(() => /\[more\]$/.test(m.text(m.mark)), 400_000_000, "[more]");
  const before = rows(m.text(m.mark)).length;
  m.type(" ");
  m.runUntil(() => m.ready() && P.test(m.text(m.mark)), 400_000_000, "the end");
  assert.ok(before >= 20 && before < 31, `${before} rows before [more]`);
  assert.match(m.text(m.mark), /\r\n31 files, /);
});

test("S2-9 DIR with no match succeeds with no file", () => {
  const m = machine();
  assert.match(run(m, "DIR *.ZZZ"), /\r\n0 files, 0 bytes\r\n[\d,]+ free on A:/);
  assert.equal(code(m), 0, "an empty listing succeeds");
  assert.match(run(m, "DIR C:"), /\r\n0 files, 0 bytes\r\n[\d,]+ free on C:/, "an empty drive");
});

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

test("S2-10 mutant: MP, PAUSE ignoring ^C, runs the script's next line", () => {
  // The ROM's PAUSE: CP 3 after its key made CP FFh.
  const rom = romMutant((b, at) => { b[find(b, at("PAU1"), [0xfe, 0x03, 0xc2], 24) + 1] = 0xff; });
  assert.match(pause("\x03", { opts: rom }).text, /two\r\n/);
});

test("S2-10 a program's tail is folded to upper case", () => {
  // TL copies its tail at 0080h to 4000h.
  const TL = Uint8Array.from([0x21, 0x80, 0x00, 0x11, 0x00, 0x40, 0x01, 0x80, 0x00, 0xed, 0xb0, 0xc9]);
  const m = machine({ files: { "TL.COM": TL } });
  run(m, "tl hello World");
  const tail = String.fromCharCode(...Array.from({ length: m.read(0x4000) }, (_, i) => m.read(0x4001 + i)));
  assert.equal(tail, " HELLO WORLD");
});
