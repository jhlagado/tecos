// Enter-on-install, execution records, EXRMV, ROM cap and resident MON3.SVC:
// an old switch as a tail, the identity of an installed service, the execution
// entry's contract, ROM mutants and docs checks. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { makeSvc } from "../tools/lib/svc.mjs";
import { GLCD_SVC, VDP_SVC, ROOT, TEST_CLOCK, romFor, startupFile, volume } from "./lib/fixtures.mjs";
import { SHELL_COM } from "./lib/transient.mjs";
import { Machine } from "./lib/machine.mjs";
import { PROMPT, bytesAt, card, code, execFile, line, machine, services, warmTarget, word } from "./lib/mon3.mjs";

const memo = (f) => {
  const made = new Map();
  return (arg = {}) => {
    const k = JSON.stringify(arg);
    if (!made.has(k)) made.set(k, f(arg));
    return made.get(k);
  };
};

/** test/programs/svcexec.asm build: { file, symbols, image, fixups }. */
const execBuild = memo((over = {}) => {
  const defs = { V_NRDY: 0, V_NODEV: 0, V_KEEP: 0, FLAGS: 1, RECVER: 1, ENTER: 1, HDRNAME: '"X       "', ...over };
  return makeSvc(resolve(ROOT, "test/programs/svcexec.asm"), { defs, work: resolve(ROOT, "build/svc") });
});

/** test/programs/svcdemo.asm, no record, with OVER: claims a slot with V_VEC and FLAGS. */
const demoSvc = memo(async (over) => {
  const zero = ["V_FAIL", "V_PROBE", "V_LOAD", "V_UNL", "V_GLVEC", "V_HOOK", "V_HOOKFL", "V_VEC", "V_VECX", "V_VECFL", "V_CHI", "V_CHR", "V_CHN", "V_WB", "V_REMWB", "V_STK", "V_DEP", "V_WILD", "V_LINK", "V_CYCLE", "V_TABLE", "V_NONE", "V_REFUSE", "V_LATE", "V_END", "V_CHAIN", "V_REMWIN", "V_LONG", "V_TWO", "V_HANG"];
  const defs = { ...Object.fromEntries(zero.map((v) => [v, 0])), VECAT: 8, FLAGS: 1, XTRA: 0, STKB: 0, STKI: 0, STKC: 0, DEPTH: 0, HOOKAT: 10, CHAINB: 1, HDRNAME: '"DEMO    "', RECNAME: '"DEMO    "', RECVER: 2, ...over };
  return makeSvc(resolve(ROOT, "test/programs/svcdemo.asm"), { defs, work: resolve(ROOT, "build/svc") });
});

/** svcexec.asm with its record's entry word given a fixup, as a label would: REL.SVC. makeSvc refuses to write it. */

/** FILE with its execution record's version, or its entry offset, changed. */
const patched = (file, edit) => {
  const b = Uint8Array.from(file);
  edit(b);
  return b;
};

/** Every BDOS 15 that M makes, by the name in its FCB: m.opens. */
function countOpens(m) {
  m.opens = [];
  const bentry = m.sym("BENTRY");
  const step = m.step.bind(m);
  m.step = () => {
    const c = m.cpu.cpu;
    if (m.pc === bentry && c.c === 15) {
      const de = (c.d << 8) | c.e;
      const f = String.fromCharCode(...bytesAt(m, de + 1, 11));
      m.opens.push(`${f.slice(0, 8).trimEnd()}.${f.slice(8).trimEnd()}`);
    }
    return step();
  };
  return m;
}
const opensSince = (m, n) => m.opens.slice(n);

/** A machine on a card with FILES on A:, counting opens. OPTS as lib/mon3's machine. */
const boot = (files, opts) => countOpens(machine(card(files), opts));

const snapshot = (m) => Uint8Array.from({ length: 0xc000 }, (_, i) => m.read(i));

