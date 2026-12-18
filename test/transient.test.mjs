import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { transientShell, transientStarter } from "../tools/transient.mjs";
import { GLCD_SVC, VDP_SVC, service, standardCard, startupFile, volume } from "./lib/fixtures.mjs";
import { check, pinned } from "./lib/inputs.mjs";
import { pendingSayFiles, pendingSayFailure } from "./lib/pending-say.mjs";
import { lineCount, lineMax } from "./lib/line.mjs";
import { program } from "./lib/fixtures.mjs";
import { LINEP, at, chain, code, owners, shellCard, shellMachine, word } from "./lib/shell.mjs";

const shell = await transientShell();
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

test("the shell leaves five more pages with each display installed and EXIT retains the driver", () => {
  for (const [display, file, opts] of [["GLCD", GLCD_SVC, { matrix: true, glcd: true }], ["VDP", VDP_SVC, { matrix: true, tms: true }]]) {
    const driver = display + ".SVC";
    const boot = name => shellMachine(card({ [driver]: file }, [name, driver]), opts);
    const old = boot("SHELL.SVC");
    const m = boot("SHELL.COM");
    const top = word(m, 6);
    assert.equal(top - word(old, 6), 1280);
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

test("the starter boots without installing SHELL.SVC and npm run transient leaves it unchanged", () => {
  const starter = readFileSync(new URL("../dist/starter.img", import.meta.url));
  const image = transientStarter(starter, shell);
  assert.ok(Buffer.from(image).equals(starter), "the standard card already selects SHELL.COM");
  const m = shellMachine(image);
  assert.ok(m.text(0).endsWith("A:SYSTEM>"));
  assert.deepEqual(owners(m), []);
  assert.doesNotMatch(m.text(0), /(?:GLCD|VDP)\.SVC\?/);
  assert.match(at(m, "TYPE MISSING.TXT !ECHO ready"), /\nready\r/);
});

test("the transient tool converts a resident-shell card on each volume with STARTUP.CMD", () => {
  const image = standardCard([{ geometry: "G1M", label: "OTHER" }]);
  for (const label of ["A", "OTHER"]) volume(image, label).write("STARTUP.CMD", startupFile(label === "A" ? "SHELL.SVC" : " A:SHELL.SVC ", "TYPE HELLO.TXT"));
  const card = transientStarter(image, shell);
  for (const label of ["A", "OTHER"]) {
    assert.equal(Buffer.from(volume(card, label).read("STARTUP.CMD")).toString("latin1").split("\x1a")[0], "SHELL.COM\r\nTYPE HELLO.TXT\r\n", label);
    assert.ok(Buffer.from(volume(card, label).read("SHELL.COM").subarray(0, shell.length)).equals(Buffer.from(shell)), label);
  }
  assert.ok(Buffer.from(transientStarter(card, shell)).equals(Buffer.from(card)), "a second pass changes nothing");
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

test("a resident hook takes precedence and resetting discards a pending suffix", () => {
  const m = shellMachine(card({ "LINE.COM": LINEP }));
  m.type("LINE!SAY\r");
  m.runUntil(() => m.waitingForInput() && lineMax(m) === 20, 100_000_000, "LINE");
  assert.notEqual(m.read(m.sym("TsPos")), 0);
  m.reset();
  m.runUntil(() => m.ready(), 200_000_000, "cold prompt");
  assert.equal(said(m.text(0)), 0);
  assert.equal(said(at(m, "SAY!SAY")), 2);
  assert.equal(said(at(m, "SHELL.SVC!SAY")), 0);
  assert.deepEqual(owners(m).map(o => o.name), ["SHELL"]);
  at(m, "UNLOAD");
  assert.equal(m.read(m.sym("STPOS")) & 1, 0);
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
      "SHELL.SVC": null,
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
  const image = shellCard({ "SHELL.COM": min, "RUN.CMD": startupFile("SAY", "SAY") }, { startup: ["SHELL.COM"], shell: null });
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
