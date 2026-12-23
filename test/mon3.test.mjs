// Enter-on-install, execution records, EXRMV, ROM cap and resident MON3.SVC:
// an old switch as a tail, the identity of an installed service, the execution
// entry's contract, ROM mutants and docs checks. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { makeSvc, packSvc } from "../tools/lib/svc.mjs";
import { mon3Service } from "../tools/lib/mon3.mjs";
import { GLCD_SVC, VDP_SVC, ROOT, abi5Declarations, asPinned, beforeLcdApi, TEST_CLOCK, romFor, startupFile, volume, beforeLcdConsole } from "./lib/fixtures.mjs";
import { SHELL_COM } from "./lib/transient.mjs";
import { Machine } from "./lib/machine.mjs";
import { PROMPT, bytesAt, card, code, execFile, ks53Census, line, machine, romMutant, services, warmTarget, word } from "./lib/mon3.mjs";

const sha = (b) => createHash("sha256").update(b).digest("hex");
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
async function relFile() {
  const s = await execBuild();
  const at0 = s.file.subarray(0, s.image);
  const symbols = { INIT: s.symbols.INIT + 0x100, REMOVE: s.symbols.REMOVE + 0x100 };
  return packSvc(at0, symbols, [...s.fixups, 5].sort((a, b) => a - b), { relocatedEntry: true }).file;
}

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

// abi.inc's declarations (its comment lines left out) and the TPA as they are
// since the shell hook (TN_SHELL, and the 5 bytes the pager and history gave
// back), restated at ABI 5.2 for TN_GLYPH (17) and TN_COUNT 18, at ABI 5.4 for
// TN_PARSE (18) and TN_COUNT 19, at ABI 5.5 for EXRMV, the execution record's
// state bit 2, and at ABI 5.6 for TN_PAGE (19), TN_PRMPT (20) and TN_COUNT 21.
// The ROM figure is the CCP primitives' build's 16,144 (ABI 5.6: back-tab, the
// pager, the history, CLS and the prompt's volume), restated on 2026-11-26 to
// raise the cap for EXRMV and the CCP's growth, from EXRMV's build's 15,728
// (ABI 5.5, Tecos e371fee), from the COMVEC build's 15,600 (ABI 5.3, Tecos
// 8d6c09b), itself restated from the packed-font build's 15,549 (2026-11-24);
// the cap is a ceiling on growth from it.
// ABI 6.3 moved TBUG's LCD state into the ROM (TN_LSAV and the recorded modes,
// 160 bytes net of compaction), and the free floor was lowered to what remains
// on 2026-12-01.
const LCD_STATE = { rom: 160, tpa: 3, floor: 4 };
const BASELINE = { used: 16144, cap: 128, tpa: 47273, abi: "c44f8d6f85d3cbc627079e13eafc8708682dce05caee3209608d44861ebc617c" };

// abi.inc's names before KD-483/KD-484 renamed the PICO the VDP, and the two
// trailing comments KD-485 restated, HWBGLCD's (the GLCD's console is the
// ROM's) and VDPVER's (the record is VDP.SVC's): with them put back, the
// declarations are ABI 5.6's to the byte.
// ABI 6.6's display flags (KD-488) are taken back first (beforeLcdConsole).
const prePico = (t) => beforeLcdConsole(t)
  .replace(/\bVDP(REG|FIL|WR|RD|WVER|VER|WID|VRB|TPD|TPS|MNT)\b/g, "PICO$1").replace(/\bVDR(1\d\d)\b/g, "PIR$1").replace(/\bVDNT(\d\d)\b/g, "PINT$1")
  .replace("HWBVDP EQU $02  ; cold VDP probe", "HWBPICO EQU $02  ; cold PICO probe").replace("HWBCLM EQU $10   ; VDP claim held", "HWBCLM EQU $10   ; PICO claim held")
  .replace("HWBGLCD EQU $04  ; ROM GLCD console", "HWBGLCD EQU $04  ; GLCD installed").replace("PICOVER EQU 4    ; VDP.SVC's record", "PICOVER EQU 4    ; current ROM record");