/**
 * What a typed command changes and a refusal may: the CCP's line, its FCB and
 * scratch, the CCP's stack, the serial byte and the
 * return code. With LOADED, also what a file's read and a staged load change.
 */
function exclusions(m, { loaded = false } = {}) {
  const s = (n) => m.sym(n);
  const r = {
    "the CCP's line, FCB and scratch": [s("CCPRAM"), s("BDOSRME")],
    "the CCP's stack": [s("CSTKBAS"), s("CSTKTOP")],
    RXCHAR: [s("RXCHAR"), s("RXCHAR") + 1],
    PRGCODE: [s("PRGCODE"), s("PRGCODE") + 2],
  };
  if (loaded) {
    Object.assign(r, {
      "the TPA, where the file is staged": [0x100, word(m, 6) & 0xff00],
      "the BIOS stack": [s("BSTKB"), s("BSTK")],
      "the BIOS's block state": [s("DSKCUR"), s("DRVTAB")],
      DIRBUF: [s("DIRBUF"), s("DIRBUF") + 128],
      LOGINV: [s("LOGINV"), s("LOGINV") + 2],
      "the SD and cache state": [s("SDBYTE"), s("KBMASK")],
      "the keyboard's scan": [s("KBMASK"), s("GLVEC")],
      "the BDOS's stack": [s("STKBASE"), s("STKTOP")],
      LOADTOP: [s("LOADTOP"), s("LOADTOP") + 2],
      "SVCRC and SVCRA": [s("SVCRC"), s("SVCRA") + 1],
      "the loader's line state": [s("SLN"), s("SLDL") + 1],
      LOADBUF: [s("LOADBUF"), s("LOADBUF") + 128],
      "direct loader mode": [s("SlDisk"), s("SlDisk") + 1],
      "the copy state": [s("XMDST"), s("MVREST") + 2],
    });
  }
  return r;
}

/** Addresses, by hex, that differ between BEFORE and AFTER outside the exclusions. */
function differs(m, before, after, opts) {
  const out = Object.values(exclusions(m, opts));
  const bad = [];
  for (let i = 0; i < 0xc000; i += 1) if (before[i] !== after[i] && !out.some(([a, b]) => i >= a && i < b)) bad.push(i.toString(16));
  return bad;
}

/** The loader's state a refusal must leave: SVCHEAD, the ceiling and the services listed. */
const loaderState = (m) => ({ head: m.read(m.sym("SVCHEAD")), top: word(m, 6), pztop: word(m, m.sym("PZTOP")), services: services(m) });

/** TEXT typed: what it printed, its return code and the opens it made. */
function typed(m, text) {
  const n = m.opens.length;
  const r = line(m, text);
  return { ...r, code: code(m), opens: opensSince(m, n) };
}

// The ROM's size, hash and ABI against the baseline.


// The switch, the identity rule and the entry contract.

