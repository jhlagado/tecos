// What is left of the CCP's own commands once nested levels went: CCP and EXIT
// are names like any other, UNLOAD is last in, first out, the freed pages of
// EXPAND 1 stay free, DEL is ERA by another name under the shell, and a
// program's and a warm boot's route to the prompt. The minimal ROM CCP's
// own tests are at the end. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { Machine } from "./lib/machine.mjs";
import { execFile as executableService } from "./lib/mon3.mjs";
import { at as shellAt } from "./lib/shell.mjs";
import { withTransient } from "./lib/transient.mjs";
import { PUT_COM, TEST_CLOCK, boot, marked, service, romFor, standardCard, startupFile, volume, withMarks } from "./lib/fixtures.mjs";

const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);
const SAY = Uint8Array.from([0x1e, 0x43, 0x0e, 0x02, 0xcd, 0x05, 0x00, 0xc9]); // prints C

/** A machine with RES.SVC and FILES on A:; with SHELL, booted with SHELL.COM holding the prompt. */
async function machine(files = {}, { shell = false, ...opts } = {}) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("RES.SVC", await service("res"));
  for (const [n, b] of Object.entries(files)) a.write(n, b);
  if (shell) withTransient(image);
  return boot(image, opts);
}

test("UNLOAD is refused with no resident, and removes residents last in, first out", async () => {
  const m = await machine();
  assert.match(m.command("UNLOAD"), /UNLOAD\?/);
  const stub = word(m, 6);
  m.command("RES.SVC");
  m.command("RES.SVC");
  assert.equal(word(m, 6), (stub & 0xff00) - 0x200);
  m.command("UNLOAD");
  assert.equal(word(m, 6), (stub & 0xff00) - 0x100);
  m.command("UNLOAD");
  assert.equal(word(m, 6), stub);
  assert.match(m.command("UNLOAD"), /UNLOAD\?/);
  assert.deepEqual(m.violations, []);
});

test("startup lines go on after ^C at a program", async () => {
  const WAIT = Uint8Array.from([0x0e, 0x01, 0xcd, 0x05, 0x00, 0xc9]); // reads a key
  const image = standardCard();
  const a = volume(image, "A");
  a.write("WAIT.COM", WAIT);
  withTransient(withMarks(image, 3), "WAIT", "TYPE 3"); // the shell runs the lines after its own
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK });
  m.expect(/WAIT\r/, { from: 0, maxCycles: 200_000_000 });
  m.type("\x03");
  m.runUntil(() => m.ready(), 400_000_000, "the prompt");
  assert.equal(marked(m), 3, "the next line ran");
});

test("a ROM built-in name is never shadowed by a same-named script: TYPE, ERA, REN, CON and UNLOAD", async () => {
  for (const name of ["TYPE", "ERA", "REN", "CON", "UNLOAD"]) {
    const m = await machine({ [`${name}.CMD`]: startupFile("ECHO SCRIPT_RAN") }, { shell: true });
    assert.match(shellAt(m, `${name}.CMD`), /SCRIPT_RAN/, `${name}.CMD still names the script`);
    assert.doesNotMatch(shellAt(m, name.toLowerCase()), /SCRIPT_RAN/, `${name.toLowerCase()} in lower case reaches the ROM's built-in`);
    assert.doesNotMatch(shellAt(m, name), /SCRIPT_RAN/, `${name} typed bare reaches the ROM's built-in`);
    assert.deepEqual(m.violations, []);
  }
});

test("bare names search COM then SVC then CMD and preserve explicit types", async () => {
  const svc = await executableService();
  const script = startupFile("ECHO SCRIPT_OK");
  for (const shell of [false, true]) {
    const run = (m, line) => shell ? shellAt(m, line) : bareAt(m, line); // to the prompt a script ends at
    const com = await machine({ "JOB.COM": SAY, "JOB.SVC": svc, "JOB.CMD": script }, { shell });
    assert.match(run(com, "job"), /C\r\n/);
    assert.doesNotMatch(run(com, "JOB.COM"), /EXEC|SCRIPT_OK/);
    assert.match(run(com, "JOB.SVC P"), /EXEC/);
    const serviceOnly = await machine({ "JOB.SVC": svc, "JOB.CMD": script }, { shell });
    assert.match(run(serviceOnly, "job P"), /EXEC/);
    assert.match(run(serviceOnly, "JOB.COM"), /JOB\.COM\?/);
    assert.match(run(serviceOnly, "JOB."), /JOB\.\?/);
    const cmd = await machine({ "JOB.CMD": script }, { shell });
    const output = run(cmd, "job");
    assert.match(output, /SCRIPT_OK/, "the ROM opens the script, with the shell or without");
    assert.deepEqual([com.violations, serviceOnly.violations, cmd.violations], [[], [], []]);
  }
});