test("KG58 rom cap", () => {
  const census = () => JSON.parse(readFileSync(resolve(ROOT, "build/tecos/census.json"), "utf8"));
  const first = { ...census(), hash: sha(readFileSync(resolve(ROOT, "build/tecos/tecos.rom"))) };
  execFileSync(process.execPath, [resolve(ROOT, "tools/build.mjs")], { cwd: ROOT, stdio: "pipe" });
  const second = { ...census(), hash: sha(readFileSync(resolve(ROOT, "build/tecos/tecos.rom"))) };
  assert.equal(second.hash, first.hash, "two builds, one image");
  assert.equal(first.sha256, first.hash);
  const { used, free, regions } = first.rom;
  assert.ok(used - LCD_STATE.rom - BASELINE.used <= BASELINE.cap, `${used} used, ${LCD_STATE.rom} of them ABI 6.3's LCD state: ${used - LCD_STATE.rom - BASELINE.used} over ${BASELINE.used}, the cap ${BASELINE.cap}`);
  assert.equal(free, 16384 - used);
  assert.ok(free >= LCD_STATE.floor, `${free} free`);
  const gaps = regions.filter((r) => r.label === "free");
  assert.equal(gaps.length, 1, "one free region");
  assert.equal(gaps[0].end, 0x10000, "the free space is the ROM's tail");
  const abi = readFileSync(resolve(ROOT, "src/abi.inc"));
  assert.equal(sha(Buffer.from(abi5Declarations(beforeLcdApi(asPinned(prePico(abi.toString("utf8")))).replace(/^; ASCII:[\s\S]*?\nTN_ASCII EQU 21\n\n/m, "").replace("TNCOUNT EQU 22", "TNCOUNT EQU 21")), "utf8")), BASELINE.abi, "abi.inc preserves the ABI 5.6 declarations");
  assert.match(abi.toString("latin1"), /^SVCFMT EQU 4\b/m, "SVCFMT 4");
  const { rom, symbols } = romFor();
  assert.deepEqual([rom[symbols.get("ABIMAJ") - 0xc000], rom[symbols.get("ABIMIN") - 0xc000]], [6, 12], "ABI 6.12");
  const m = machine(card());
  // ABI 6.5: the ROM's GLCD console's 209 bytes of the BIOS's state in place
  // of the VDP's 96, from the BDOS entry's base.
  // ABI 6.6 (KD-488): the ROM's LCD console's 82 bytes and 8 more for the
  // CCP's stack in place of the GLCD console's 209.
  assert.equal(word(m, 6) - 0x100, 47091 - LCD_STATE.tpa - (209 - 96 + 1) + (209 - 82 - 8) + 1, "TPA 47,094, LISTEN's byte back from the BDOS, with the ROM's LCD console, ABI 6.3's three LCD mode bytes, the shared recovery allocation, COMVEC and the CCP's history, pager and labels (46,974 before ABI 6.6, 47,088 before ABI 6.5, 47,238 before ABI 5.6)");
  console.log(`ROM ${used} used, ${free} free, ${used - BASELINE.used} over the baseline, ${first.hash}`);
});

// The switch, the identity rule and the entry contract.

const FORMS = ["X.SVC /X", "X.SVC /", "X.SVC //E", "X.SVC /EX", "X.SVC /E5"];

test("KG59 switch forms", async () => {
  // No switch is parsed: each old form is the entry's tail. The first installs
  // and enters, each later one enters the copy that is in, opening nothing.
  const m = boot({ "X.SVC": await execFile() });
  for (const [i, f] of FORMS.entries()) {
    const r = typed(m, f);
    assert.match(r.out, /EXEC X/, `${f}: entered`);
    assert.deepEqual(r.opens, i ? [] : ["X.SVC"], `${f}: the file read once only`);
  }
  assert.deepEqual(services(m), ["X 1"]);
  // Joined to the name the switch is part of it, and the CCP refuses the name as today.
  const before = snapshot(m);
  const r = typed(m, "X.SVC/E");
  assert.match(r.out, /\r\nX\.SVC\/E\?\r\n/);
  assert.deepEqual([r.code, r.opens], [0xff00, []]);
  assert.deepEqual(differs(m, before, snapshot(m)), []);
});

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