test("KG59 refusal end states", async () => {
  const exec = await execFile();
  const m = boot({
    "VDP.SVC": VDP_SVC,
    "V2.SVC": await execFile({ RECVER: 2 }),
    "ENT.SVC": patched(exec, (b) => (b[30] = 0x40)), // the entry 4029h: past the image
    "NRDY.SVC": await execFile({ V_NRDY: 1 }),
    "KEEP.SVC": await execFile({ V_NRDY: 1, V_KEEP: 1 }),
    "FIXED.SVC": await execFile({ V_NRDY: 1, FLAGS: 0 }),
  });
  const staged = (text, name, { rc } = {}) => {
    const before = snapshot(m);
    const state = loaderState(m);
    const r = typed(m, text);
    assert.match(r.out, new RegExp(`\\r\\n${name.replace(".", "\\.")}\\?\\r\\n`));
    assert.equal(r.code, 0xff00, `${text}: FF00h`);
    assert.deepEqual(r.opens, [name], `${text}: the file opened once`);
    assert.deepEqual(loaderState(m), state, `${text}: nothing installed`);
    assert.deepEqual(differs(m, before, snapshot(m), { loaded: true }), [], `${text}: nothing else changed`);
    if (rc !== undefined) assert.equal(m.read(m.sym("SVCRC")), rc, `${text}: SVCRC ${rc}`);
  };
  staged("VDP.SVC", "VDP.SVC"); // no record, and its INIT finds no VDP and no matrix keyboard
  staged("ENT.SVC", "ENT.SVC", { rc: 0 }); // an entry outside the image
  // A version-2 record is no record: it installs only, and is not entered.
  const v2 = typed(m, "V2.SVC");
  assert.equal(v2.code, 0);
  assert.doesNotMatch(v2.out, /EXEC/);
  assert.equal(services(m).length, 1);
  m.command("UNLOAD");
  // Installed, never ready, removed by the loader's unload: twice.
  const top = word(m, 6);
  for (let i = 0; i < 2; i += 1) {
    const r = typed(m, "NRDY.SVC");
    assert.match(r.out, /\r\nNRDY\.SVC\?\r\n/);
    assert.deepEqual([r.code, r.opens], [0xff00, ["NRDY.SVC"]]);
  }
  assert.deepEqual(services(m), [], "no service listed");
  assert.equal(word(m, 6), top, "(0006h) as before");
  // The stated exception: never ready, and not removed, because REMOVE refuses
  // or the service is not removable. Each typing installs one more copy.
  for (const name of ["KEEP", "FIXED"]) {
    for (let i = 1; i <= 2; i += 1) {
      const t = word(m, 6);
      const r = typed(m, `${name}.SVC`);
      assert.match(r.out, new RegExp(`\\r\\n${name}\\.SVC\\?\\r\\n`));
      assert.equal(r.code, 0xff00);
      assert.equal(services(m).length, i, `${name}: ${i} listed`);
      assert.equal(word(m, 6), (t & 0xff00) - 0x100, `${name}: (0006h) one page lower`);
    }
    if (name === "KEEP") {
      // Its REMOVE refuses, so UNLOAD can't take it: reset to go on.
      m.reset();
      m.expect(/A(:\S*)?>$/, { from: m.output.length, maxCycles: 400_000_000 });
      m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
    }
  }
});

test("KG59 install and re-entry", async () => {
  const m = boot({ "X.SVC": await execFile() });
  let r = typed(m, "X.SVC");
  assert.match(r.out, /EXEC X/, "X.SVC with nothing installed installs and enters");
  assert.deepEqual(r.opens, ["X.SVC"]);
  assert.deepEqual(services(m), ["X 1"]);
  r = typed(m, "X.SVC ONE /E");
  assert.match(r.out, /EXEC X/, "typed again, with any tail, it enters the copy that is in");
  assert.deepEqual(r.opens, []);
  assert.deepEqual(services(m), ["X 1"], "one copy");
  m.command("ERA X.SVC");
  r = typed(m, "X.SVC");
  assert.match(r.out, /EXEC X/, "re-entry with the file erased");
  assert.deepEqual(r.opens, [], "re-entry opens no file");
  assert.deepEqual(services(m), ["X 1"], "one copy still");
});

/** The page whose image starts at PAGE+25 and the entry it was given, read at the entry. */
function enteredAt(m, text, pagesList) {
  const entries = pagesList.map((p) => (p << 8) + 41);
  m.mark = m.output.length;
  m.type(`${text}\r`);
  m.runUntil(() => entries.includes(m.pc) || (m.waitingForInput() && PROMPT.test(m.text(m.mark))), 400_000_000, text);
  return entries.includes(m.pc) ? m.pc >> 8 : null;
}

/** The pages of the services installed, newest first. */
function pages(m) {
  const out = [];
  for (let p = m.read(m.sym("SVCHEAD")); p; p = m.read((p << 8) + 8)) out.push(p);
  return out;
}