test("an SVC falls back to A: as a COM does: bare and .SVC names from B: install A:'s, an explicit B: doesn't", async () => {
  const svc = await executableService();
  for (const shell of [false, true]) {
    for (const line of ["JOB P", "JOB.SVC P"]) {
      const m = await machine({ "JOB.SVC": svc }, { shell });
      const run = (text) => shell ? shellAt(m, text) : m.command(text);
      run("B:");
      assert.match(run(line), /EXEC/, `${line} at B: finds A:JOB.SVC`);
      assert.match(run("JOB P"), /EXEC/, "and enters the installed one from B:");
      assert.deepEqual(m.violations, []);
    }
    const named = await machine({ "JOB.SVC": svc }, { shell });
    const run = (text) => shell ? shellAt(named, text) : named.command(text);
    run("B:");
    assert.match(run("B:JOB P"), /B:JOB\?/, "a named drive is searched alone");
    assert.match(run("B:JOB.SVC P"), /B:JOB\.SVC\?/, "for an explicit .SVC too");
    assert.deepEqual(named.violations, []);
  }
});

test("REN takes one drive from either name, and a name on another drive is refused", async () => {
  const m = await machine({ "SAME.DAT": SAY, "PUT.COM": PUT_COM }, { shell: true }); // REN and DIR's count are the shell's
  m.command("PUT 1 B:OLD.COM");
  m.command("PUT 1 B:X.COM");
  assert.match(m.command("REN X.COM=B:OLD.COM"), /FILE EXISTS/);
  assert.match(m.command("DIR B:"), /OLD\.COM[\s\S]*2 files/);
  m.command("REN Y.COM=B:OLD.COM");
  assert.match(m.command("DIR B:Y.COM"), /Y\.COM/);
  m.command("REN B:Z.COM=X.COM");
  assert.match(m.command("DIR B:Z.COM"), /Z\.COM/);
  assert.match(m.command("DIR B:X.COM"), /\b0 files, /);
  assert.match(m.command("REN B:SAME.DAT=A:SAME.DAT"), /B:SAME\.DAT=A:SAME\.DAT\?/);
  assert.match(m.command("DIR SAME.DAT"), /SAME\.DAT/);
  m.command("B:");
  m.command("REN T.COM=Y.COM");
  assert.match(m.command("DIR T.COM"), /T\.COM/);
});

test("ERA *.* answered with - erases nothing, and the Return after it ends the answer (KE-149)", async () => {
  const m = await machine({ "PUT.COM": PUT_COM }, { shell: true }); // ERA is the shell's
  m.command("PUT 1 B:KEEP.COM");
  const from = m.output.length;
  m.type("ERA B:*.*\r");
  m.expect(/ALL \(Y\/N\)\?/, { from, maxCycles: 100_000_000 });
  m.runUntil(() => m.waitingForInput(), 100_000_000, "the answer");
  m.type("-\r"); // 2Dh folds to 0Dh: once it was taken for Return, and the real one reached the prompt
  m.expect(/A(:\S*)?>$/, { from, maxCycles: 50_000_000 });
  const end = m.cycles + 20_000_000; // time for a stray Return to reach the prompt
  m.runUntil(() => m.cycles >= end, 30_000_000, "a pause");
  assert.equal((m.text(from).match(/A(:\S*)?>/g) ?? []).length, 1, `one prompt after the answer: ${JSON.stringify(m.text(from))}`);
  assert.match(m.command("DIR B:"), /KEEP\.COM/);
});

const code = (m) => word(m, m.sym("PRGCODE"));