test("KG59 drive", async () => {
  const m = boot({ "X.SVC": await execFile() });
  assert.match(typed(m, "X.SVC").out, /EXEC X/);
  let r = typed(m, "B:X.SVC");
  assert.match(r.out, /EXEC X/, "B:X.SVC enters A:'s installed copy");
  assert.deepEqual(r.opens, []);
  m.command("UNLOAD");
  const state = loaderState(m);
  r = typed(m, "B:X.SVC");
  assert.equal(r.code, 0xff00, "nothing installed and no file on B:");
  assert.match(r.out, /\r\nB:X\.SVC\?\r\n/);
  assert.equal(r.opens.length, 1, "B: alone is read: no fallback to A:");
  assert.deepEqual(loaderState(m), state);
});

test("KG59 relocated entry", async () => {
  await assert.rejects(
    async () => {
      const s = await execBuild();
      packSvc(s.file.subarray(0, s.image), { INIT: s.symbols.INIT + 0x100, REMOVE: s.symbols.REMOVE + 0x100 }, [...s.fixups, 5].sort((a, b) => a - b));
    },
    /entry is relocated/,
    "makeSvc's writer refuses an entry word with a fixup",
  );
  const m = boot({ "REL.SVC": await relFile() });
  const top = word(m, 6);
  for (let i = 0; i < 2; i += 1) {
    const r = typed(m, "REL.SVC");
    assert.equal(r.code, 0xff00, "refused at entry");
    assert.match(r.out, /\r\nREL\.SVC\?\r\n/);
    assert.deepEqual(services(m), ["X 1"], "installed once, and kept");
    assert.equal(word(m, 6), (top & 0xff00) - 0x100, "(0006h) lower by its page");
  }
  m.command("UNLOAD");
  assert.deepEqual(services(m), []);
  assert.equal(word(m, 6), top);
});

test("KG59 startup quiet path", async () => {
  const nodev = await execFile({ V_NODEV: 1 });
  const s = boot({ "NODEV.SVC": nodev, "STARTUP.CMD": startupFile("NODEV.SVC") });
  assert.doesNotMatch(s.text(), /NODEV\.SVC\?|EXEC/, "no message, no entry");
  assert.equal(code(s), 0, "code 0");
  assert.deepEqual(services(s), [], "nothing installed");
  const m = boot({ "NODEV.SVC": nodev });
  const r = typed(m, "NODEV.SVC");
  assert.match(r.out, /\r\nNODEV\.SVC\?\r\n/, "typed, the message");
  assert.equal(r.code, 0xff00);
  assert.deepEqual(services(m), []);
});