const pageOf = (m, name) => pages(m).find((p) => String.fromCharCode(...bytesAt(m, (p << 8) + 17, 8)).trimEnd() === name);

test("KG59 name rule", async () => {
  const x = await execFile();
  const y = await execFile({ HDRNAME: '"Y       "' });
  const m = boot({ "X.SVC": x, "X2.SVC": x, "Y.SVC": y, "VDP.SVC": VDP_SVC });
  assert.match(typed(m, "X.SVC").out, /EXEC X/);
  const [px] = pages(m);
  // Another name's record: Y installs and its own entry runs.
  let r = typed(m, "Y.SVC");
  assert.match(r.out, /EXEC Y {7}/, "Y.SVC enters Y");
  assert.deepEqual(r.opens, ["Y.SVC"]);
  m.command("UNLOAD");
  // A file without a record is refused, and X is not entered.
  r = typed(m, "VDP.SVC");
  assert.equal(r.code, 0xff00, "VDP.SVC: no record, and no VDP or matrix for its INIT");
  assert.match(r.out, /\r\nVDP\.SVC\?\r\n/);
  assert.doesNotMatch(r.out, /EXEC X/);
  // A renamed copy is its own service.
  assert.equal(enteredAt(m, "X2.SVC", [px, px - 1]), px - 1, "X2.SVC installs and enters the new copy");
  m.runUntil(() => m.waitingForInput() && PROMPT.test(m.text(m.mark)), 400_000_000, "prompt");
  assert.deepEqual(services(m), ["X 1", "X 1"]);
  assert.equal(enteredAt(m, "X.SVC", [px, px - 1]), px, "X.SVC enters the one named X");
  m.runUntil(() => m.waitingForInput() && PROMPT.test(m.text(m.mark)), 400_000_000, "prompt");
  // With only X2 installed, X.SVC installs its own copy.
  m.reset();
  m.expect(/A(:\S*)?>$/, { from: m.output.length, maxCycles: 400_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
  assert.match(typed(m, "X2.SVC").out, /EXEC X/);
  const [p2] = pages(m);
  const n = m.opens.length;
  assert.equal(enteredAt(m, "X.SVC", [p2, p2 - 1]), p2 - 1, "a new copy, named X");
  m.runUntil(() => m.waitingForInput() && PROMPT.test(m.text(m.mark)), 400_000_000, "prompt");
  assert.deepEqual(opensSince(m, n), ["X.SVC"]);
  // INIT's BC names the file only for a record: VDP.SVC's bytes at file
  // offsets 25 to 40 are its file's, with the page added where it relocates.
  const vdp = await makeSvc(resolve(ROOT, "services/vdp.asm"), { work: resolve(ROOT, "build/svc") });
  const asLoaded = (page) => Array.from({ length: 16 }, (_, i) => (VDP_SVC[25 + i] + (vdp.fixups.includes(i) ? page : 0)) & 0xff);
  const g = boot({ "VDP.SVC": VDP_SVC, "STARTUP.CMD": startupFile("VDP.SVC") }, { matrix: true, tms: true, glcd: false });
  const [pg] = pages(g);
  assert.deepEqual(bytesAt(g, (pg << 8) + 25, 16), asLoaded(pg), "VDP.SVC by its startup line");
  const p = boot({ "VDP.SVC": VDP_SVC, "GLCD.SVC": GLCD_SVC, "SHELL.COM": SHELL_COM, "STARTUP.CMD": startupFile("SHELL.COM", "GLCD.SVC", "VDP.SVC") }, { matrix: true, tms: true, glcd: true });
  assert.deepEqual(services(p).map((l) => l.split(" ")[0]), ["GLCD"], "on UC1:, GLCD.SVC's console, the startup line gives way");
  p.command("CON VDP");
  const [pp] = pages(p);
  assert.deepEqual(bytesAt(p, (pp << 8) + 25, 16), asLoaded(pp), "VDP.SVC by CON VDP");
});

// An enter-on-install service from STARTUP.CMD: the board boots and enters it
// with A = FFh, leaving the machine as typing it does. On the VDP's board the
// line follows CON VDP 40's, which loads VDP.SVC, with SHELL.COM first to run
// the lines after the first; on the LCD console the console is the ROM's.
for (const [board, opts, files, startup] of [
  ["VDP", { matrix: true, tms: true, width: 40 }, { "VDP.SVC": VDP_SVC }, "CON VDP 40"],
  ["LCD console", { matrix: true }, {}, null],
]) {
  if (board === "VDP") test(`KG59 startup line enters, ${board}`, async () => {
    const built = await execBuild();
    const lines = startup ? ["SHELL.COM", startup, "X.SVC"] : ["X.SVC"];
    const shell = startup ? { "SHELL.COM": SHELL_COM } : {};
    const image = card({ ...files, ...shell, "X.SVC": built.file, "STARTUP.CMD": startupFile(...lines) });
    const names = () => volume(image, "A").list().map((f) => [f.name, f.records]);
    const before = names();
    const { width: _width, ...hardware } = opts;
    const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, ...hardware });
    m.runUntil(() => m.ready(), 800_000_000, "prompt after startup line");
    assert.match(m.text(0), /EXEC X/, "entered from the startup line");
    assert.doesNotMatch(m.text(0), /\?\r\n/, "no line refused");
    assert.equal(m.read((pageOf(m, "X") << 8) + built.symbols.ENTA), 0xff, "A = FFh from a startup line");
    const typedOne = machine(card({ ...files, ...shell, "X.SVC": built.file, ...(startup ? { "STARTUP.CMD": startupFile("SHELL.COM", startup) } : {}) }), opts);
    assert.match(line(typedOne, "X.SVC").out, /EXEC X/);
    assert.equal(typedOne.read((pageOf(typedOne, "X") << 8) + built.symbols.ENTA), 0x00, "A = 0 when typed");
    assert.deepEqual(bytesAt(m, 0, 0x50), bytesAt(typedOne, 0, 0x50), "page zero as with the line typed");
    assert.deepEqual(services(m), services(typedOne), "the services as with the line typed");
    assert.equal(m.read(m.sym("CONMOD")), typedOne.read(typedOne.sym("CONMOD")), "the console as with the line typed");
    assert.equal(warmTarget(m), m.sym("WBOOTR"), "the warm-boot entry's target is WBOOTR");
    assert.deepEqual(names(), before, "the card's files as they were");
    assert.deepEqual(m.violations, []);
  });
}