test("SH11 DEL is ERA by another name: it erases a file, and a file pattern, as ERA does", async () => {
  const m = await machine({ "PUT.COM": PUT_COM }, { shell: true });
  for (const n of ["ONE.COM", "TWO.COM", "KEEP.DAT"]) m.command(`PUT 1 B:${n}`);
  assert.equal(m.command("DEL B:ONE.COM"), "DEL B:ONE.COM\r\r\nA:SYSTEM>");
  assert.equal(m.command("ERA B:TWO.COM"), "ERA B:TWO.COM\r\r\nA:SYSTEM>");
  assert.match(m.command("DIR B:"), /^DIR B:\r\r\n\r\nKEEP\.DAT +256\r\n1 file, /);
  for (const n of ["ONE.COM", "TWO.COM"]) m.command(`PUT 1 B:${n}`);
  m.command("DEL B:*.COM"); // a pattern short of *.* asks nothing
  assert.match(m.command("DIR B:"), /^DIR B:\r\r\n\r\nKEEP\.DAT +256\r\n1 file, /);
  assert.equal(m.command("DEL B:NONE.COM"), m.command("ERA B:NONE.COM").replace("ERA", "DEL"), "a missing file, the same answer");
  assert.deepEqual(m.violations, []);
});

test("SH11 DEL *.* asks ALL (Y/N)? as ERA *.* does: N keeps the files, Y erases them", async () => {
  const m = await machine({ "PUT.COM": PUT_COM }, { shell: true });
  m.command("PUT 1 B:KEEP.COM");
  const ask = (line, answer) => {
    const from = m.output.length;
    m.type(`${line}\r`);
    m.expect(/ALL \(Y\/N\)\?/, { from, maxCycles: 100_000_000 });
    m.runUntil(() => m.waitingForInput(), 100_000_000, "the answer");
    m.type(`${answer}\r`);
    m.expect(/A(:\S*)?>$/, { from, maxCycles: 50_000_000 });
    return m.text(from);
  };
  const del = ask("DEL B:*.*", "n");
  assert.equal(del, ask("ERA B:*.*", "n").replace("ERA", "DEL"), "the same question and answer");
  assert.equal(code(m), 0, "N is an answer, not a failure");
  assert.match(m.command("DIR B:"), /\r\nKEEP\.COM +256\r\n1 file, /);
  ask("DEL B:*.*", "y");
  assert.match(m.command("DIR B:"), /\b0 files, /);
});

// --- The minimal ROM CCP ---------------------------------------------------

 // abi.inc's declarations before the shell hook, its comment lines left out

test("SH1 keytab", () => {
  const { rom, symbols } = romFor();
  const names = [];
  for (let i = symbols.get("KEYTAB") - 0xc000; rom[i]; i += 3) {
    let n = "";
    for (; rom[i]; i += 1) n += String.fromCharCode(rom[i]);
    names.push(n);
  }
  assert.deepEqual(names, ["ECHO", "PAUSE", "CD", "CON", "UNLOAD"], "KEYTAB holds the CCP's built-ins, ECHO and PAUSE first at ABI 6.7, TYPE, ERA and REN the shell's, DIR and CLS SHELL.COM's at ABI 6.8, and nothing else");
});

const LONG = Buffer.from(Array.from({ length: 40 }, (_, i) => `line ${i}\r\n`).join("") + "\x1a", "latin1");

test("SH2 the CCP pages on serial too: 40 lines of the shell's TYPE wait at [more] after 23", async () => {
  const m = await machine({ "L.TXT": LONG }, { shell: true });
  m.mark = m.output.length;
  m.type("TYPE L.TXT\r");
  const t = m.expect(/\[more\]$/, { maxCycles: 900_000_000 });
  assert.equal((t.match(/line \d+/g) ?? []).length, 23, "24 rows on serial, one for [more]");
  m.type(" ");
  assert.equal((m.expect(/\r\n[A-P](:\S*)?>$/, { maxCycles: 900_000_000 }).match(/line \d+/g) ?? []).length, 17, "the rest");
  assert.deepEqual(m.violations, []);
});


/** Type LINE and run until the bare prompt reads a line again. */
function bareAt(m, line) {
  const from = m.output.length;
  m.type(`${line}\r`);
  m.runUntil(() => m.ready() && /\r\n\d*[A-P](:\S*)?>$/.test(m.text(from)), 400_000_000, line);
  return m.text(from);
}

/** The build's ROM with EDIT(bytes, at) applied. */

/** DIR /W on a 40-column VDP (VDP.SVC by a CON VDP 40 startup line) under SHELL (the build's SHELL.COM when not given): its listing. */

// The bare CCP has no code that looks for ! in a function 47 line, so a
// mutant that splits there would be new code, not a change: "SH3 47 runs
// whole" holds the behaviour.