// An enter-on-install service from STARTUP.CMD: the board boots and enters it
// with A = FFh, leaving the machine as typing it does. On the VDP's board the
// line follows CON VDP 40's, which loads VDP.SVC, with SHELL.COM first to run
// the lines after the first; on the LCD console the console is the ROM's.
for (const [board, opts, files, startup] of [
  ["VDP", { matrix: true, tms: true, width: 40 }, { "VDP.SVC": VDP_SVC }, "CON VDP 40"],
  ["LCD console", { matrix: true }, {}, null],
]) {
  test(`KG59 startup line enters, ${board}`, async () => {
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

test("KG59 lower case /e enters", async () => {
  const m = machine(card({ "X.SVC": await execFile() }));
  assert.match(line(m, "x.svc /e").out, /EXEC X/, "x.svc /e enters X");
});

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

test("KG59 stack census", async () => {
  const d = await ks53Census();
  const { rom, symbols } = romFor();
  const ccpLimit = rom[symbols.get("SVCLIM") - 0xc000 + 2];
  assert.ok(d.ccp.deepest <= 18, `the CCP's stack ${d.ccp.deepest} deep at ${d.ccp.deepestPc?.toString(16)}, within its bare 18`);
  assert.ok(18 + ccpLimit + 2 <= 42, `the base, services' limit ${ccpLimit} and two-byte NMI reserve within 42 of 56`);
  assert.ok(d.ccp.deepest <= 42 && d.ccp.reserved === 56, "56 bytes from KD-488, 48 before");
  console.log(JSON.stringify(d));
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
const mutantBoot = (mut, files) => countOpens(machine(card(files), mut));
const at = (b, from, pattern, span = 64) => {
  const hits = [];
  for (let i = from; i < from + span; i += 1) if (pattern.every((p, k) => p === null || b[i + k] === p)) hits.push(i);
  assert.equal(hits.length, 1, `pattern ${pattern.map((p) => (p === null ? "??" : p.toString(16))).join(" ")} found ${hits.length} times`);
  return hits[0];
};

test("KG59 mutant: without SVCRUN's count, one of two copies enters", async () => {
  const mut = romMutant((b, sym) => {
    const i = at(b, sym("SVCRUN"), [0x3d, 0x28, null, 0x3c, 0x20, null]); // DEC A; JR Z,SVCENT; INC A; JR NZ,SVBAD
    const target = i + 3 + b[i + 2];
    b[i + 5] = (target - (i + 6)) & 0xff; // JR NZ,SVCENT
  });
  const x = await execFile();
  const m = mutantBoot(mut, { "X.SVC": x, "X2.SVC": x });
  assert.match(typed(m, "X.SVC").out, /EXEC X/);
  // A second ready copy named X, made by hand: X2's record given X's name.
  assert.match(typed(m, "X2.SVC").out, /EXEC X/);
  const [p2] = pages(m);
  for (let i = 0; i < 8; i += 1) m.write((p2 << 8) + 25 + 6 + i, "X       ".charCodeAt(i));
  assert.match(line(m, "X.SVC").out, /EXEC X/);
});

test("KG59 mutant: without EXREC's ready test, NRDY.SVC enters", async () => {
  const mut = romMutant((b, sym) => {
    const i = at(b, sym("EXREC"), [0x2f, 0xe6, 0x03], 16); // CPL; AND 3
    b[i] = 0xaf; // XOR A: always ready, and asking to be entered
  });
  const m = mutantBoot(mut, { "NRDY.SVC": await execFile({ V_NRDY: 1 }) });
  assert.match(line(m, "NRDY.SVC").out, /EXEC X/);
});

test("KG59 mutant: without EXFIND's name compare, VDP.SVC and Y.SVC enter X", async () => {
  const mut = romMutant((b, sym) => {
    const i = at(b, sym("EXF2"), [0x1a, 0xbe, 0x20, null], 8); // LD A,(DE); CP (HL); JR NZ,EXF3
    b[i + 2] = b[i + 3] = 0;
  });
  const m = mutantBoot(mut, { "X.SVC": await execFile(), "VDP.SVC": VDP_SVC, "Y.SVC": await execFile({ HDRNAME: '"Y       "' }) });
  assert.match(typed(m, "X.SVC").out, /EXEC X/);
  assert.match(line(m, "VDP.SVC").out, /EXEC X/, "VDP.SVC enters X");
  assert.match(line(m, "Y.SVC").out, /EXEC X/, "Y.SVC enters X, not Y");
});

test("KG59 mutant: without svcCore's entry bound, a plain ENT.SVC installs", async () => {
  const mut = romMutant((b, sym) => {
    const svcin = sym("SVCIN") + 0xc000;
    const i = at(b, sym("SVCCORE"), [0xfd, 0x6e, 29, 0xfd, 0x66, 30, 0xcd, svcin & 0xff, svcin >> 8, 0x18, null], 256);
    // LD L,(IY+29); LD H,(IY+30); CALL SVCIN. Remove that
    // actual bound check, keeping the cursor/frame restoration intact.
    b[i + 6] = b[i + 7] = b[i + 8] = 0;
  });
  const m = mutantBoot(mut, { "ENT.SVC": patched(await execFile({ ENTER: 0 }), (b) => (b[30] = 0x40)) });
  const r = typed(m, "ENT.SVC");
  assert.equal(r.code, 0);
  assert.deepEqual(services(m), ["X 1"]);
});

test("KG59 mutant: without SVCENT's carry test, REL.SVC jumps outside the service", async () => {
  const mut = romMutant((b, sym) => {
    const i = at(b, sym("SVCENT"), [0x84, 0x38, null], 16); // ADD A,H; JR C,SVBAD
    b[i + 1] = b[i + 2] = 0;
  });
  const m = mutantBoot(mut, { "REL.SVC": await relFile() });
  m.type("REL.SVC\r");
  const cmdrn1 = m.sym("CMDRN1");
  m.runUntil(() => m.pc === cmdrn1, 100_000_000, "the entry's jump");
  const [p] = pages(m);
  const hl = (m.cpu.cpu.h << 8) | m.cpu.cpu.l;
  assert.ok(hl < p << 8 || hl >= (p + 1) << 8, `the entry ${hl.toString(16)} is outside the service's page`);
});

// The existing tests' bodies, run unchanged in a child process whose every
// machine installs MON3.SVC from its card's startup file first
// (test/lib/machine.mjs).
const INACTIVE = {
  "test/system.test.mjs": ["BDOS file functions pass the probe", "warm boot clears RST 1 to 6 whatever they hold, a jump into ROM too, and a stale RST returns"],
  "test/tas.test.mjs": ["TAS assembles a program on Tecos and the program runs"],
  "test/svc.test.mjs": ["a jump into a service is kept over warm boot, and RST 38h reaches a kept 0038h"],
  "test/times.test.mjs": ["with VDP.SVC loaded and a JP held in RST 1, BASEC takes RST 1 while it compiles and gives the JP back before it exits, TIMES runs, and the VDP is still the console"],
};

test("KG63 inactive", { timeout: 3_600_000 }, async () => {
  const dir = resolve(ROOT, "build/ks53");
  mkdirSync(dir, { recursive: true });
  const svcPath = resolve(dir, "MON3.SVC");
  const log = resolve(dir, "inactive.log");
  const svc = await mon3Service(ROOT);
  const pagesUsed = Math.ceil(((svc[6] | (svc[7] << 8)) + (svc[8] | (svc[9] << 8))) / 256);
  const top = (0xb9 - pagesUsed) << 8;
  writeFileSync(svcPath, svc);
  writeFileSync(log, "");
  const escape = (n) => n.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const names = Object.values(INACTIVE).flat();
  // The child is a test run of its own, reporting TAP, not a child of this one.
  const { NODE_TEST_CONTEXT, ...env } = process.env;
  const r = spawnSync(process.execPath, ["--test", "--test-reporter=tap", "--test-concurrency=1", `--test-name-pattern=^(${names.map(escape).join("|")})$`, ...Object.keys(INACTIVE)], {
    cwd: ROOT,
    env: { ...env, TECOS_TEST_RESIDENT: svcPath, TECOS_TEST_RESIDENT_LOG: log },
    encoding: "utf8",
    maxBuffer: 64 * 1024 * 1024,
  });
  const out = r.stdout;
  const passed = [...out.matchAll(/^ok \d+ - (.*)$/gm)].map((x) => x[1].replace(/ # SKIP.*$/, ""));
  const failed = [...out.matchAll(/^not ok \d+ - (.*)$/gm)].map((x) => x[1]);
  assert.deepEqual(failed, [], out.slice(-4000));
  assert.doesNotMatch(out, /# SKIP/, "none skipped");
  assert.deepEqual([...passed].sort(), [...names].sort(), "each named test ran and passed");
  const entries = readFileSync(log, "utf8").trim().split("\n").map((l) => JSON.parse(l));
  assert.ok(entries.length >= names.length, `${entries.length} machines with MON3.SVC installed`);
  for (const e of entries) assert.ok(e.entry <= top, `${e.file}: MON3.SVC installed, (0006h) ${e.entry.toString(16)}h`);
  assert.equal(r.status, 0);
});

// What the docs say about enter-on-install and MON3.SVC, read against the build.

test("KG68 docs agree", async () => {
  const doc = (n) => readFileSync(resolve(ROOT, "docs", n), "utf8").replace(/\s+/g, " ");
  const services_ = doc("services.md");
  const { EXENTRY, hasExecRecord } = await import("../tools/lib/svc.mjs");
  const { symbols } = romFor();
  // The record's layout and the reserved prefix.
  assert.equal(symbols.get("DHLEN"), 25);
  assert.match(services_, /Sixteen bytes at the start of the image, file offset 25/);
  assert.match(services_, new RegExp(`\\| ${EXENTRY} \\| 2 \\| The entry, from the header's start, as \`INIT\` and \`REMOVE\` are \\|`));
  assert.ok(hasExecRecord(Uint8Array.from([...new Array(25).fill(0), 0x45, 0x58, 0x01])), "45h 58h 01h is the record's prefix");
  assert.match(services_, /must not start its image with 45h 58h 01h/);
  // The symbols the contract names are the build's.
  for (const n of ["CSTKTOP", "LATCLAS", "PZLDRV", "SVCRC", "TN_ENODV"]) {
    assert.ok(services_.includes(`\`${n}\``), `services.md names ${n}`);
    assert.ok(symbols.has(n), `${n} is a build symbol`);
  }
  for (const s of ["BC points at the eight-byte name", "The entry is bounded at install", "never becomes ready", "Bit 1: enter on install", "A is FFh when the line came from `STARTUP.CMD` and 0 otherwise; HL is the entry address. BC, DE, IX and IY are undefined", "An old `NAME.SVC /E` line enters as before"])
    assert.ok(services_.includes(s), `services.md: ${s}`);
  assert.match(doc("memory-map.md"), /The standalone `MON3\.SVC` installs `RST 10h` on client activation\. Warm boot restores that slot to its default\./);
  assert.match(doc("compatibility.md"), /entered with HL 0100h, DE 0000h and A FFh from a startup line/);
  // docs/mon3.md's figures for the card's MON3.SVC.
  const mon3 = doc("mon3.md");
  const h4 = (v) => `${v.toString(16).toUpperCase().padStart(4, "0")}h`;
  const cardSvc = await mon3Service(ROOT);
  const cardPages = Math.ceil(((cardSvc[6] | (cardSvc[7] << 8)) + (cardSvc[8] | (cardSvc[9] << 8))) / 256);
  assert.ok(mon3.includes(`it takes **${cardPages} pages**, ${cardSvc.length.toLocaleString("en")} bytes as a file`), "the size");
  const tpa = (top) => (top - 0x100).toLocaleString("en");
  const bare = (0xb9 - cardPages) << 8;
  assert.ok(mon3.includes(`word at \`0006h\` to \`B936h\`, so \`MON3.SVC\` takes it to \`${h4(bare)}\` and the TPA from 47,158 bytes to **${tpa(bare)}**`), "(0006h) and the TPA under the transient shell");
  assert.ok(mon3.includes(`it is \`${h4(bare - 0x300)}\`, a TPA of **${tpa(bare - 0x300)}**`), "and with VDP.SVC too");
  assert.ok(mon3.includes(`\`${h4(bare - 0x400)}\`, **${tpa(bare - 0x400)}**`), "or with GLCD.SVC");
});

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

test("KG70 a service not the lowest stays with its bit, and goes at the first warm boot after it is the lowest", async () => {
  const m = boot({ "X.SVC": await execFile(), "Y.SVC": await execFile({ HDRNAME: '"Y       "' }) });
  typed(m, "X.SVC");
  typed(m, "Y.SVC");
  assert.deepEqual(services(m), ["Y 1", "X 1"]);
  typed(m, "X.SVC R");
  assert.deepEqual(services(m), ["Y 1", "X 1"], "Y is the lowest: neither goes");
  assert.equal(stateOf(m, "X") & 4, 4, "X keeps its bit");
  assert.equal(stateOf(m, "Y") & 4, 0);
  m.command("UNLOAD");
  assert.deepEqual(services(m), ["X 1"], "UNLOAD is no warm boot: X is in");
  typed(m, "X.SVC");
  assert.deepEqual(services(m), [], "the next warm boot takes X, now the lowest");
  assert.deepEqual(m.violations, []);
});

for (const [name, over, why] of [["K", { V_KEEP: 1 }, "its REMOVE refuses"], ["F", { FLAGS: 0 }, "it is not removable"]]) {
  test(`KG70 ${why}: it stays installed, bit 2 cleared, and no warm boot tries again`, async () => {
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