test("KG59 entry contract", async () => {
  const x = await execFile();
  const image = card({ "X.SVC": x });
  volume(image, "B").write("X.SVC", x);
  const m = countOpens(machine(image));
  m.command("X.SVC");
  const [px] = pages(m);
  const entry = (px << 8) + 41;
  m.mark = m.output.length;
  m.type("B:X.SVC P ONE TWO\r");
  m.runUntil(() => m.pc === entry, 100_000_000, "the entry");
  const c = m.cpu.cpu;
  const sp = c.sp & 0xffff;
  assert.equal((c.h << 8) | c.l, entry, "HL is the entry");
  assert.equal(sp, m.sym("CSTKTOP") - 2, "SP is CSTKTOP with a word pushed");
  assert.equal(word(m, sp), 0, "the word is 0000h");
  const tail = String.fromCharCode(...bytesAt(m, 0x81, m.read(0x80)));
  assert.equal(tail, " P ONE TWO", "the tail after the name at 0080h");
  assert.equal(String.fromCharCode(...bytesAt(m, 0x5d, 11)), "P          ", "005Ch's FCB");
  assert.equal(String.fromCharCode(...bytesAt(m, 0x6d, 11)), "ONE        ", "006Ch's FCB");
  assert.equal(m.read(m.sym("PZLDRV")), 2, "PZLDRV: the command's drive, B:");
  assert.equal(c.iff1 ? 1 : 0, 0, "interrupts off");
  assert.equal(m.sysCtrl, m.sym("LATCLAS"), "the latch is LATCLAS");
  // P pushes fifteen words on the CCP's stack and returns.
  m.runUntil(() => m.waitingForInput() && PROMPT.test(m.text(m.mark)), 100_000_000, "the return");
  const guard = bytesAt(m, m.sym("STKGUARD"), m.sym("STKGUEND") - m.sym("STKGUARD"));
  assert.ok(guard.every((b) => b === 0xa5), "STKGUARD intact");
  // Each return is a warm boot that keeps the service.
  for (const [tail, how] of [["", "RET"], [" J", "JP 0000h"], [" B", "BDOS 0"]]) {
    const r = typed(m, `X.SVC${tail}`);
    assert.match(r.out, /EXEC X/, how);
    assert.ok(PROMPT.test(r.out), `${how}: the CCP's prompt`);
    assert.equal(r.code, 0, `${how}: code 0`);
    assert.deepEqual(services(m), ["X 1"], `${how}: still installed`);
  }
  // The result is the BDOS 108 code, which a shell's & piece tests.
  assert.equal(typed(m, "X.SVC F").code, 0xff00);
  assert.equal(typed(m, "X.SVC").code, 0);
});

