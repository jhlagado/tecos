// What is left of the CCP's own commands once nested levels went: CCP and EXIT
// are names like any other, UNLOAD is last in, first out, the freed pages of
// EXPAND 1 stay free, DEL is ERA by another name under the shell, and a
// program's and a warm boot's route to the prompt. The minimal ROM CCP's
// own tests are at the end. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { EXPAND1_WRITES, Machine } from "./lib/machine.mjs";
import { execFile as executableService } from "./lib/mon3.mjs";
import { at as shellAt } from "./lib/shell.mjs";
import { SHELL_COM, withTransient } from "./lib/transient.mjs";
import { AREA_COM, PUT_COM, ROOT, TEST_CLOCK, abi5Declarations, asPinned, beforeLcdApi, boot, marked, putBytes, service, romFor, standardCard, startupFile, volume, withDisplay, withMarks, beforeLcdConsole } from "./lib/fixtures.mjs";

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

for (const name of ["CCP", "EXIT", "SAVE", "USER"]) {
  test(`${name} says so with no file, and runs a file of that name`, async () => {
    const none = await machine();
    assert.match(none.command(name), new RegExp(`${name}\\?`));
    const m = await machine({ [`${name}.COM`]: SAY });
    assert.match(m.command(name), /C\r\n/);
    assert.deepEqual([m.violations, m.read(4)], [[], 0], "no level, and the same drive");
  });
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

test("nothing is kept for a level: the ROM header ends after the retired entry and the page at BE00h is free", async () => {
  const m = await machine({}, { ram96: true });
  assert.equal(m.sym("ABIEND"), m.sym("OLDSVC") + 3);
  assert.deepEqual(m.violations, []);
});

test("SH11 a write to BD00h-BFFFh in EXPAND 1 fails the host's watch: the history's page is free", async () => {
  const m = await machine();
  const poke = (a) => {
    // EXPAND 1 in view, one byte written, EXPAND 0 back, from a stub in page zero.
    [0x3e, 0x05, 0xd3, 0xff, 0x3e, 0xa5, 0x32, a & 0xff, a >> 8, 0x3e, 0x01, 0xd3, 0xff, 0x18, 0xfe].forEach((v, i) => m.write(0x60 + i, v));
    const { pc, sp } = m.cpu.cpu;
    Object.assign(m.cpu.cpu, { pc: 0x60, sp: 0x100 });
    m.runUntil(() => m.pc === 0x6d, 1_000_000, "the stub");
    Object.assign(m.cpu.cpu, { pc, sp });
  };
  for (const a of [0xbd00, 0xbdff, 0xbe00, 0xbeff, 0xbf00, 0xbfff]) poke(a);
  assert.deepEqual(m.expand1Writes.map((w) => w.addr), [0xbd00, 0xbdff, 0xbe00, 0xbeff, 0xbf00, 0xbfff]);
  for (const w of m.expand1Writes) EXPAND1_WRITES.splice(EXPAND1_WRITES.indexOf(w), 1); // these were asked for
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

test("ERA frees each directory entry's blocks once", async () => {
  const m = await machine({ "ONE.DAT": Buffer.alloc(128) }, { shell: true }); // ERA is the shell's
  let frees = 0;
  const free = m.sym("FREEENT");
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === free) frees += 1;
    return step();
  };
  m.command("ERA ONE.DAT");
  assert.equal(frees, 1);
});

test("unsupported explicit types stop before COM loading and preserve application memory", async () => {
  const m = await machine({ "ONE.COM": SAY });
  const canary = Uint8Array.from({ length: 128 }, (_, i) => i ^ 0xa5);
  canary.forEach((b, i) => m.write(0x100 + i, b));
  let loads = 0;
  const load = m.sym("LOADCOM"), step = m.step.bind(m);
  m.step = () => { if (m.pc === load) loads++; return step(); };
  for (const name of ["ONE.DRV", "ONE.CMD", "ONE.BIN", "ONE.C", "ONE.CO", "ONE.COX", "ONE.SV", "ONE.SVX", "one.cmd", "A:ONE.CMD", "B:ONE.CMD", "TWO.DRV"]) {
    assert.match(m.command(name), new RegExp(`${name.toUpperCase().replaceAll(".", "\\.")}\\?`));
    assert.equal(loads, 0, `${name}: no COM load attempt`);
    assert.deepEqual(Uint8Array.from({ length: 128 }, (_, i) => m.read(0x100 + i)), canary, name);
    assert.equal(word(m, m.sym("PRGCODE")), 0xff00, name);
  }
  assert.deepEqual(m.violations, []);
});

test("bare and explicit COM still execute while shell CMD selects the script", async () => {
  const m = await machine({ "ONE.COM": SAY });
  assert.match(m.command("ONE"), /C\r\n/);
  assert.match(m.command("ONE.COM"), /C\r\n/);
  assert.match(m.command("A:ONE.COM"), /C\r\n/);
  assert.match(m.command("ONE."), /C\r\n/);
  m.command("B:");
  assert.match(m.command("ONE.COM"), /C\r\n/, "missing unqualified COM falls back to A");
  assert.match(m.command("B:ONE.COM"), /B:ONE\.COM\?/, "explicit drive prevents fallback");
  m.command("A:");
  const before = word(m, 6);
  assert.doesNotMatch(m.command("RES.SVC"), /RES\.SVC\?/);
  assert.ok(word(m, 6) < before, "explicit SVC still installs its service");
  const shell = await machine({ "JOB.COM": SAY, "JOB.CMD": startupFile("ECHO SCRIPT_OK") }, { shell: true });
  const out = shellAt(shell, "JOB.CMD");
  assert.match(out, /SCRIPT_OK/);
  assert.doesNotMatch(out, /\r\nC\r\n/);
  assert.deepEqual(shell.violations, []);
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

test("bare search preserves named drives and COM fallback to A before SVC", async () => {
  const svc = await executableService();
  for (const shell of [false, true]) {
    const m = await machine({ "JOB.COM": SAY }, { shell });
    volume(m.sdImage, "B").write("JOB.SVC", svc);
    const run = line => shell ? shellAt(m, line) : m.command(line);
    run("B:");
    assert.match(run("JOB"), /C\r\n/, "A COM precedes current SVC");
    assert.match(run("B:JOB P"), /EXEC/, "explicit drive prevents A fallback");
    assert.match(run("B:MISSING"), /B:MISSING\?/);
    const local = await machine({}, { shell });
    volume(local.sdImage, "B").write("LOCAL.SVC", svc);
    if (shell) shellAt(local, "B:"); else local.command("B:");
    assert.equal(local.read(4) & 15, 1, "B: remains a drive command");
    const out = shell ? shellAt(local, "LOCAL P") : local.command("LOCAL P");
    assert.match(out, /EXEC/, "missing A COM restores current drive before SVC");
    assert.deepEqual([m.violations, local.violations], [[], []]);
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

test("bare search retains resident execution precedence after the SVC file is removed", async () => {
  const m = await machine({ "JOB.SVC": await executableService(), "JOB.CMD": startupFile("ECHO WRONG_SCRIPT") }, { shell: true });
  assert.match(shellAt(m, "JOB"), /EXEC/);
  shellAt(m, "ERA JOB.SVC");
  const again = shellAt(m, "JOB P");
  assert.match(again, /EXEC/);
  assert.doesNotMatch(again, /WRONG_SCRIPT/);
  assert.deepEqual(m.violations, []);
});

test("bare CMD search keeps explicit drives and rejects wildcards", async () => {
  const m = await machine({ "JOB.CMD": startupFile("ECHO WRONG_A") }, { shell: true });
  volume(m.sdImage, "B").write("JOB.CMD", startupFile("ECHO SCRIPT_B"));
  const out = shellAt(m, "B:job");
  assert.match(out, /SCRIPT_B/);
  assert.doesNotMatch(out, /WRONG_A/);
  for (const bad of ["JO*", "JOB?", "B:JO*"]) {
    const refused = shellAt(m, bad);
    assert.doesNotMatch(refused, /WRONG_A|SCRIPT_B/);
    assert.equal(word(m, m.sym("PRGCODE")), 0xff00);
  }
  assert.deepEqual(m.violations, []);
});

test("bare lookup never substitutes CMD after unloadable COM or malformed SVC", async () => {
  for (const bad of ["COM", "SVC"]) {
    const files = { "JOB.CMD": startupFile("ECHO WRONG_SCRIPT"), ["JOB." + bad]: bad === "COM" ? Buffer.alloc(0xc000) : Buffer.alloc(128) };
    if (bad === "COM") files["JOB.SVC"] = await executableService();
    const m = await machine(files, { shell: true });
    const out = shellAt(m, "JOB");
    assert.match(out, /JOB\?/);
    assert.doesNotMatch(out, /EXEC|WRONG_SCRIPT/);
    assert.equal(word(m, m.sym("PRGCODE")), 0xff00);
    assert.deepEqual(m.violations, []);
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

test("ERA *.* answered with Return alone erases nothing and takes no second Return", async () => {
  const m = await machine({ "PUT.COM": PUT_COM }, { shell: true }); // ERA is the shell's
  m.command("PUT 1 B:KEEP.COM");
  const from = m.output.length;
  m.type("ERA B:*.*\r");
  m.expect(/ALL \(Y\/N\)\?/, { from, maxCycles: 100_000_000 });
  m.runUntil(() => m.waitingForInput(), 100_000_000, "the answer");
  m.type("\r");
  m.expect(/A(:\S*)?>$/, { from, maxCycles: 50_000_000 });
  assert.match(m.command("DIR B:"), /KEEP\.COM/);
  const again = m.output.length;
  m.type("ERA B:*.*\r");
  m.expect(/ALL \(Y\/N\)\?/, { from: again, maxCycles: 100_000_000 });
  m.runUntil(() => m.waitingForInput(), 100_000_000, "the answer");
  m.type("y\r");
  m.expect(/A(:\S*)?>$/, { from: again, maxCycles: 50_000_000 });
  assert.match(m.command("DIR B:"), /\b0 files, /);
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

test("SH11 DEL with no name says ? and fails as ERA with none does", async () => {
  const m = await machine({}, { shell: true });
  const era = m.command("ERA");
  const eraCode = code(m);
  assert.equal(m.command("DEL"), era.replace("ERA", "DEL"));
  assert.equal(code(m), eraCode);
  assert.equal(eraCode, 0xff00, "a failed built-in");
});

test("SH11 the built-in DEL comes before a DEL.COM, as ERA before ERA.COM; A:DEL and DEL.COM still run the file", async () => {
  const m = await machine({ "DEL.COM": SAY, "ERA.COM": SAY, "DELETE.COM": SAY }, { shell: true });
  assert.match(m.command("DELETE"), /C\r\n/, "DELETE: a longer word is a file's name, not DEL");
  for (const name of ["DEL", "ERA"]) {
    assert.match(m.command(name), new RegExp(`^${name}\\r\\r\\n\\?\\r\\n`), `${name}: the built-in`);
    assert.match(m.command(`A:${name}`), /C\r\n/, `A:${name}: the file`);
    assert.match(m.command(`${name}.COM`), /C\r\n/, `${name}.COM: the file`);
  }
});

test("the CCP keeps OUTCHAR's column count, and ^P at the prompt is no printer echo", async () => {
  const m = await machine({ "ONE.DAT": Buffer.alloc(128) });
  assert.equal(m.read(m.sym("COLUMN")), "A:SYSTEM>".length, "A:SYSTEM> counted by OUTCHAR: the CCP prints through BDOS function 2");
  let listed = "";
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === m.sym("BLIST")) listed += String.fromCharCode(m.cpu.cpu.c);
    return step();
  };
  assert.match(m.command("\x10ECHO HELLO PRINTER"), /\r\nHELLO PRINTER\r\n/, "^P ignored at the prompt, then the line runs");
  assert.equal(listed, "", "nothing echoed to the list device");
  m.step = step;
});

test("FNPRINT ends at $", async () => {
  // LD DE,MSG / LD C,9 / CALL 5 / RET / MSG: "AB$CD$"
  const m = await machine({ "P9.COM": Uint8Array.from([0x11, 0x09, 0x01, 0x0e, 0x09, 0xcd, 0x05, 0x00, 0xc9, ...Buffer.from("AB$CD$", "latin1")]) });
  const out = m.command("P9");
  assert.match(out, /P9\r\r?\nAB\r?\n?A(:\S*)?>/);
  assert.doesNotMatch(out, /CD/);
});

// --- The minimal ROM CCP ---------------------------------------------------

const ABI_BASE = "d0e4087d17a2d6761ce7f9e4d1d23472a6142d4b6a6b5b9fd0b5a443f87fc949"; // abi.inc's declarations before the shell hook, its comment lines left out
const sha = (b) => createHash("sha256").update(b).digest("hex");
const readText = (n) => readFileSync(resolve(ROOT, n), "utf8");

// abi.inc's names before KD-483/KD-484 renamed the PICO the VDP, and the two
// trailing comments KD-485 restated, HWBGLCD's (the GLCD's console is the
// ROM's) and VDPVER's (the record is VDP.SVC's): with them put back, the
// declarations are as they were (as mon3.test.mjs's KG58).
// ABI 6.6's display flags (KD-488) are taken back first (beforeLcdConsole).
const prePico = (t) => beforeLcdConsole(t)
  .replace(/\bVDP(REG|FIL|WR|RD|WVER|VER|WID|VRB|TPD|TPS|MNT)\b/g, "PICO$1").replace(/\bVDR(1\d\d)\b/g, "PIR$1").replace(/\bVDNT(\d\d)\b/g, "PINT$1")
  .replace("HWBVDP EQU $02  ; cold VDP probe", "HWBPICO EQU $02  ; cold PICO probe").replace("HWBCLM EQU $10   ; VDP claim held", "HWBCLM EQU $10   ; PICO claim held")
  .replace("HWBGLCD EQU $04  ; ROM GLCD console", "HWBGLCD EQU $04  ; GLCD installed").replace("PICOVER EQU 4    ; VDP.SVC's record", "PICOVER EQU 4    ; current ROM record");

test("SH1 rom figure", () => {
  const census = () => JSON.parse(readText("build/tecos/census.json"));
  const first = { ...census(), hash: sha(readFileSync(resolve(ROOT, "build/tecos/tecos.rom"))) };
  execFileSync(process.execPath, [resolve(ROOT, "tools/build.mjs")], { cwd: ROOT, stdio: "pipe" });
  const second = { ...census(), hash: sha(readFileSync(resolve(ROOT, "build/tecos/tecos.rom"))) };
  assert.equal(second.hash, first.hash, "two builds, one image");
  const { used, free, regions } = first.rom;
  // ABI 6.12: TN_ROW with B=0 places the cursor, 2 bytes (16,237 and 147 before).
  // ABI 6.11: TN_ROW in, 84 bytes (16,153 and 231 before).
  // ^S's pause, ^P's printer echo and LISTEN out: output keeps every key typed (16,195 and 189 before).
  // Ctrl+arrows' own tails, ESC [ 1 ; 5 and the letter, add 12 bytes to KBTAILS (16,183 and 201 before).
  // ABI 6.10: the resident shell's hook and services 10, 14, 16 and 28 out (16,368 and 16 before).
  // Sequential write-behind: held lines, HKCHECK's held-line shortcut and HKDEL's marker rule add 84 bytes (16,284 and 100 before).
  // ABI 6.9: TN_FRESH, the history recall kept to its buffer and the count of prompt loads (16,245 and 139 before).
  // ABI 6.8: DIR and CLS out, SHELL.COM's; the line splitter, native chains and the direct service loader in (16,252 and 132 before).
  // Transient command processing adds 482 bytes to the 15,770-byte ROM.
  // A BDOS error reading a script's record closes it (15,763 and 621 before).
  // ABI 6.7: scripts, ECHO and PAUSE in the ROM; TYPE, ERA, REN and PUTDEC out, the shell's (16,229 and 155 before).
  // CON's report names the display in effect, UC1: LCD, UC1: GLCD or CRT: VDP (16,111 and 273 before).
  // ABI 6.6 (KD-488): the LCD's console in the ROM, the GLCD's in GLCD.SVC (16,211 and 173 before).
  // ABI 6.5 (KD-485): the GLCD's console in the ROM, the VDP's in VDP.SVC (16,148 and 236 before);
  // 16,064 and 320 before the GLCD console skipped unchanged cells and words.
  assert.deepEqual([used, free], [16239, 145], "the ROM's bytes used and free");
  const gaps = regions.filter((r) => r.label === "free");
  assert.deepEqual(gaps.map((g) => g.end), [0x10000], "one contiguous free tail");
  assert.ok(first.ram.tpa.bytes >= 47093, `TPA ${first.ram.tpa.bytes} with nothing loaded`); // 46,974 before the ROM's LCD console at ABI 6.6; 47,088 before the ROM's GLCD console's state at ABI 6.5; 47,238 before the CCP's history, pager and labels at ABI 5.6
  // abi.inc differs from before the hook by TN_SHELL's, TN_GLYPH's, COMVEC's, TN_PARSE's and EXRMV's blocks and TN_COUNT alone.
  const abi = asPinned(prePico(readText("src/abi.inc")));
  const block = abi.match(/; Selector 16, once SHELL,[\s\S]*?\nTNSHELL EQU 16\n\n/)[0];
  const glyph = abi.match(/; GLYPH: [\s\S]*?\nTNGLYPH EQU 17\n\n/)[0];
  const comvec = abi.match(/\n; The armed COM launch[\s\S]*?\nCOMVEC EQU \$[0-9A-F]+\n/)[0];
  const parse = abi.match(/; PARSE: [\s\S]*?\nTNPARSE EQU 18\n\n/)[0];
  const exrmv = abi.match(/\n; Execution record state bit 2[\s\S]*?\nEXRMV EQU 2\n/)[0];
  const page = abi.match(/; PAGE: E through the ROM's pager[\s\S]*?\nTNPRMPT EQU 20\n\n/)[0];
  assert.equal(sha(Buffer.from(abi5Declarations(beforeLcdApi(abi).replace(page, "").replace(block, "").replace(glyph, "").replace(parse, "").replace(comvec, "").replace(exrmv, "").replace(/^; ASCII:[\s\S]*?\nTN_ASCII EQU 21\n\n/m, "").replace("TNCOUNT EQU 22", "TNCOUNT EQU 16")), "utf8")), ABI_BASE, "abi.inc's declarations changed only by TN_SHELL, TN_GLYPH, COMVEC, TN_PARSE, EXRMV, TN_PAGE, TN_PRMPT, TN_ASCII and TN_COUNT");
  console.log(`ROM ${used} used, ${free} free, TPA ${first.ram.tpa.bytes}, ${first.hash.slice(0, 16)}`);
});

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

test("SAVE is no built-in: SAVE 1 X.COM says SAVE?, fails and writes no file, at the ROM's prompt and at the shell's", async () => {
  for (const shell of [false, true]) {
    const m = await machine({}, { shell });
    assert.match(m.command("SAVE 1 X.COM"), /^SAVE 1 X\.COM\r\r\nSAVE\?\r\n/, shell ? "the shell" : "the ROM");
    assert.equal(code(m), 0xff00, "a failed command");
    assert.equal(volume(m.sdImage, "A").find("X.COM"), undefined, "no file");
    assert.deepEqual(m.violations, []);
  }
});

test("PUT.COM, the tests' file writer: n pages of a ramp, or of a fill byte, and the usage with no file for a bad operand", async () => {
  const m = await machine({ "PUT.COM": PUT_COM });
  const a = () => volume(m.sdImage, "A");
  assert.match(m.command("PUT 3 RAMP.DAT"), /^PUT 3 RAMP\.DAT\r\r\n\r\nA:\S*>$/, "nothing printed");
  assert.deepEqual(a().read("RAMP.DAT"), putBytes(3));
  assert.deepEqual([...a().read("RAMP.DAT").slice(126, 131)], [126, 127, 1, 2, 3], "byte k of record r is r + k");
  m.command("PUT 2 B:FILL.DAT 165");
  assert.deepEqual(volume(m.sdImage, "B").read("FILL.DAT"), putBytes(2, 165), "every byte the fill");
  m.command("PUT 1 RAMP.DAT 7");
  assert.deepEqual(a().read("RAMP.DAT"), putBytes(1, 7), "an old file of the name is replaced");
  m.command("PUT 0 NONE.DAT");
  assert.equal(a().read("NONE.DAT").length, 0, "no pages: an empty file");
  for (const line of ["PUT", "PUT 2", "PUT X BAD.DAT", "PUT 256 BAD.DAT", "PUT 1 BAD.DAT 256", "PUT 1 BAD.DAT 2X"]) {
    assert.match(m.command(line), /\r\nPUT n NAME \[v\]\r\n/, `${line}: the usage`);
    assert.equal(a().find("BAD.DAT"), undefined, `${line}: no file`);
  }
  assert.deepEqual(m.violations, []);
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

const CHAINP = (text) => { const t = Buffer.from(`${text}\0`, "latin1"); return Uint8Array.from([0x21, 0x11, 0x01, 0x11, 0x80, 0x00, 0x01, t.length, 0x00, 0xed, 0xb0, 0x0e, 47, 0xcd, 0x05, 0x00, 0xc9, ...t]); };
const HELLO = Buffer.from("hello\r\n\x1a", "latin1");
const bareFiles = { "X.COM": SAY, "H.TXT": HELLO, "CH.COM": CHAINP("ECHO hello"), "CH2.COM": CHAINP("ECHO hello!ECHO hello") };

test("SH3 moved names", async () => {
  const m = await machine();
  for (const n of ["COPY H.TXT Y.TXT", "DEL H.TXT", "SERVICES"]) {
    const word0 = n.split(" ")[0];
    assert.match(m.command(n), new RegExp(`\\r\\n${word0}\\?\\r\\n`), `${word0}: a name like any other`);
    assert.equal(code(m), 0xff00);
  }
  const c = await machine({ "COPY.COM": SAY, "DEL.COM": SAY, "SERVICES.COM": SAY });
  for (const n of ["COPY", "DEL", "SERVICES"]) assert.match(c.command(n), /C\r\n/, `${n}.COM runs`);
});

/** Type LINE and run until the bare prompt reads a line again. */
function bareAt(m, line) {
  const from = m.output.length;
  m.type(`${line}\r`);
  m.runUntil(() => m.ready() && /\r\n\d*[A-P](:\S*)?>$/.test(m.text(from)), 400_000_000, line);
  return m.text(from);
}

// The ROM splits every line at ! and at & after a blank, with no shell too.
test("SH3 separators split the bare prompt's line", async () => {
  const m = await machine(bareFiles);
  assert.equal(bareAt(m, "X!ECHO two"), "X!ECHO two\r\r\nC\r\nA:SYSTEM>ECHO two\r\ntwo\r\nA:SYSTEM>", "! separates, each later piece echoed after its own prompt");
  assert.match(bareAt(m, "NONE!X"), /\r\nNONE\?\r\n\r\nA:SYSTEM>X\r\nC\r\n/, "the piece after ! runs whatever the last returned");
  const skipped = bareAt(m, "NONE &X");
  assert.match(skipped, /\r\nNONE\?\r\n/);
  assert.doesNotMatch(skipped, />X\r|C\r\n/, "the piece after & is skipped, unechoed, when the last failed");
  assert.equal(code(m), 0xff00, "and the failure's code stands");
  assert.match(bareAt(m, "X &ECHO two"), /\r\nC\r\nA:SYSTEM>ECHO two\r\ntwo\r\n/, "and runs when it did not");
  assert.match(bareAt(m, "X&TYPE"), /\r\nX&TYPE\?\r\n/, "an & inside a word is text");
  const typed = bareAt(m, "X !TYPE H.TXT");
  assert.match(typed, /\r\nC\r\nA:SYSTEM>TYPE H\.TXT\r\nTYPE\?\r\n/, "TYPE is the shell's: the second piece is refused");
  assert.doesNotMatch(typed, /hello/);
  assert.match(bareAt(m, "&X"), /\r\n&X\?\r\n/, "a line that starts with & is refused whole");
  assert.deepEqual(m.violations, []);
});

test("SH3 explicit CMD requires the shell", async () => {
  const m = await machine(bareFiles);
  assert.match(m.command("X.CMD"), /X\.CMD\?/, "X.CMD cannot run X.COM");
  assert.match(m.command("Y.CMD"), /Y\.CMD\?/);
  assert.equal(code(m), 0xff00);
});

test("SH3 47 lines split as typed lines do", async () => {
  const m = await machine(bareFiles);
  assert.match(bareAt(m, "CH"), /A(:\S*)?>ECHO hello\r\nhello\r\n/, "echoed after the prompt and run");
  const t = bareAt(m, "CH2");
  assert.equal(t, "CH2\r\r\n\r\nA:SYSTEM>ECHO hello\r\nhello\r\nA:SYSTEM>ECHO hello\r\nhello\r\nA:SYSTEM>", "split at !: two commands, each echoed after its own prompt up to its separator");
});

/** The build's ROM with EDIT(bytes, at) applied. */
function romWith(edit) {
  const { rom, symbols } = romFor();
  const bytes = Uint8Array.from(rom);
  edit(bytes, (n) => symbols.get(n) - 0xc000, symbols);
  return { rom: bytes, symbols };
}
const findIn = (b, from, pat, span = 64) => { for (let i = from; i < from + span; i += 1) if (pat.every((x, j) => x === null || b[i + j] === x)) return i; throw new Error("no pattern"); };
async function mutantMachine(mut, files) {
  const image = standardCard();
  const a = volume(image, "A");
  for (const [n, b] of Object.entries(files)) a.write(n, b);
  const m = new Machine({ ...mut, sdImage: image, clock: TEST_CLOCK });
  m.runUntil(() => m.ready(), 400_000_000, "the prompt");
  return m;
}

/** DIR /W on a 40-column VDP (VDP.SVC by a CON VDP 40 startup line) under SHELL (the build's SHELL.COM when not given): its listing. */
function dirAt40(shell = SHELL_COM) {
  const image = standardCard();
  for (const f of ["COPY.COM", "TERM.COM", "PROBE.COM", "MANUAL.TXT", "README.TXT", "X"]) volume(image, "A").write(f, new Uint8Array(300));
  withTransient(image);
  volume(image, "A").write("SHELL.COM", shell);
  withDisplay(image, { tms: true, matrix: true, width: 40 });
  const m = new Machine({ ...romFor(), sdImage: image, tms: true, matrix: true, clock: TEST_CLOCK });
  m.runUntil(() => m.ready(), 400_000_000, "the prompt");
  assert.deepEqual([m.read(m.sym("CONMOD")), m.read(m.sym("VWID"))], [1, 40], "CRT:, VDP.SVC's, at 40 columns");
  return m.command("DIR /W");
}

// The packed listing is SHELL.COM's DIR /W, which asks TN_INFO for the width.
test("SH2 mutant: DIR with its own width removed lays out 80 columns on 40", () => {
  assert.match(dirAt40(), /\r\nCOPY\.COM TERM\.COM PROBE\.COM MANUAL\.TXT\r\nREADME\.TXT /, "packed to 40 columns, the build's");
  // DIRREADY's LD A,L, OR A and JR NZ,DIRW80 made NOPs, so LD A,80 always runs: columns for the serial terminal.
  const mut = Uint8Array.from(SHELL_COM);
  const site = [0x7d, 0xb7, 0x20, 0x02, 0x3e, 80, 0x32];
  const sites = [...mut.keys()].filter((i) => site.every((x, j) => mut[i + j] === x));
  assert.equal(sites.length, 1, "the one width test in SHELL.COM");
  mut.fill(0, sites[0], sites[0] + 4);
  const wide = dirAt40(mut);
  assert.doesNotMatch(wide, /\r\nCOPY\.COM TERM\.COM PROBE\.COM MANUAL\.TXT\r\nREADME\.TXT /);
  assert.match(wide, /\r\nCOPY\.COM TERM\.COM PROBE\.COM MANUAL\.TXT README\.TXT /, "a row of 80 columns' names");
});

test("explicit-type guard bypass reproduces the legacy CMD-to-COM defect", async () => {
  const mut = romWith((b, at) => {
    const from = at("CMDCOM"), to = at("COMTYPE") + 0xc000;
    b[from] = 0xc3; b[from + 1] = to & 0xff; b[from + 2] = to >> 8;
  });
  const m = await mutantMachine(mut, bareFiles);
  assert.match(m.command("X.CMD"), /C\r\n/);
});

test("SH3 mutant: revision 0's function 47 guard refuses the line", async () => {
  const mut = romWith((b, at) => {
    const i = at("FNCHAIN"); // LD HL,(CURDMA) -> JP FNCHNO
    const t = at("FNCHNO") + 0xc000;
    b[i] = 0xc3; b[i + 1] = t & 0xff; b[i + 2] = t >> 8;
  });
  const m = await mutantMachine(mut, bareFiles);
  assert.doesNotMatch(bareAt(m, "CH"), /hello/);
});

// The bare CCP has no code that looks for ! in a function 47 line, so a
// mutant that splits there would be new code, not a change: "SH3 47 runs
// whole" holds the behaviour.