test("KG59 duplicates unchanged", async () => {
  // VDP.SVC typed when it is already in: refused.
  const g = boot({ "VDP.SVC": VDP_SVC, "STARTUP.CMD": startupFile("VDP.SVC") }, { matrix: true, tms: true, glcd: false });
  assert.equal(services(g).length, 1, "its startup line installed it");
  let r = typed(g, "VDP.SVC");
  assert.match(r.out, /VDP\.SVC\?/);
  assert.equal(services(g).length, 1);
  // Twice in startup lines, after the shell's, which runs them: quiet with
  // GLCD.SVC's console on UC1:, refused off UC1:, the first having taken it.
  const two = startupFile("SHELL.COM", "VDP.SVC", "VDP.SVC");
  const p = boot({ "VDP.SVC": VDP_SVC, "GLCD.SVC": GLCD_SVC, "SHELL.COM": SHELL_COM, "STARTUP.CMD": startupFile("SHELL.COM", "GLCD.SVC", "VDP.SVC", "VDP.SVC") }, { matrix: true, tms: true, glcd: true });
  assert.doesNotMatch(p.text(), /VDP\.SVC\?/, "CON: on UC1:: quiet");
  assert.equal(code(p), 0);
  const q = boot({ "VDP.SVC": VDP_SVC, "SHELL.COM": SHELL_COM, "STARTUP.CMD": two }, { matrix: true, tms: true, glcd: false });
  assert.match(q.text(), /VDP\.SVC\?/, "CON: off UC1:: VDP.SVC?");
  assert.deepEqual(services(q).map((l) => l.split(" ")[0]), ["VDP"]);
  // A service claiming RST 7, twice: the slot holds its JP, so refused.
  const claim = (await demoSvc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 })).file;
  const c = boot({ "CLAIM.SVC": claim });
  assert.deepEqual(typed(c, "CLAIM.SVC").code, 0);
  r = typed(c, "CLAIM.SVC");
  assert.match(r.out, /CLAIM\.SVC\?/);
  assert.equal(c.read(c.sym("SVCRC")), 0, "SVCRC 0: refused");
  assert.equal(services(c).length, 1);
  // An enter-on-install service twice: one copy, entered twice.
  const m = boot({ "X.SVC": await execFile() });
  assert.match(typed(m, "X.SVC").out, /EXEC X/);
  assert.match(typed(m, "X.SVC").out, /EXEC X/);
  assert.deepEqual(services(m), ["X 1"]);
});

// ROM mutants: each is the build's ROM with one test of the enter-on-install
// path taken out, and each must fail the case named.

/** A machine with ROM mutant MUT on a card with FILES. */
const at = (b, from, pattern, span = 64) => {
  const hits = [];
  for (let i = from; i < from + span; i += 1) if (pattern.every((p, k) => p === null || b[i + k] === p)) hits.push(i);
  assert.equal(hits.length, 1, `pattern ${pattern.map((p) => (p === null ? "??" : p.toString(16))).join(" ")} found ${hits.length} times`);
  return hits[0];
};

// What the docs say about enter-on-install and MON3.SVC, read against the build.

// KG70: state bit 2 (EXRMV), set by the service at run time, removes the lowest
// resident at the next warm boot, as UNLOAD does; a refusal leaves it in, the
// bit cleared.

/** The execution record's state byte of the installed service named NAME, from its page (pageOf). */
const stateOf = (m, name) => m.read((pageOf(m, name) << 8) + 25 + 3);

test("KG70 an entry that sets bit 2 is removed at its exit's warm boot, and one that leaves it clear stays", async () => {
  const m = boot({ "X.SVC": await execFile() });
  const top = word(m, 6), pz = word(m, m.sym("PZTOP")), gen = m.read(m.sym("SVCGEN"));
  let r = typed(m, "X.SVC R");
  assert.match(r.out, /EXEC X/, "installed and entered");
  assert.deepEqual([services(m), word(m, 6), word(m, m.sym("PZTOP")), r.code], [[], top, pz, 0], "gone at the prompt: (0006h) and PZTOP as before");
  assert.equal(m.read(m.sym("SVCGEN")), (gen + 1) & 0xff, "the generation rises, as at UNLOAD");
  r = typed(m, "X.SVC");
  assert.deepEqual([r.opens, services(m)], [["X.SVC"], ["X 1"]], "typed again it is read and installed; no R, so it stays");
  for (const tail of ["J", "B", ""]) {
    r = typed(m, `X.SVC ${tail}`);
    assert.deepEqual([r.opens, services(m)], [[], ["X 1"]], `X.SVC ${tail}: entered, and a JP 0000h, BDOS 0 or RET with the bit clear keeps it`);
    assert.equal(stateOf(m, "X") & 4, 0);
  }
  r = typed(m, "X.SVC R");
  assert.deepEqual([r.opens, services(m), word(m, 6)], [[], [], top], "the copy that is in, entered, sets the bit and goes");
  assert.deepEqual(m.violations, []);
});

for (const [name, over, why] of [["K", { V_KEEP: 1 }, "its REMOVE refuses"], ["F", { FLAGS: 0 }, "it is not removable"]]) {
  if (why === "its REMOVE refuses") test(`KG70 ${why}: it stays installed, bit 2 cleared, and no warm boot tries again`, async () => {
    const m = boot({ [`${name}.SVC`]: await execFile({ ...over, HDRNAME: `"${name}       "` }) });
    const r = typed(m, `${name}.SVC R`);
    assert.match(r.out, new RegExp(`EXEC ${name}`));
    assert.deepEqual(services(m), [`${name} 1`], "installed");
    assert.equal(stateOf(m, name) & 7, 3, "ready and enter kept, bit 2 cleared");
    typed(m, `${name}.SVC`);
    assert.deepEqual(services(m), [`${name} 1`], "a later warm boot leaves it");
    assert.deepEqual(m.violations, []);
  });
}

test("KG70 ABI minor 5 names bit 2 as EXRMV, and the file leaves it clear for its entry to set", async () => {
  const exec = await execFile();
  const { rom, symbols } = romFor();
  const at = symbols.get("ABIMAJ") - 0xc000;
  assert.equal(rom[at], 6, "ABI 6 retains EXRMV");
  assert.match(readFileSync(resolve(ROOT, "src/abi.inc"), "latin1"), /^EXRMV EQU 2\b/m, "EXRMV, bit 2");
  assert.equal(exec[25 + 3] & 4, 0, "the file leaves the bit clear: only the entry sets it");
});
