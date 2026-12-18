// Enter-on-install and MON3.SVC: an old switch as a tail, the identity of an
// installed service, the execution entry's contract, MON3.SVC's session and its exits,
// its loads and what it gives back, its size and its life when no session
// is active. HELLO3 against MON-3 itself is test/ks53-hello.test.mjs.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { makeSvc, packSvc } from "../tools/lib/svc.mjs";
import { GLCD_SVC, VDP_SVC, PUT_COM, ROOT, abi5Declarations, asPinned, beforeLcdApi, SHELL_SVC, TEST_CLOCK, putBytes, romFor, startupFile, volume, beforeLcdConsole } from "./lib/fixtures.mjs";
import { TIMES_COM, check, pinned } from "./lib/inputs.mjs";
import { cacheState } from "./lib/cache-pending.mjs";
import { EXPAND1_WRITES, Machine } from "./lib/machine.mjs";
import { MON3, MON3_CEILING, PROMPT, bin, bytesAt, card, cardMon3, code, execFile, figures, find, KEYAD, ks53Census, line, machine, mon3Svc, mon3Text, mon3Variant as libVariant, romMutant, runFor, runTo, services, svcMutant, warmTarget, word, installMon3 } from "./lib/mon3.mjs";

const sha = (b) => createHash("sha256").update(b).digest("hex");
const memo = (f) => {
  const made = new Map();
  return (arg = {}) => {
    const k = JSON.stringify(arg);
    if (!made.has(k)) made.set(k, f(arg));
    return made.get(k);
  };
};

/** MON3.SVC's build: { file, symbols, image, fixups }. */
const mon3Build = memo(() => mon3Svc());
const mon3File = async () => (await mon3Build()).file;
/** The build's pages, (0006h), entry and TPA on the starter card. */
const FIG = figures(await mon3Build());


/** test/programs/svcdemo.asm, no record, with OVER: claims a slot with V_VEC and FLAGS. */
const demoSvc = memo(async (over) => {
  const zero = ["V_FAIL", "V_PROBE", "V_LOAD", "V_UNL", "V_GLVEC", "V_HOOK", "V_HOOKFL", "V_VEC", "V_VECX", "V_VECFL", "V_CHI", "V_CHR", "V_CHN", "V_WB", "V_REMWB", "V_STK", "V_DEP", "V_WILD", "V_LINK", "V_CYCLE", "V_TABLE", "V_NONE", "V_REFUSE", "V_LATE", "V_END", "V_CHAIN", "V_REMWIN", "V_LONG", "V_TWO", "V_HANG"];
  const defs = { ...Object.fromEntries(zero.map((v) => [v, 0])), VECAT: 8, FLAGS: 1, XTRA: 0, STKB: 0, STKI: 0, STKC: 0, DEPTH: 0, HOOKAT: 10, CHAINB: 1, HDRNAME: '"DEMO    "', RECNAME: '"DEMO    "', RECVER: 2, ...over };
  return makeSvc(resolve(ROOT, "test/programs/svcdemo.asm"), { defs, work: resolve(ROOT, "build/svc") });
});

/** MON3.SVC with its record's entry word given a fixup, as a label would: REL.SVC. makeSvc refuses to write it. */
async function relFile() {
  const s = await mon3Build();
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

/** TEXT typed: what it printed, its return code, whether MON3> or the CCP came back, and the opens it made. */
function typed(m, text) {
  const n = m.opens.length;
  const r = line(m, text);
  return { ...r, code: code(m), opens: opensSince(m, n) };
}

/** Leave a MON3> session if TEXT entered one. */
// Leave the session with MON3.SVC still installed: EXIT would remove it
// (EXRMV), and a program that ends with JP 0000h, here GO 0, leaves it in.
const leave = (m, r) => {
  if (r.mon3) assert.ok(!line(m, "GO 0").mon3, "GO 0 gives the CCP's prompt");
};

// The ROM's size, hash and ABI against the baseline.

// abi.inc's declarations (its comment lines left out) and the TPA as they are since the shell hook (TN_SHELL, and the 5 bytes the pager and history gave back), restated at ABI 5.2 for TN_GLYPH (17) and TN_COUNT 18, at ABI 5.4 for TN_PARSE (18) and TN_COUNT 19, at ABI 5.5 for EXRMV, the execution record's state bit 2, and at ABI 5.6 for TN_PAGE (19), TN_PRMPT (20) and TN_COUNT 21. The ROM figure is the CCP primitives' build's 16,144 (ABI 5.6: back-tab, the pager, the history, CLS and the prompt's volume), restated as John decided on 2026-11-26 to raise the cap for EXRMV and the CCP's growth, from EXRMV's build's 15,728 (ABI 5.5, Tecos e371fee), from the COMVEC build's 15,600 (ABI 5.3, Tecos 8d6c09b), itself restated from the packed-font build's 15,549 (decided 2026-11-24); the cap is a ceiling on growth from it.
// ABI 6.3 moved TBUG's LCD state into the ROM (TN_LSAV and the recorded
// modes, 160 bytes net of compaction), and John lowered the free floor to
// what remains, on 2026-12-01.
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
  assert.deepEqual([rom[symbols.get("ABIMAJ") - 0xc000], rom[symbols.get("ABIMIN") - 0xc000]], [6, 8], "ABI 6.8");
  const m = machine(card());
  // ABI 6.5: the ROM's GLCD console's 209 bytes of the BIOS's state in place
  // of the VDP's 96, from the BDOS entry's base.
  // ABI 6.6 (KD-488): the ROM's LCD console's 82 bytes and 8 more for the
  // CCP's stack in place of the GLCD console's 209.
  assert.equal(word(m, 6) - 0x100, 47091 - LCD_STATE.tpa - (209 - 96 + 1) + (209 - 82 - 8), "TPA 47,093 with the ROM's LCD console, ABI 6.3's three LCD mode bytes, the shared recovery allocation, COMVEC and the CCP's history, pager and labels (46,974 before ABI 6.6, 47,088 before ABI 6.5, 47,238 before ABI 5.6)");
  console.log(`ROM ${used} used, ${free} free, ${used - BASELINE.used} over the baseline, ${first.hash}`);
});

// The switch, the identity rule and the entry contract.

const FORMS = ["MON3.SVC /X", "MON3.SVC /", "MON3.SVC //E", "MON3.SVC /EX", "MON3.SVC /E5"];

/** A refusal before any file is read: the message, FF00h, no open and RAM as it was but for the line's state. */
function refusedUnread(m, text, name = "MON3.SVC") {
  const before = snapshot(m);
  const r = typed(m, text);
  assert.ok(!r.mon3, `${text}: no session`);
  assert.match(r.out, new RegExp(`\\r\\n${name.replace(".", "\\.")}\\?\\r\\n`), `${text}: ${name}?`);
  assert.equal(r.code, 0xff00, `${text}: FF00h`);
  assert.deepEqual(r.opens, [], `${text}: no file opened`);
  assert.deepEqual(differs(m, before, snapshot(m)), [], `${text}: RAM as before but the line's state`);
}

test("KG59 switch forms", async () => {
  // No switch is parsed: each old form is the entry's tail. The first installs
  // and enters, each later one enters the copy that is in, opening nothing.
  const m = boot({ "MON3.SVC": await mon3File() });
  for (const [i, f] of FORMS.entries()) {
    const r = typed(m, f);
    assert.ok(r.mon3, `${f}: MON3>`);
    assert.deepEqual(r.opens, i ? [] : ["MON3.SVC"], `${f}: the file read once only`);
    leave(m, r);
  }
  assert.deepEqual(services(m), [FIG.line]);
  // Joined to the name the switch is part of it, and the CCP refuses the name as today.
  const before = snapshot(m);
  const r = typed(m, "MON3.SVC/E");
  assert.match(r.out, /\r\nMON3\.SVC\/E\?\r\n/);
  assert.deepEqual([r.code, r.opens, r.mon3], [0xff00, [], false]);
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
    assert.ok(!r.mon3, `${text}: no session`);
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
  assert.deepEqual([v2.mon3, v2.code], [false, 0]);
  assert.doesNotMatch(v2.out, /EXEC/);
  assert.equal(services(m).length, 1);
  m.command("UNLOAD");
  // Installed, never ready, removed by the loader's unload: twice.
  const top = word(m, 6);
  for (let i = 0; i < 2; i += 1) {
    const r = typed(m, "NRDY.SVC");
    assert.match(r.out, /\r\nNRDY\.SVC\?\r\n/);
    assert.deepEqual([r.code, r.mon3, r.opens], [0xff00, false, ["NRDY.SVC"]]);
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
      assert.deepEqual([r.code, r.mon3], [0xff00, false]);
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
  const m = boot({ "MON3.SVC": await mon3File() });
  let r = typed(m, "MON3.SVC");
  assert.deepEqual([r.mon3, r.opens], [true, ["MON3.SVC"]], "MON3.SVC with nothing installed installs and enters");
  leave(m, r);
  assert.deepEqual(services(m), [FIG.line]);
  r = typed(m, "MON3.SVC X /E");
  assert.deepEqual([r.mon3, r.opens], [true, []], "typed again, with any tail, it enters the copy that is in");
  leave(m, r);
  assert.deepEqual(services(m), [FIG.line], "one copy");
  m.command("ERA MON3.SVC");
  r = typed(m, "MON3.SVC");
  assert.ok(r.mon3, "re-entry with the file erased");
  assert.deepEqual(r.opens, [], "re-entry opens no file");
  leave(m, r);
  assert.deepEqual(services(m), [FIG.line], "one copy still");
});

test("KG59 EXIT removes MON3.SVC as the lowest resident, and only then", async () => {
  const m = boot({ "MON3.SVC": await mon3File(), "X.SVC": await execFile() });
  const top = word(m, 6);
  // Alone and lowest: EXIT sets EXRMV, and the warm boot takes it out.
  let r = typed(m, "MON3");
  assert.ok(r.mon3, "MON3 installs and enters");
  r = line(m, "EXIT");
  assert.ok(!r.mon3, "EXIT gives the CCP's prompt");
  assert.doesNotMatch(r.out, /stays installed/, "no message when it can go");
  assert.deepEqual(services(m), [], "removed at the warm boot");
  assert.equal(word(m, 6), top, "(0006h) as before it was installed");
  // A program that ends with JP 0000h (GO 0) leaves it installed.
  assert.ok(typed(m, "MON3").mon3);
  assert.ok(!line(m, "GO 0").mon3, "GO 0 ends the session");
  assert.deepEqual(services(m), [FIG.line], "still installed after JP 0000h");
  // With X installed after it, MON3 isn't lowest: EXIT says so and stays.
  typed(m, "X.SVC");
  assert.equal(services(m).length, 2, "X installed after MON3");
  assert.ok(typed(m, "MON3").mon3, "the copy that is in enters");
  r = line(m, "EXIT");
  assert.ok(!r.mon3);
  assert.match(r.out, /MON3 stays installed\r\n/, "the message");
  assert.equal(services(m).length, 2, "both still installed");
  // Once X is unloaded MON3 is lowest again, and EXIT takes it out.
  m.command("UNLOAD");
  assert.deepEqual(services(m), [FIG.line]);
  assert.ok(typed(m, "MON3").mon3);
  assert.ok(!line(m, "EXIT").mon3);
  assert.deepEqual(services(m), [], "gone once it was lowest");
  assert.equal(word(m, 6), top);
});

/** The page whose image starts at PAGE+25 and the entry it was given, read at the entry: { page, hl }. */
function enteredAt(m, text, pages) {
  const entries = pages.map((p) => (p << 8) + 41);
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

test("KG59 name rule", async () => {
  const mon3 = await mon3File();
  const m = boot({ "MON3.SVC": mon3, "M2.SVC": mon3, "X.SVC": await execFile(), "VDP.SVC": VDP_SVC });
  installMon3(m);
  const [p3] = pages(m);
  // Another name's record: X installs and its own entry runs.
  let r = typed(m, "X.SVC");
  assert.match(r.out, /EXEC X {7}/, "X.SVC enters X");
  assert.ok(!r.mon3, "not MON3");
  assert.deepEqual(r.opens, ["X.SVC"]);
  m.command("UNLOAD");
  // A file without a record is refused, and MON3 is not entered.
  r = typed(m, "VDP.SVC");
  assert.deepEqual([r.mon3, r.code], [false, 0xff00], "VDP.SVC: no record, and no VDP or matrix for its INIT");
  assert.match(r.out, /\r\nVDP\.SVC\?\r\n/);
  // A renamed copy is its own service.
  assert.equal(enteredAt(m, "M2.SVC", [p3, p3 - FIG.pages]), p3 - FIG.pages, "M2.SVC installs and enters the new copy");
  m.runUntil(() => m.waitingForInput() && MON3.test(m.text(m.mark)), 400_000_000, "MON3>");
  leave(m, { mon3: true });
  assert.deepEqual(services(m), [FIG.line, FIG.line]);
  assert.equal(enteredAt(m, "MON3.SVC", [p3, p3 - FIG.pages]), p3, "MON3.SVC enters the one named MON3");
  m.runUntil(() => m.waitingForInput() && MON3.test(m.text(m.mark)), 400_000_000, "MON3>");
  leave(m, { mon3: true });
  // With only M2 installed, MON3.SVC installs its own copy.
  m.reset();
  m.expect(/A(:\S*)?>$/, { from: m.output.length, maxCycles: 400_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
  r = typed(m, "M2.SVC");
  assert.ok(r.mon3);
  leave(m, r);
  const [p2] = pages(m);
  const n = m.opens.length;
  assert.equal(enteredAt(m, "MON3.SVC", [p2, p2 - FIG.pages]), p2 - FIG.pages, "a new copy, named MON3");
  m.runUntil(() => m.waitingForInput() && MON3.test(m.text(m.mark)), 400_000_000, "MON3>");
  assert.deepEqual(opensSince(m, n), ["MON3.SVC"]);
  leave(m, { mon3: true });
  // INIT's BC names the file only for a record: VDP.SVC's bytes at file
  // offsets 25 to 40 are its file's, with the page added where it relocates.
  const vdp = await makeSvc(resolve(ROOT, "services/vdp.asm"), { work: resolve(ROOT, "build/svc") });
  const asLoaded = (page) => Array.from({ length: 16 }, (_, i) => (VDP_SVC[25 + i] + (vdp.fixups.includes(i) ? page : 0)) & 0xff);
  const g = boot({ "VDP.SVC": VDP_SVC, "STARTUP.CMD": startupFile("VDP.SVC") }, { matrix: true, tms: true, glcd: false });
  const [pg] = pages(g);
  assert.deepEqual(bytesAt(g, (pg << 8) + 25, 16), asLoaded(pg), "VDP.SVC by its startup line");
  const p = boot({ "VDP.SVC": VDP_SVC, "GLCD.SVC": GLCD_SVC, "SHELL.SVC": SHELL_SVC, "STARTUP.CMD": startupFile("SHELL.SVC", "GLCD.SVC", "VDP.SVC") }, { matrix: true, tms: true, glcd: true });
  assert.deepEqual(services(p).map((l) => l.split(" ")[0]), ["GLCD", "SHELL"], "on UC1:, GLCD.SVC's console, the startup line gives way");
  p.command("CON VDP");
  const [pp] = pages(p);
  assert.deepEqual(bytesAt(p, (pp << 8) + 25, 16), asLoaded(pp), "VDP.SVC by CON VDP");
});

test("KG59 drive", async () => {
  const m = boot({ "MON3.SVC": await mon3File() });
  installMon3(m);
  let r = typed(m, "B:MON3.SVC");
  assert.ok(r.mon3, "B:MON3.SVC enters A:'s installed copy");
  assert.deepEqual(r.opens, []);
  leave(m, r);
  m.command("UNLOAD");
  const state = loaderState(m);
  r = typed(m, "B:MON3.SVC");
  assert.deepEqual([r.mon3, r.code], [false, 0xff00], "nothing installed and no file on B:");
  assert.match(r.out, /\r\nB:MON3\.SVC\?\r\n/);
  assert.equal(r.opens.length, 1, "B: alone is read: no fallback to A:");
  assert.deepEqual(loaderState(m), state);
});

test("KG59 relocated entry", async () => {
  await assert.rejects(
    async () => {
      const s = await mon3Build();
      packSvc(s.file.subarray(0, s.image), { INIT: s.symbols.INIT + 0x100, REMOVE: s.symbols.REMOVE + 0x100 }, [...s.fixups, 5].sort((a, b) => a - b));
    },
    /entry is relocated/,
    "makeSvc's writer refuses an entry word with a fixup",
  );
  const m = boot({ "REL.SVC": await relFile() });
  const top = word(m, 6);
  for (let i = 0; i < 2; i += 1) {
    const r = typed(m, "REL.SVC");
    assert.deepEqual([r.mon3, r.code], [false, 0xff00], "refused at entry");
    assert.match(r.out, /\r\nREL\.SVC\?\r\n/);
    assert.deepEqual(services(m), [FIG.line], "installed once, and kept");
    assert.equal(word(m, 6), (top & 0xff00) - (FIG.pages << 8), "(0006h) lower by its pages");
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

// MON3.SVC from STARTUP.CMD: the board boots to MON3>, and EXIT leaves it as
// MON3.SVC typed at the first A> and EXIT do. On the VDP's board the line
// follows CON VDP 40's, which loads VDP.SVC, with SHELL.SVC first to run the
// lines after the first; on the GLCD the console is the ROM's.
for (const [board, opts, files, startup] of [
  ["VDP", { matrix: true, tms: true, width: 40 }, { "VDP.SVC": VDP_SVC }, "CON VDP 40"],
  ["GLCD console", { matrix: true }, {}, null],
]) {
  test(`KG59 startup line enters, ${board}`, async () => {
    const svc = await mon3File();
    const lines = startup ? ["SHELL.SVC", startup, "MON3.SVC"] : ["MON3.SVC"];
    const shell = startup ? { "SHELL.SVC": SHELL_SVC } : {};
    const image = card({ ...files, ...shell, "MON3.SVC": svc, "STARTUP.CMD": startupFile(...lines) });
    const names = () => volume(image, "A").list().map((f) => [f.name, f.records]);
    const before = names();
    const { width: _width, ...hardware } = opts;
    const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, ...hardware });
    m.runUntil(() => m.waitingForInput() && MON3.test(m.text(0)), 800_000_000, "MON3> from the startup line");
    assert.doesNotMatch(m.text(0), /\?\r\n/, "no line refused");
    const exit = line(m, "EXIT");
    assert.ok(!exit.mon3, "EXIT leaves MON3>");
    assert.match(exit.out, /\r\nA(:\S*)?>$/);
    const typedOne = machine(card({ ...files, ...shell, "MON3.SVC": svc, ...(startup ? { "STARTUP.CMD": startupFile("SHELL.SVC", startup) } : {}) }), opts);
    assert.ok(line(typedOne, "MON3.SVC").mon3);
    assert.ok(!line(typedOne, "EXIT").mon3);
    assert.deepEqual(bytesAt(m, 0, 0x50), bytesAt(typedOne, 0, 0x50), "page zero as with the line typed");
    assert.deepEqual(services(m), services(typedOne), "the services as with the line typed");
    assert.equal(m.read(m.sym("CONMOD")), typedOne.read(typedOne.sym("CONMOD")), "the console as with the line typed");
    assert.equal(warmTarget(m), m.sym("WBOOTR"), "the warm-boot entry's target is WBOOTR");
    assert.deepEqual(names(), before, "the card's files as they were");
    assert.deepEqual(m.violations, []);
  });
}

test("KG59 lower case /e enters", async () => {
  const m = machine(card({ "MON3.SVC": await mon3File() }));
  assert.ok(line(m, "mon3.svc /e").mon3, "mon3.svc /e gives MON3>");
});

// The return's key-up wait, on the VDP with the matrix and no GLCD, VDP.SVC
// the console. ESCOUT asks for CRT: and returns on a key; on the ROM's LCD
// console, with no VDP driver in, the wait's console poll moves CON: back to
// TTY:, where no key reaches the line, so the wait must ask the route again and
// end. (Until KD-488 it asked for UC1: on the VDP board with no GLCD; UC1: is
// the LCD's now, there whenever the matrix is.) GKEY returns on g, read by
// calls 18 and 54, which leave KPRESS as it was: the wait must judge the whole
// matrix.
const VIEW = { tms: true, matrix: true, glcd: false, width: 40 };
const LCDB = { matrix: true };
const ESCOUT = bin([0x0e, 0x10, 0xd7, 0x20, 0xfb, 0x3e, 0x01, 0x32, 0x03, 0x00, 0xc9]);
const GKEY = bin([0x0e, 0x12, 0xd7, 0x0e, 0x36, 0xd7, 0x30, 0xf8, 0xfe, 0x67, 0x20, 0xf4, 0xc9]);
const ESC_KEY = [1, 4];
const G_KEY = [5, 2];

/** A session on the page's board, or BOARD, with PROG loaded from 4000h and running. */
function running(file, prog, board = VIEW) {
  const m = machine(card({ "MON3.SVC": file, "P.BIN": prog }), board);
  assert.ok(line(m, "MON3.SVC").mon3);
  assert.match(line(m, "LOAD P.BIN").out, /MON3>$/);
  m.type("GO\r");
  runTo(m, 0x4000, 20_000_000);
  runFor(m, 1_000_000);
  return m;
}

/** EXIT, the first line typed after MON3>, gives A> with nothing before it. */
const cleanExit = (m) => assert.match(line(m, "EXIT").out, /^EXIT\r\r\n\r\nA:\S*>$/, "EXIT, the first line typed, goes to the prompt, A: and its volume");

/** ESCOUT ended by Esc, queued as the host queues a key and then held as a person holds it. */
function escFallback(file) {
  const q = running(file, ESCOUT, LCDB);
  let from = q.output.length;
  q.enqueueInput("\x1b", "matrix");
  q.runUntil(() => (q.pumpInput(), !q.pending?.length && q.waitingForInput() && q.text(from).includes("MON3>")), 20_000_000, "MON3> after the queued Esc");
  assert.equal(q.read(3) & 3, 0, "CON: back on TTY:");
  assert.match(q.text(from), /\r\nMON3>$/, "nothing after MON3>");
  cleanExit(q);
  const h = running(file, ESCOUT, LCDB);
  from = h.output.length;
  h.tec1g.applyMatrixKey(...ESC_KEY, true);
  h.runUntil(() => h.waitingForInput() && MON3.test(h.text(from)), 20_000_000, "MON3> on TTY: with Esc still held");
  h.tec1g.applyMatrixKey(...ESC_KEY, false);
  runFor(h, 1_000_000);
  cleanExit(h);
}

/** GKEY ended by g, held past the return and then let go, and queued as the host queues it. */
function gExit(file) {
  const h = running(file, GKEY);
  let from = h.output.length;
  h.tec1g.applyMatrixKey(...G_KEY, true);
  h.runUntil(() => h.pc === 0x0049, 20_000_000, "the return after g");
  runFor(h, 2_000_000);
  assert.ok(!h.text(from).includes("MON3>"), "no MON3> while g is held");
  h.tec1g.applyMatrixKey(...G_KEY, false);
  h.runUntil(() => h.waitingForInput() && MON3.test(h.text(from)), 20_000_000, "MON3> once g is up");
  cleanExit(h);
  const q = running(file, GKEY);
  from = q.output.length;
  q.enqueueInput("g", "matrix");
  q.runUntil(() => (q.pumpInput(), !q.pending?.length && q.waitingForInput() && q.text(from).includes("MON3>")), 30_000_000, "MON3> after the queued g");
  assert.match(q.text(from), /\r\nMON3>$/, "nothing after MON3>");
  cleanExit(q);
}

test("key-up wait: Esc with CRT: asked for and no VDP driver reaches MON3>, the wait asking the route again", async () => {
  escFallback(await mon3File());
});

test("key-up wait mutant: the route read once waits on TTY: for the held Esc", async () => {
  const file = svcMutant(await mon3Build(), (b, at) => {
    const i = find(b, at("KEYUP"), [0x0e, 0x06, 0xcd, null, null, 0x18], 48);
    b[i + 6] += 6; // the loop back past the route's test
  });
  assert.throws(() => escFallback(file), /no MON3> on TTY: with Esc still held/);
});

test("key-up wait: g, read by calls 18 and 54, holds MON3> back until it is up, and never reaches the line", async () => {
  gExit(await mon3File());
});

test("key-up wait mutant: release judged by KEYPRESS alone gives MON3> while g is held", async () => {
  const file = svcMutant(await mon3Build(), (b, at) => {
    const i = find(b, at("KEYUP"), [0x3a, 0xef, 0xbf, 0x3c, 0x20], 24);
    b[i + 4] = 0x00; // NOP NOP: KBLAST not asked
    b[i + 5] = 0x00;
  });
  assert.throws(() => gExit(file), /no MON3> while g is held/);
});

// The Matrix switch goes off mid-session, so the keypad is scanKeys's input,
// while Tecos, which latched the matrix at cold boot, still reads it into
// the line. g is held on the matrix and keypad AD ends KPROG. The wait scans
// the matrix on every pass whatever the input, so it records g as held and
// holds MON3> back until g is up too, and g never reaches the line.
const KPROG = bin([0x0e, 0x10, 0xd7, 0x20, 0xfb, 0xc9]);

function heldThroughKeypad(file) {
  const m = machine(card({ "MON3.SVC": file, "P.BIN": KPROG }), VIEW);
  assert.ok(line(m, "MON3.SVC").mon3);
  assert.match(line(m, "LOAD P.BIN").out, /MON3>$/);
  m.type("GO\r");
  runTo(m, 0x4000, 20_000_000);
  runFor(m, 1_000_000);
  m.tec1g.state.input.matrixModeEnabled = false; // the keypad is scanKeys's input
  m.tec1g.applyMatrixKey(...G_KEY, true);
  runFor(m, 500_000);
  const from = m.output.length;
  m.tec1g.applyKey(KEYAD, true);
  m.runUntil(() => m.pc === 0x0049, 20_000_000, "the return after AD");
  m.tec1g.applyKey(KEYAD, false);
  runFor(m, 3_000_000);
  assert.ok(!m.text(from).includes("MON3>"), "no MON3> while g is held");
  m.tec1g.applyMatrixKey(...G_KEY, false);
  m.runUntil(() => m.waitingForInput() && m.text(from).includes("MON3>"), 20_000_000, "MON3> once g is up");
  assert.match(m.text(from), /\r\nMON3>$/, "nothing after MON3>");
  assert.equal(m.read(3) & 3, 1, "CON: still on CRT:");
  cleanExit(m);
}

test("key-up wait: with the Matrix switch off mid-session, g held on the matrix while keypad AD ends the program holds MON3> back, and never reaches the line", async () => {
  heldThroughKeypad(await mon3File());
});

test("key-up wait mutant: the wait without its own matrix scan gives MON3> while g is held", async () => {
  const file = svcMutant(await mon3Build(), (b, at) => {
    const i = find(b, at("KEYUP"), [0x3a, 0x03, 0x00, 0x0f, 0x30, null, 0xcd, null, null, 0xcd], 16);
    b.fill(0, i + 9, i + 12); // NOPs for CALL MSCAN
  });
  assert.throws(() => heldThroughKeypad(file), /no MON3> while g is held/);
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
  const two = startupFile("SHELL.SVC", "VDP.SVC", "VDP.SVC");
  const p = boot({ "VDP.SVC": VDP_SVC, "GLCD.SVC": GLCD_SVC, "SHELL.SVC": SHELL_SVC, "STARTUP.CMD": startupFile("SHELL.SVC", "GLCD.SVC", "VDP.SVC", "VDP.SVC") }, { matrix: true, tms: true, glcd: true });
  assert.doesNotMatch(p.text(), /VDP\.SVC\?/, "CON: on UC1:: quiet");
  assert.equal(code(p), 0);
  const q = boot({ "VDP.SVC": VDP_SVC, "SHELL.SVC": SHELL_SVC, "STARTUP.CMD": two }, { matrix: true, tms: true, glcd: false });
  assert.match(q.text(), /VDP\.SVC\?/, "CON: off UC1:: VDP.SVC?");
  assert.deepEqual(services(q).map((l) => l.split(" ")[0]), ["VDP", "SHELL"]);
  // A service claiming RST 7, twice: the slot holds its JP, so refused.
  const claim = (await demoSvc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 })).file;
  const c = boot({ "CLAIM.SVC": claim });
  assert.deepEqual(typed(c, "CLAIM.SVC").code, 0);
  r = typed(c, "CLAIM.SVC");
  assert.match(r.out, /CLAIM\.SVC\?/);
  assert.equal(c.read(c.sym("SVCRC")), 0, "SVCRC 0: refused");
  assert.equal(services(c).length, 1);
  // MON3.SVC twice: one copy, entered twice.
  const m = boot({ "MON3.SVC": await mon3File() });
  installMon3(m);
  installMon3(m);
  assert.deepEqual(services(m), [FIG.line]);
});

// ROM mutants: each is the build's ROM with one test of the /E path
// taken out, and each must fail the case named.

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
  const m = mutantBoot(mut, { "MON3.SVC": await mon3File(), "M2.SVC": await mon3File() });
  installMon3(m);
  installMon3(m);
  // A second ready copy named MON3, made by hand: M2's record given MON3's name.
  const r = typed(m, "M2.SVC");
  leave(m, r);
  const [p2] = pages(m);
  for (let i = 0; i < 8; i += 1) m.write((p2 << 8) + 25 + 6 + i, "MON3    ".charCodeAt(i));
  assert.ok(line(m, "MON3.SVC").mon3);
});

test("KG59 mutant: without EXREC's ready test, NRDY.SVC enters", async () => {
  const mut = romMutant((b, sym) => {
    const i = at(b, sym("EXREC"), [0x2f, 0xe6, 0x03], 16); // CPL; AND 3
    b[i] = 0xaf; // XOR A: always ready, and asking to be entered
  });
  const m = mutantBoot(mut, { "NRDY.SVC": await execFile({ V_NRDY: 1 }) });
  assert.match(line(m, "NRDY.SVC").out, /EXEC X/);
});

test("KG59 mutant: without EXFIND's name compare, VDP.SVC and X.SVC enter MON3", async () => {
  const mut = romMutant((b, sym) => {
    const i = at(b, sym("EXF2"), [0x1a, 0xbe, 0x20, null], 8); // LD A,(DE); CP (HL); JR NZ,EXF3
    b[i + 2] = b[i + 3] = 0;
  });
  const m = mutantBoot(mut, { "MON3.SVC": await mon3File(), "VDP.SVC": VDP_SVC, "X.SVC": await execFile() });
  installMon3(m);
  let r = line(m, "VDP.SVC");
  assert.ok(r.mon3, "VDP.SVC enters MON3");
  leave(m, r);
  r = line(m, "X.SVC");
  assert.ok(r.mon3, "X.SVC enters MON3, not X");
  leave(m, r);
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
  assert.ok(hl < p << 8 || hl >= (p + 8) << 8, `the entry ${hl.toString(16)} is outside the service's pages`);
});

// MON3.SVC's session: what it takes in page zero, what each way out gives
// back, the warm-boot hook an exit can leave, and a second entry.

/**
 * MON3.SVC built from services/mon3.asm with EDITS ([old, new], each found
 * once) applied to its source: a mutant or a variant, built beside the build.
 */
const mon3Variant = memo(async (edits) => libVariant(edits));

// Steps of services/mon3.asm that the IM and IOBYTE mutants name: the hook's IM 1,
// and the IOBYTE's copy in the hook and in EXIT's restore.
const HOOK_IM1 = "  im 1           ; Tecos's mode\n";
const HOOK_IO = "  call resetDrv  ; vectors rebuilt\n  ld hl,SaveIo\n  ld de,IOBYTE   ; and the drive\n";
const REST_IO = "restore:\n  scf            ; CY: put back\n";
// EXIT's restore begun past ZeroTab's first range and SaveIo's two bytes.
const REST_SKIP_IO = "restore:\n  ld hl,ZeroTab+3\n  ld de,SaveIo+2\n  scf\n  jr zeroCopy+6\n"; // past its two loads

const SLOTS = [0x08, 0x10, 0x18, 0x20, 0x28, 0x30];
const DEFAULT_SLOT = [0, 0, 0, 0, 0, 0, 0, 0xc9];
const hex2 = (n) => n.toString(16).toUpperCase().padStart(2, "0");

/** The page of the installed service named NAME, the newest first. */
const pageOf = (m, name = "MON3") => pages(m).find((p) => String.fromCharCode(...bytesAt(m, (p << 8) + 17, 8)).trimEnd() === name);

/** SVC's bytes from file offset AT, N of them, as loaded at PAGE: the page added where it relocates. */
const asLoaded = (svc, page, at, n) => Array.from({ length: n }, (_, i) => (svc.file[at + i] + (svc.fixups.includes(at + i - 25) ? page : 0)) & 0xff);

/** Restart slots and the NMI entry whose JP, or session form, targets [LO, HI). */
function vectorsInto(m, lo, hi) {
  const out = [];
  for (const s of [...SLOTS, 0x38, 0x66]) {
    const b = bytesAt(m, s, 4);
    const t = b[0] === 0xc3 ? b[1] | (b[2] << 8) : b[0] === 0xe5 && b[1] === 0x21 ? b[2] | (b[3] << 8) : -1;
    if (t >= lo && t < hi) out.push(s.toString(16));
  }
  return out;
}

/** Run M to the CCP's prompt, answering a BDOS error's key. */
function toPrompt(m, from = m.mark) {
  for (let i = 0; i < 20; i += 1) {
    const n = m.output.length;
    const end = m.cycles + 40_000_000;
    m.runUntil(() => m.cycles >= end || (m.waitingForInput() && PROMPT.test(m.text(from))), 60_000_000, "the CCP's prompt");
    if (m.waitingForInput() && PROMPT.test(m.text(from))) return m.text(from);
    if (m.waitingForInput() && m.output.length === n) m.type("\r");
  }
  throw new Error(`no prompt: ${m.text(from)}`);
}

/** IM 2 and a new IOBYTE, its CON: field kept: the state each exit must put back. Ten bytes. */
const UNSETTLE = [0xed, 0x5e, 0x3a, 0x03, 0x00, 0xee, 0x54, 0x32, 0x03, 0x00]; // IM 2; LD A,(0003h); XOR 54h; LD (0003h),A
/** The test programs a session runs. ENTRY is MON3.SVC's execution entry, for REC.BIN. */
const PROGRAMS = (entry = 0) => ({
  "SET.BIN": bin(UNSETTLE, 0xc9), // and RET
  "RST0.BIN": bin(UNSETTLE, 0xc7), // and RST 00h
  "JP0.BIN": bin(UNSETTLE, 0xc3, 0, 0), // and JP 0000h
  "XP.BIN": bin(0x3a, 0x40, 0x00, 0xf6, 0x04, 0xd3, 0xff, 0xc3, 0x00, 0x00), // EXPAND on, JP 0000h
  "REC.BIN": bin(0xcd, entry & 0xff, entry >> 8, 0xc9), // CALL the entry; RET
  "X.COM": bin(0xc9),
});
/** A program that leaves JP TARGET in SLOT, in the form warm boot keeps: the JP, then five zeros. */
const setJp = (slot, target) => bin(0x21, slot, 0x00, 0x36, 0xc3, 0x23, 0x36, target & 0xff, 0x23, 0x36, target >> 8, 0x21, slot + 7, 0x00, 0x36, 0x00, 0xc9);

/** A machine with MON3.SVC (FILE, or the build's) installed, the programs on A:. */
async function installed(file, extra = {}) {
  const m = boot({ "MON3.SVC": file ?? (await mon3File()), ...PROGRAMS(FIG.entry), ...extra });
  installMon3(m);
  return m;
}

/** MON3.SVC /E refused at its entry: the message, FF00h, and page zero and the service's pages as at the entry. */
function refusedAtEntry(m, message) {
  const p = pageOf(m);
  const entry = (p << 8) + 41;
  const service = () => bytesAt(m, p << 8, 0x800);
  m.mark = m.output.length;
  m.type("MON3.SVC\r");
  m.runUntil(() => m.pc === entry, 100_000_000, "the entry");
  const [pz, svc] = [bytesAt(m, 0, 0x100), service()];
  const out = toPrompt(m);
  assert.ok(out.includes(message), `${message} in ${JSON.stringify(out)}`);
  assert.equal(code(m), 0xff00, "FF00h");
  const moved = (now, was, base) => now.flatMap((v, i) => (v === was[i] ? [] : [`${(base + i).toString(16)}: ${was[i].toString(16)} to ${v.toString(16)}`]));
  assert.deepEqual(moved(bytesAt(m, 0, 0x100), pz, 0), [], "0000h-00FFh as at the entry");
  assert.deepEqual(moved(service(), svc, p << 8), [], "the service as at the entry");
}

/** CLAIMnn.SVC: a test service claiming slot nn and writing its JP there. */
const claimFiles = async (slots) => Object.fromEntries(await Promise.all(slots.map(async (s) => [`CLAIM${hex2(s)}.SVC`, (await demoSvc({ V_VEC: 1, VECAT: s, FLAGS: 1 | (1 << (s >> 3)) })).file])));

test("KG61 RST 1 to 6 are never held at the entry: a program's JP is swept, and a claim is refused at load", async () => {
  const sets = Object.fromEntries(SLOTS.map((s) => [`SET${hex2(s)}.COM`, setJp(s, 0xc003)]));
  const m = await installed(undefined, { ...sets, ...(await claimFiles(SLOTS)) });
  for (const s of SLOTS) {
    // A JP into ROM that a finished program left: the warm boot sweeps it (Origo KD-434).
    m.command(`SET${hex2(s)}`);
    assert.deepEqual(bytesAt(m, s, 8), DEFAULT_SLOT, `RST ${hex2(s)} swept`);
    const r = typed(m, "MON3.SVC");
    assert.ok(r.mon3, `MON3> with RST ${hex2(s)} swept`);
    leave(m, r);
    // A service claiming the slot: refused before anything changes.
    const c = typed(m, `CLAIM${hex2(s)}.SVC`);
    assert.match(c.out, new RegExp(`CLAIM${hex2(s)}\\.SVC\\?`), `CLAIM${hex2(s)}.SVC refused`);
    assert.equal(m.read(m.sym("SVCRC")), 0, "SVCRC 0: refused");
    assert.deepEqual(bytesAt(m, s, 8), DEFAULT_SLOT);
  }
});

test("KG61 0038h held", async () => {
  const m = await installed(undefined, await claimFiles([0x38]));
  const claim = (await demoSvc({ V_VEC: 1, VECAT: 0x38, FLAGS: 1 | 0x80 })).file;
  assert.ok(claim);
  assert.equal(typed(m, "CLAIM38.SVC").code, 0);
  m.command("X");
  const held = bytesAt(m, 0x38, 8);
  assert.equal(held[0], 0xc3, "0038h holds the claim's JP");
  const r = typed(m, "MON3.SVC");
  assert.ok(r.mon3, "the session starts");
  assert.match(r.out, /RST 38 held: no interrupts\r\n(?:(?!MON3>)[^])*MON3>$/, "the message before the first MON3>");
  assert.deepEqual(bytesAt(m, 0x38, 8), held, "0038h as it was in the session");
  leave(m, r);
  assert.deepEqual(bytesAt(m, 0x38, 8), held, "and after EXIT");
});

/** The session's page zero for MON3.SVC (SVC) at PAGE: { slots, stub, nmi, target }. */
function sessionForm(svc, page) {
  const at = (name) => (page << 8) + svc.symbols[name];
  const form = (h) => [0xe5, 0x21, h & 0xff, h >> 8, 0xc3, 0x41, 0x00, 0x00];
  const slots = Object.fromEntries([...SLOTS, 0x38].map((s) => [s, form(at(`RST${hex2(s)}`))]));
  return { slots, stub: asLoaded(svc, page, svc.symbols.STUBCODE, 15), nmi: asLoaded(svc, page, svc.symbols.NMICODE, 6), target: at("HOOK") };
}

test("KG61 session page zero", async () => {
  const svc = await mon3Build();
  const m = await installed();
  const p = pageOf(m);
  assert.ok(line(m, "MON3.SVC").mon3);
  const want = sessionForm(svc, p);
  for (const [s, form] of Object.entries(want.slots)) assert.deepEqual(bytesAt(m, Number(s), 8), form, `slot ${Number(s).toString(16)}h: E5 21 lo hi C3 41 00`);
  assert.deepEqual(bytesAt(m, 0x41, 15), want.stub, "0041h-004Fh: the stub, GO's return and the RETN");
  assert.deepEqual(bytesAt(m, 0x41, 15).slice(13), [0xed, 0x45], "004Eh: RETN");
  assert.deepEqual(bytesAt(m, 0x66, 6), want.nmi, "0066h: MON-3's NMI entry");
  assert.deepEqual(bytesAt(m, 0x66, 6), [0xe5, 0x2a, 0x94, 0x08, 0xe3, 0xc9]);
  assert.equal(warmTarget(m), want.target, "the warm-boot target is the hook");
  leave(m, { mon3: true });
});

/** Assert that M runs IM 2 and IOBYTE IO's new value: UNSETTLE's work. */
function unsettled(m, how, io) {
  assert.equal(m.cpu.cpu.imode, 2, `${how}: the program set IM 2`);
  assert.equal(m.read(3), io ^ 0x54, `${how}: and a new IOBYTE`);
}

/** Leave a session by HOW, from MON3> on M: the text to the CCP's prompt. With SETTLE, IM 2 and a new IOBYTE first. */
function exitBy(m, how, settle = false) {
  const io = m.read(3);
  const program = how.endsWith(".BIN");
  if (settle && !program) {
    assert.match(line(m, "LOAD SET.BIN").out, /MON3>$/);
    assert.match(line(m, "GO").out, /MON3>$/);
    unsettled(m, how, io);
  }
  m.mark = m.output.length;
  if (how === "EXIT") m.type("EXIT\r");
  else if (how === "^C") m.type("\x03");
  else if (how === "LOAD error") m.type("LOAD E:NONE.BIN\r");
  else {
    assert.match(line(m, `LOAD ${how}`).out, /MON3>$/);
    m.mark = m.output.length;
    m.type("GO\r");
    if (settle) {
      runTo(m, 0x4000 + UNSETTLE.length);
      unsettled(m, how, io);
    }
  }
  return toPrompt(m);
}

const EXITS = ["EXIT", "^C", "RST0.BIN", "JP0.BIN", "LOAD error", "XP.BIN"];

async function sixExits(svc, exits = EXITS) {
  svc ??= await mon3Build();
  const m = await installed(svc.file);
  const p = pageOf(m);
  for (const how of exits) {
    const before = bytesAt(m, 0, 0x100);
    assert.ok(line(m, "MON3.SVC").mon3, how);
    const out = exitBy(m, how, how !== "XP.BIN");
    if (how === "LOAD error") assert.match(out, /E:/, "the BDOS's error on E:");
    const expand = how === "XP.BIN";
    assert.deepEqual(vectorsInto(m, p << 8, (p + 8) << 8), [], `${how}: no vector into MON3.SVC`);
    assert.deepEqual(bytesAt(m, 0x08, 0x38), before.slice(0x08, 0x40), `${how}: 0008h-003Fh as before /E`);
    if (!expand) assert.deepEqual(bytesAt(m, 3, 2), before.slice(3, 5), `${how}: 0003h-0004h as before`);
    if (!expand) assert.equal(m.cpu.cpu.imode, 1, `${how}: IM 1`);
  }
}
test("KG61 six exits", () => sixExits());

async function staleInactive(svc) {
  svc ??= await mon3Build();
  const m = await installed(svc.file);
  // 0066h lies in the default FCB, which the CCP writes for each command:
  // this tail's type puts "YZ" there, which a hook that acted would put back.
  assert.ok(line(m, "MON3.SVC A.XYZ").mon3);
  exitBy(m, "XP.BIN");
  assert.equal(warmTarget(m), (pageOf(m) << 8) + svc.symbols.HOOK, "the EXPAND 1 exit passed the hook");
  m.command("CON BAT");
  const io = m.read(3);
  m.command("X");
  assert.equal(m.read(3), io, "IOBYTE as CON set it");
  assert.deepEqual(bytesAt(m, 0x66, 6), [0x20, 0x20, 0, 0, 0, 0], "0066h as the CCP wrote it for X, not put back");
  assert.equal(warmTarget(m), m.sym("WBOOTR"), "the hook is gone");
  m.command("CON TTY");
}
test("KG61 stale hook inactive", () => staleInactive());

async function staleThenEntry(svc) {
  svc ??= await mon3Build();
  const m = await installed(svc.file);
  assert.ok(line(m, "MON3.SVC").mon3);
  exitBy(m, "XP.BIN");
  assert.ok(line(m, "MON3.SVC").mon3, "entry with a stale hook");
  assert.ok(!line(m, "EXIT", { maxCycles: 100_000_000 }).mon3);
  assert.match(line(m, "X", { maxCycles: 100_000_000 }).out, /A(:\S*)?>$/, "a .COM's exit reaches the prompt");
  assert.equal(warmTarget(m), m.sym("WBOOTR"));
}
test("KG61 stale hook then entry", () => staleThenEntry());

async function recursion(svc) {
  svc ??= await mon3Build();
  const m = await installed(svc.file);
  const entry = (pageOf(m) << 8) + 41;
  assert.equal(entry, FIG.entry, `REC.BIN calls the entry at ${FIG.entry.toString(16)}h`);
  assert.ok(line(m, "MON3.SVC").mon3);
  assert.match(line(m, "LOAD REC.BIN").out, /MON3>$/);
  const pz = bytesAt(m, 0, 0x100);
  let back = false;
  m.mark = m.output.length;
  m.type("GO\r");
  m.runUntil(() => {
    if (m.pc === 0x4003) back = true; // the program's RET, after the call
    return m.waitingForInput() && MON3.test(m.text(m.mark));
  }, 100_000_000, "MON3> after the program");
  const out = m.text(m.mark);
  assert.match(out, /MON3 active\r\n/);
  assert.ok(back, "the call returned to the program");
  assert.deepEqual(bytesAt(m, 0, 0x100), pz, "the session's page zero");
  leave(m, { mon3: true });
}
test("KG61 recursion", () => recursion());

const BAZC = pinned("BAZC.COM");
const RTL = pinned("BAZC.RTL");

test("KG61 bazc and 0038h after", { skip: BAZC.skip || RTL.skip, timeout: 900_000 }, async () => {
  check(BAZC);
  check(RTL);
  const image = card({ "MON3.SVC": await mon3File(), "BAZC.COM": readFileSync(BAZC.path), "BAZC.RTL": readFileSync(RTL.path), ...(await claimFiles([0x38])) });
  volume(image, "A").write("TIMES.BAS", readFileSync(resolve(ROOT, "programs/TIMES.BAS")), { text: true });
  const m = countOpens(machine(image));
  const r = typed(m, "MON3.SVC");
  assert.ok(r.mon3);
  leave(m, r);
  assert.match(line(m, "BAZC TIMES", { maxCycles: 2_000_000_000 }).out, /COM written\r\n/, "BAZC compiles TIMES after a session");
  assert.equal(sha(volume(image, "A").read("TIMES.COM")), TIMES_COM, "TIMES.COM's bytes");
  const ask = (text, want) => {
    m.mark = m.output.length;
    m.type(text);
    return m.expect(want, { maxCycles: 400_000_000 });
  };
  ask("TIMES\r", /WHAT IS YOUR NAME\? $/);
  ask("TEC\r", /PICK A NUMBER, 1 TO 12\? $/);
  ask("13\r", /PLEASE PICK 1 TO 12\.\r\nPICK A NUMBER, 1 TO 12\? $/);
  const out = ask("7\r", /\r\nA(:\S*)?>$/);
  assert.match(out, / 7  X 7  = 49 [^]*THEY ADD UP TO 546 [^]*GOODBYE, TEC!/, "TIMES runs");
  // 0038h is the default after the session, so a claim on it loads.
  assert.equal(typed(m, "CLAIM38.SVC").code, 0, "a claim on 0038h loads");
  assert.equal(m.read(0x38), 0xc3);
  assert.deepEqual(m.violations, []);
});

// Service mutants of the session: each is MON3.SVC built with one step changed, and
// each must fail the figure named.

test("KG61 mutant: a session form starting with C3h is kept by the sweep after the EXPAND 1 exit", async () => {
  const svc = await mon3Variant([
    ["  ld a,$E5       ; PUSH HL\n  ld (de),a\n  inc de\n  ld a,$21       ; LD HL,nn\n  ld (de),a\n  inc de\n", "  ld a,$C3\n  ld (de),a\n  inc de\n"],
    ["  ld (de),a      ; the eighth byte\n  inc de\n", "  ld (de),a\n  inc de\n  ld (de),a\n  inc de\n"],
  ]);
  await assert.rejects(sixExits(svc, ["XP.BIN"]), /XP\.BIN: no vector into MON3\.SVC/);
});

test("KG61 mutant: a hook without IM 1 leaves IM 2 after RST 00h", async () => {
  const svc = await mon3Variant([[HOOK_IM1, ""]]);
  await assert.rejects(sixExits(svc, ["RST0.BIN"]), /RST0\.BIN: IM 1/);
});

test("KG61 mutant: an EXIT without IM 1 leaves IM 2", async () => {
  const svc = await mon3Variant([["  im 1\n  call resetDrv  ; the drives reset\n", "  call resetDrv  ; the drives reset\n"]]);
  await assert.rejects(sixExits(svc, ["EXIT"]), /EXIT: IM 1/);
});

test("KG61 mutant: a hook that skips the IOBYTE's copy leaves the program's after JP 0000h", async () => {
  const svc = await mon3Variant([[HOOK_IO, HOOK_IO.replace("ld de,IOBYTE  ", "ld de,SAVEIO   ")]]);
  await assert.rejects(sixExits(svc, ["JP0.BIN"]), /JP0\.BIN: 0003h-0004h as before/);
});

test("KG61 mutant: an EXIT that skips the IOBYTE's copy leaves the program's", async () => {
  const svc = await mon3Variant([[REST_IO, REST_SKIP_IO]]);
  await assert.rejects(sixExits(svc, ["EXIT"]), /EXIT: 0003h-0004h as before/);
});

test("KG61 mutant: a hook that acts without the session form puts IOBYTE back after CON BAT", async () => {
  const svc = await mon3Variant([["  ld a,($0010)\n  cp $E5         ; a form?\n  jr nz,.onward  ; no session\n  ld hl,($0012)\n  ld a,l\n  cp LOW(rst10)  ; to our RST 10h?\n  jr nz,.onward\n  ld a,h\n  cp HIGH(rst10)    ; and ours?\n  jr nz,.onward\n", ""]]);
  await assert.rejects(staleInactive(svc), /IOBYTE as CON set it/);
});

test("KG61 mutant: an entry that leaves a stale hook warm boots for ever", async () => {
  const svc = await mon3Variant([["  call unhook    ; a stale hook out\n", ""]]);
  await assert.rejects(staleThenEntry(svc), /within 100000000 cycles/);
});

test("KG61 mutant: without the recursion test a second session starts and the program's stack is lost", async () => {
  const svc = await mon3Variant([["  call active    ; Z: in a session\n  ld de,MsgBusy  ; MON3 active\n  jr z,.refuse   ; so refuse it\n", ""]]);
  await assert.rejects(recursion(svc));
});

// LOAD and GO, what a program's return gives back, and the disk.

const pattern = (records, seed = 0) => Uint8Array.from({ length: records * 128 }, (_, i) => (i * 7 + (i >> 7) + seed) & 0xff);
const tpaDigest = (m) => sha(Uint8Array.from(bytesAt(m, 0x100, (word(m, 6) & 0xff00) - 0x100)));
const runnable = (m, svc) => m.read((pageOf(m) << 8) + svc.symbols.RUNNABLE);

/** A session on a card with FILES and the programs, MON3.SVC installed and entered. */
async function inSession(files = {}, opts) {
  const svc = opts?.svc ?? (await mon3Build());
  const m = boot({ "MON3.SVC": svc.file, ...PROGRAMS(FIG.entry), ...files }, opts?.machine);
  installMon3(m);
  const pz = bytesAt(m, 0, 0x100);
  assert.ok(line(m, "MON3.SVC").mon3);
  return { m, svc, pz };
}
const refused = (r) => /\r\n\?\r\n\r\nMON3>$/.test(r.out);
const ok = (r) => r.mon3 && !/\r\n\?\r\n/.test(r.out);

test("KG62 bin loads", async () => {
  const top = FIG.top; // (0006h) with MON3.SVC alone on the starter card
  const full = pattern((top - 0x4000) / 128);
  const low = pattern((0x800 - 0x100) / 128, 1);
  const one = pattern(1, 2);
  const { m, svc } = await inSession({ "FULL.BIN": full, "LOW.BIN": low, "ONE.BIN": one });
  assert.equal(word(m, 6), top);
  for (const [cmd, at, bytes] of [["LOAD FULL.BIN", 0x4000, full], ["LOAD LOW.BIN 100", 0x100, low], ["LOAD ONE.BIN 900", 0x900, one]]) {
    const r = line(m, cmd);
    assert.ok(ok(r), `${cmd}: ${JSON.stringify(r.out)}`);
    assert.deepEqual(bytesAt(m, at, bytes.length), [...bytes], `${cmd}: whole records at ${at.toString(16)}h`);
    assert.equal(runnable(m, svc), 1, `${cmd}: runnable`);
  }
  leave(m, { mon3: true });
});

async function refusedLoads(variant) {
  const top = FIG.top;
  const { m, svc } = await inSession({ "OVER.BIN": pattern((top - 0x4000) / 128 + 1), "THREE.BIN": pattern(3), "FIFTEEN.BIN": pattern(15), "EMPTY.BIN": new Uint8Array(0), "ONE.BIN": pattern(1) }, { svc: variant });
  for (const cmd of [
    "LOAD OVER.BIN", // one record past the top
    "LOAD ONE.BIN 0", // page zero
    "LOAD ONE.BIN 80",
    "LOAD ONE.BIN FF80", // wraps past FFFFh into page zero
    "LOAD THREE.BIN 700", // ends inside 08xxh
    "LOAD ONE.BIN 800", // starts in it
    "LOAD ONE.BIN 8F0",
    "LOAD FIFTEEN.BIN 100", // 0100h-087Fh
    "LOAD EMPTY.BIN",
    "LOAD NONE.BIN", // not found
  ]) {
    assert.ok(ok(line(m, "LOAD ONE.BIN 5000")), "a good load first");
    const before = tpaDigest(m);
    const r = line(m, cmd);
    assert.ok(refused(r), `${cmd}: ? (${JSON.stringify(r.out)})`);
    assert.equal(tpaDigest(m), before, `${cmd}: nothing written in the TPA`);
    assert.equal(runnable(m, svc), 0, `${cmd}: nothing runnable`);
  }
  leave(m, { mon3: true });
}
test("KG62 refused loads", () => refusedLoads());

test("KG62 disk error", async () => {
  const { m, svc } = await inSession({ "BIG.BIN": pattern(200) });
  m.mark = m.output.length;
  m.type("LOAD BIG.BIN\r");
  const at40 = pattern(41).subarray(40 * 128, 40 * 128 + 2);
  m.runUntil(() => m.read(0x4000 + 40 * 128) === at40[0] && m.read(0x4001 + 40 * 128) === at40[1], 200_000_000, "40 records read");
  const sd = m.sd;
  m.sd = null; // the card taken out
  const from = m.mark;
  m.runUntil(() => m.waitingForInput() && /Bad Sector$/.test(m.text(from)), 200_000_000, "the BDOS's error");
  m.sd = sd; // and put back before the key
  m.type("\r");
  const out = toPrompt(m, from);
  assert.match(out, /Bdos Err On A: Bad Sector\r\nA(:\S*)?>$/, "warm boot to A>");
  assert.equal(warmTarget(m), m.sym("WBOOTR"), "the session ended");
  assert.ok(line(m, "MON3.SVC").mon3);
  assert.equal(runnable(m, svc), 0);
  assert.ok(refused(line(m, "GO")), "nothing runnable at re-entry");
  leave(m, { mon3: true });
});

test("KG62 go", async () => {
  const { m } = await inSession({ "RET.BIN": bin(0xc9) });
  assert.ok(refused(line(m, "GO")), "GO before any good load");
  assert.ok(ok(line(m, "LOAD RET.BIN")));
  assert.ok(refused(line(m, "LOAD NONE.BIN")));
  assert.ok(refused(line(m, "GO")), "GO after a refused load");
  assert.ok(ok(line(m, "LOAD RET.BIN 5000")));
  m.mark = m.output.length;
  m.type("GO 5000\r");
  runToPc(m, 0x5000);
  m.runUntil(() => m.waitingForInput() && MON3.test(m.text(m.mark)), 50_000_000, "MON3>");
  leave(m, { mon3: true });
});
test("KG62 operands", async () => {
  const { m, svc } = await inSession({ "ONE.BIN": pattern(1) });
  for (const cmd of ["LOAD ONE.BIN 14000", "LOAD ONE.BIN 04000", "LOAD ONE.BIN 4000X", "LOAD 1:ONE.BIN", "LOAD Q:ONE.BIN", "LOAD @:ONE.BIN", "GO 14000", "GO 4000X"]) {
    assert.ok(ok(line(m, "LOAD ONE.BIN 5000")), "a good load first");
    const before = tpaDigest(m);
    const r = line(m, cmd);
    assert.ok(refused(r), `${cmd}: ? (${JSON.stringify(r.out)})`);
    assert.equal(tpaDigest(m), before, `${cmd}: nothing written in the TPA`);
    if (cmd.startsWith("LOAD")) assert.equal(runnable(m, svc), 0, `${cmd}: nothing runnable`);
  }
  assert.ok(ok(line(m, "LOAD A:ONE.BIN 4000")), "A: and four digits load");
  leave(m, { mon3: true });
});
const runToPc = (m, pc) => m.runUntil(() => m.pc === pc, 50_000_000, `pc ${pc.toString(16)}`);

test("KG62 restoration", async () => {
  // IM 1 with USER_INT on EI; RETI at 4020h, PROT_MODE written, then the
  // latch with PROTECT and CAPS, and RET.
  const prog = new Uint8Array(0x80);
  prog.set([0x21, 0x20, 0x40, 0x22, 0x92, 0x08, 0xed, 0x56, 0xfb, 0x3e, 0x01, 0x32, 0x9e, 0x08, 0x3a, 0x40, 0x00, 0xf6, 0x82, 0xd3, 0xff, 0xc9]);
  prog.set([0xfb, 0xed, 0x4d], 0x20);
  const { m, pz } = await inSession({ "REST.BIN": prog });
  let port1 = -1;
  const write = m.tec1g.ioHandlers.write;
  m.tec1g.ioHandlers.write = (port, value) => {
    if ((port & 0xff) === 0x01) port1 = value;
    return write(port, value);
  };
  assert.ok(ok(line(m, "LOAD REST.BIN")));
  m.mark = m.output.length;
  m.type("GO\r");
  runToPc(m, 0x4015); // the program's RET, with its latch written
  assert.equal(m.sysCtrl & 0x82, 0x82, "the program set PROTECT and CAPS");
  m.runUntil(() => m.waitingForInput() && MON3.test(m.text(m.mark)), 50_000_000, "MON3>");
  assert.equal(m.cpu.cpu.iff1 ? 1 : 0, 0, "interrupts off at MON3>");
  assert.equal(m.sysCtrl, m.read(0x40), "the latch equals LATCHV");
  assert.equal(m.sysCtrl & 0x02, 0, "PROTECT clear");
  assert.equal(m.sysCtrl & 0x80, 0, "CAPS as LATCHV holds it: clear");
  assert.equal(port1 & 0x40, 0x40, "port 01h's bit 6 high: TX idle");
  leave(m, { mon3: true });
  assert.equal(m.cpu.cpu.imode, 1, "IM 1 after EXIT");
  assert.equal(m.sysCtrl, m.sym("LATCLAS"), "the latch LATCLAS");
  assert.deepEqual(bytesAt(m, 0x41, 15), pz.slice(0x41, 0x50), "0041h-004Fh as before the session");
});

/**
 * A program that sets SYS_MODE (089Dh) to EXPAND, to the overlay on, and to
 * every bank bit, each followed by a second GO: GO writes PROTECT and CAPS
 * from it, but never EXPAND, the bank or the overlay, so the second program
 * starts and returns with the latch and LATCHV equal, B still SYS_MODE.
 */
async function sysModeAtGo(svc) {
  // LD A,(4010h); LD (089Dh),A; RET, with the value at 4010h.
  const prog = new Uint8Array(0x80);
  prog.set([0x3a, 0x10, 0x40, 0x32, 0x9d, 0x08, 0xc9]);
  const { m } = await inSession({ "SM.BIN": prog }, { svc });
  assert.ok(ok(line(m, "LOAD SM.BIN")));
  for (const mode of [0x05, 0x00, 0x79]) {
    const what = `SYS_MODE ${hex2(mode)}h`;
    m.write(0x4010, mode);
    assert.ok(ok(line(m, "GO")), `${what}: the first GO comes back`);
    assert.equal(m.read(0x089d), mode, `${what}: set by the program`);
    m.mark = m.output.length;
    m.type("GO\r");
    m.runUntil(() => m.pc === 0x4000, 5_000_000, `${what}: the second GO reaches 4000h`);
    assert.equal(m.cpu.cpu.b, mode, `${what}: B is SYS_MODE`);
    assert.equal(m.sysCtrl & 0x7d, 0x01, `${what}: the overlay off, EXPAND 0 and bank 0 at 4000h`);
    assert.equal(m.read(0x40), m.sysCtrl, `${what}: LATCHV equals the latch at 4000h`);
    m.runUntil(() => m.waitingForInput() && MON3.test(m.text(m.mark)), 5_000_000, `${what}: MON3> after the second GO`);
    assert.equal(m.sysCtrl, m.read(0x40), `${what}: the latch equals LATCHV at MON3>`);
    assert.equal(m.sysCtrl & 0x7d, 0x01, `${what}: and holds no EXPAND, bank or overlay`);
  }
  leave(m, { mon3: true });
}
test("KG62 sys_mode at go", () => sysModeAtGo());

test("KG62 stack", async () => {
  // PUSH HL n times, POP them, RET: 63 words fill 0800h-087Dh under GO's
  // return word, and 80 run on into 07xxh.
  const pushes = (n) => bin(0x06, n, 0xe5, 0x10, 0xfd, 0x06, n, 0xe1, 0x10, 0xfd, 0xc9);
  const { m } = await inSession({ "S63.BIN": pushes(63), "S80.BIN": pushes(80) });
  const p = pageOf(m);
  const svc = await mon3Build();
  // The service's code, constants and its saved page zero: all but the sum
  // GO takes, its line buffer, FCB and stack, which the monitor itself
  // uses between commands.
  const kept = () => [...bytesAt(m, p << 8, svc.symbols.SUMEND)];
  for (const [file, low] of [["S63.BIN", 0x800], ["S80.BIN", 0x7de]]) {
    assert.ok(ok(line(m, `LOAD ${file}`)));
    const svcBefore = kept();
    m.mark = m.output.length;
    m.type("GO\r");
    let sp = 0xffff;
    m.runUntil(() => {
      if (m.pc >= 0x4000 && m.pc < 0x4010) sp = Math.min(sp, m.cpu.cpu.sp & 0xffff);
      return m.waitingForInput() && MON3.test(m.text(m.mark));
    }, 50_000_000, "MON3>");
    assert.equal(sp, low, `${file}: the program's deepest SP`);
    const now = kept();
    assert.deepEqual(now.flatMap((v, i) => (v === svcBefore[i] ? [] : [i])), [], `${file}: the service byte-equal, by offset`);
  }
  assert.equal(String.fromCharCode(...bytesAt(m, 0x800, 7)) === "MON3.1G", false, "ROMSIG overwritten by the program");
  leave(m, { mon3: true });
});

/** Drive A's allocation vector in M: { at, bytes } (the DPH's word at 14, DSM / 8 + 1 bytes). */
function vectorA(m) {
  const dph = m.sym("DPHTAB");
  const at = word(m, dph + 14);
  const dsm = word(m, word(m, dph + 10) + 5);
  return { at, bytes: bytesAt(m, at, (dsm >> 3) + 1) };
}

/** A program that exchanges a used and a free byte of A's vector, then returns by RET or, with JP0, ends the session by JP 0000h. */
async function vectorExchange(svc, jp0 = false) {
  const data = { "DATA1.DAT": pattern(128, 3), "DATA2.DAT": pattern(64, 4) };
  const tail = jp0 ? [0xc3, 0x00, 0x00] : [0xc9];
  const exch = bin(0x3a, 0, 0, 0x47, 0x3a, 0, 0, 0x32, 0, 0, 0x78, 0x32, 0, 0, ...tail); // A=(x); B=A; A=(y); (x)=A; (y)=B
  const { m } = await inSession({ ...data, "EXCH.BIN": exch, "PUT.COM": PUT_COM }, { svc });
  assert.ok(ok(line(m, "LOAD EXCH.BIN")));
  const v = vectorA(m);
  const free = v.bytes.findIndex((b) => b !== 0xff); // the byte holding the first free block
  assert.ok(free >= 2, "a fully used byte below the first free block");
  const x = v.at + 1;
  const y = v.at + free + 2;
  assert.deepEqual([m.read(x), m.read(y)], [0xff, 0x00]);
  for (const [o, a] of [[1, x], [5, y], [8, x], [12, y]]) [m.write(0x4000 + o, a & 0xff), m.write(0x4001 + o, a >> 8)];
  const sum = v.bytes.reduce((a, b) => a + b, 0);
  if (jp0) {
    let swapped = false;
    m.mark = m.output.length;
    m.type("GO\r");
    m.runUntil(() => {
      if (m.pc === 0x400e) swapped = m.read(x) === 0x00 && m.read(y) === 0xff && vectorA(m).bytes.reduce((a, b) => a + b, 0) === sum;
      return m.pc === 0x400e;
    }, 50_000_000, "the program's JP 0000h");
    assert.ok(swapped, "the program exchanged the two bytes, the vector's sum unchanged");
    assert.match(toPrompt(m), /A(:\S*)?>$/, "JP 0000h ends the session");
    assert.equal(warmTarget(m), m.sym("WBOOTR"), "the hook is out");
  } else {
    assert.ok(ok(line(m, "GO")));
    assert.deepEqual([m.read(x), m.read(y)], [0x00, 0xff], "the program exchanged the two bytes");
    assert.equal(vectorA(m).bytes.reduce((a, b) => a + b, 0), sum, "the vector's sum unchanged");
    assert.ok(!line(m, "EXIT").mon3, "EXIT"); // its own BDOS 37, not the hook's
  }
  // Three new files of 16 records, each filled with its own byte.
  const saved = {};
  for (const [n, fill] of [["N1.COM", 5], ["N2.COM", 6], ["N3.COM", 7]]) {
    assert.doesNotMatch(m.command(`PUT 8 ${n} ${fill}`), /\?|NO SPACE/);
    saved[n] = putBytes(8, fill);
  }
  const a = volume(m.sdImage, "A");
  assert.deepEqual(a.verify(), [], "the card's directory holds no cross-link");
  for (const [n, bytes] of Object.entries({ ...data, ...saved })) assert.deepEqual([...a.read(n)], [...bytes], `${n} intact`);
}
test("KG62 vector exchange", () => vectorExchange());
test("KG62 vector exchange, then JP 0000h", () => vectorExchange(undefined, true));

/** A program at 4000h that opens B:NAME, writes its record 0 in place from 4100h, closes it if CLOSE, and returns. */
function writer(name, close) {
  const call = (fn, de) => [0x11, de & 0xff, de >> 8, 0x0e, fn, 0xcd, 0x05, 0x00];
  const code = [...call(15, 0x4080), ...call(26, 0x4100), ...call(21, 0x4080), ...(close ? call(16, 0x4080) : []), 0xc9];
  const p = new Uint8Array(0x180);
  p.set(code);
  const [base, type] = name.split(".");
  p.set([2, ...Buffer.from(base.padEnd(8) + type.padEnd(3), "latin1")], 0x80);
  for (let i = 0; i < 128; i += 1) p[0x100 + i] = 0xa0 + (i & 15);
  return p;
}

async function hangAndReset(svc) {
  svc ??= await mon3Build();
  const { createContainer } = await import("../tools/lib/container.mjs");
  const image = createContainer([{ geometry: "G1M", label: "SYSTEM", mount: "A" }, { geometry: "G8M", label: "WORK", mount: "B" }]);
  const a = volume(image, "A");
  for (const [n, b] of Object.entries({ "MON3.SVC": svc.file, "WC.BIN": writer("F.DAT", true), "WU.BIN": writer("G.DAT", false), "LOOP.BIN": bin(0x18, 0xfe) })) a.write(n, b);
  volume(image, "B").write("F.DAT", new Uint8Array(512).fill(0x11));
  volume(image, "B").write("G.DAT", new Uint8Array(512).fill(0x22));
  const m = machine(image);
  const written = writer("X.X", false).subarray(0x100);
  const onCard = (n) => [...volume(image, "B").read(n).subarray(0, 128)];
  assert.ok(line(m, "MON3.SVC").mon3);
  for (const f of ["WC.BIN", "WU.BIN"]) {
    assert.ok(ok(line(m, `LOAD ${f}`)));
    assert.ok(ok(line(m, "GO")));
  }
  assert.deepEqual(onCard("F.DAT"), [...written], "the closed file is on the card at its close");
  assert.ok(ok(line(m, "LOAD LOOP.BIN")));
  // GO is typed, and every key read writes every changed line.
  assert.deepEqual(onCard("G.DAT"), [...written], "the unclosed write, on the card when GO runs");
  m.type("GO\r");
  runFor(m, 5_000_000);
  assert.equal(m.pc, 0x4000, "the program loops");
  assert.deepEqual(onCard("F.DAT"), [...written], "the closed file, while the program hangs");
  assert.deepEqual(onCard("G.DAT"), [...written], "the unclosed write, while the program hangs");
  m.reset();
  m.expect(/A(:\S*)?>$/, { from: m.output.length, maxCycles: 400_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after the reset");
  assert.deepEqual(onCard("F.DAT"), [...written], "and after the reset");
  assert.deepEqual(onCard("G.DAT"), [...written]);
  assert.deepEqual(volume(image, "B").verify(), []);
}
test("KG62 hang and reset", () => hangAndReset());

async function expandInView(svc) {
  // EXPAND on through port FFh, then RST 10h call 33 (timeDelay), and RET.
  const prog = bin(0x3a, 0x40, 0x00, 0xf6, 0x04, 0xd3, 0xff, 0x21, 0x0a, 0x00, 0x0e, 0x21, 0xd7, 0xc9);
  const { m } = await inSession({ "XV.BIN": prog }, { svc });
  const fetches = [];
  const step = m.step.bind(m);
  m.step = () => {
    if (m.sysCtrl & 0x04 && m.pc >= 0x8000 && m.pc < 0xc000 && fetches.length < 8) fetches.push(m.pc.toString(16));
    return step();
  };
  assert.ok(ok(line(m, "LOAD XV.BIN")));
  let expanded = false;
  m.mark = m.output.length;
  m.type("GO\r");
  let back = true;
  try {
    m.runUntil(() => {
      expanded ||= m.pc === 0x4007 && (m.sysCtrl & 0x04) !== 0;
      return m.waitingForInput() && MON3.test(m.text(m.mark));
    }, 50_000_000, "MON3>");
  } catch {
    back = false;
  }
  assert.ok(expanded, "the program set EXPAND");
  assert.deepEqual(fetches, [], "no fetch from 8000h-BFFFh while the latch holds EXPAND");
  assert.ok(back, "back at MON3>");
  leave(m, { mon3: true });
}
test("KG62 expand in view", () => expandInView());

// Service mutants of LOAD, GO and the return.

test("KG62 mutant: without BDOS 37 at the program's return and at EXIT, a new file takes a used block", async () => {
  const svc = await mon3Variant([
    ["  call forms     ; page zero again\n  call resetDrv  ; and the vectors\n", "  call forms     ; page zero again\n"],
    ["  im 1\n  call resetDrv  ; the drives reset\n", "  im 1\n"],
  ]);
  await assert.rejects(vectorExchange(svc), /intact|cross-link/);
});

test("KG62 mutant: forms that jump straight to the handler fetch from 8000h-BFFFh under EXPAND", async () => {
  const svc = await mon3Variant([["  ld a,$C3       ; JP 0041h\n  ld (de),a\n  inc de\n  ld a,LOW(STUB)\n", "  ld a,$E9\n  ld (de),a\n  inc de\n  xor a\n"]]);
  const n = EXPAND1_WRITES.length;
  await assert.rejects(expandInView(svc), /no fetch from 8000h-BFFFh/);
  // What the mutant ran in EXPAND 1 wrote there too: the fetch is its failure.
  EXPAND1_WRITES.splice(n);
});

test("KG62 mutant: GO writing SYS_MODE to the latch unmasked leaves EXPAND on for the next program", async () => {
  const svc = await mon3Variant([["  and GO_KEEP    ; no EXPAND or bank\n  or OVL_OFF     ; and the overlay off\n", ""]]);
  const n = EXPAND1_WRITES.length;
  await assert.rejects(sysModeAtGo(svc), /SYS_MODE 05h: /);
  // What the mutant ran in EXPAND 1 wrote there too: the latch is its failure.
  EXPAND1_WRITES.splice(n);
});

test("KG62 mutant: GO clearing only EXPAND from SYS_MODE lets the overlay over page zero", async () => {
  const svc = await mon3Variant([["  and GO_KEEP    ; no EXPAND or bank\n  or OVL_OFF     ; and the overlay off\n", "  and $FB\n"]]);
  const n = EXPAND1_WRITES.length;
  await assert.rejects(sysModeAtGo(svc), /SYS_MODE 00h: /);
  EXPAND1_WRITES.splice(n);
});

test("KG62 mutant: a hook without BDOS 37 has a new file take a used block after JP 0000h", async () => {
  const svc = await mon3Variant([["  call resetDrv  ; vectors rebuilt\n", ""]]);
  await assert.rejects(vectorExchange(svc, true), /intact|cross-link/);
});

// Equivalent while the card takes writes: MON3.SVC reads its line by BDOS
// 10, so the key reads before GO write every changed line, and GO's BDOS 48
// finds nothing left. On a card that refuses writes its answer is what
// refuses GO: the case after this one.
test("KG62 equivalent mutant: without GO's BDOS 48 the unclosed write is on the card, since MON3's line read writes every line", async () => {
  const svc = await mon3Variant([["  push hl\n  ld c,48        ; flush\n  call Bdos\n  or a           ; a write failed?\n  jp nz,bad      ; then no program\n", "  push hl\n"]]);
  await hangAndReset(svc);
});

/** WR.COM: write the 128 bytes at 0180h as record 0 of the file named on its line, and return without closing it. */
function pendingWriter() {
  const call = (fn, de) => [0x11, de & 0xff, de >> 8, 0x0e, fn, 0xcd, 0x05, 0x00];
  const p = new Uint8Array(0x100);
  p.set([...call(26, 0x0180), ...call(15, 0x005c), ...call(21, 0x005c), 0xc9]);
  for (let i = 0; i < 128; i += 1) p[0x80 + i] = 0xa0 + (i & 15);
  return p;
}

// A write is left pending by a card that refuses it. GO's flush fails, so GO
// starts nothing and the block stays queued; when the card takes writes the
// block is written once, and GO then runs the load it was refused.
async function goWithWritePending(svc) {
  svc ??= await mon3Build();
  const program = pendingWriter(), data = [...program.subarray(0x80)], old = new Array(128).fill(0x11);
  const image = card({ "MON3.SVC": svc.file, "RET.BIN": bin(0xc9), "WR.COM": program, "DATA.BIN": Uint8Array.from(old) });
  const m = machine(image);
  const onCard = () => [...volume(image, "A").read("DATA.BIN").subarray(0, 128)];
  const sd = m.sd, commit = sd.commitWrite.bind(sd);
  let refuse = true, accepted = 0, entered = 0;
  sd.commitWrite = () => {
    if (!refuse) { accepted += 1; return commit(); }
    sd.writeState = null; sd.pendingResponse = [0x0d, 0xff]; sd.delayBytes = 1;
  };
  const step = m.step.bind(m);
  m.step = () => { if (m.pc === 0x4000) entered += 1; return step(); };
  const queued = () => cacheState(m).entries.map((e) => ({ block: e.block, bytes: [...e.payload] }));

  assert.match(line(m, "WR DATA.BIN").out, /Write pending/, "the write is refused and stays pending");
  const pending = queued();
  assert.equal(pending.length, 1, "one block queued");
  assert.ok([0, 128, 256, 384].some((at) => data.every((b, i) => pending[0].bytes[at + i] === b)), "it holds the program's record");
  assert.ok(line(m, "MON3.SVC").mon3);
  assert.ok(ok(line(m, "LOAD RET.BIN")));
  assert.equal(runnable(m, svc), 1, "the load is runnable");

  const go = line(m, "GO");
  assert.equal(entered, 0, "GO starts no program while the write is pending");
  assert.ok(refused(go), `GO is refused: ${JSON.stringify(go.out)}`);
  assert.deepEqual(queued(), pending, "the same block is still queued");
  assert.equal(accepted, 0, "nothing written");
  assert.deepEqual(onCard(), old, "the card as it was");
  assert.equal(runnable(m, svc), 1, "the load stays runnable");

  refuse = false;
  assert.match(line(m, "").out, /Cache clear/, "the card takes the write at the next key wait");
  assert.equal(accepted, 1, "written once");
  assert.deepEqual(queued(), [], "nothing queued");
  assert.deepEqual(onCard(), data, "the record is on the card");
  assert.ok(ok(line(m, "GO")), "GO runs the load");
  assert.equal(entered, 1, "the program entered once");
  assert.equal(accepted, 1, "and nothing more written");
  leave(m, { mon3: true });
}
test("GO is refused while a write is pending and runs once the card has taken it", () => goWithWritePending());

test("mutant: GO ignoring the flush's answer starts the program with the write still queued", async () => {
  const svc = await mon3Variant([["  or a           ; a write failed?\n  jp nz,bad      ; then no program\n", ""]]);
  await assert.rejects(goWithWritePending(svc), /GO starts no program while the write is pending/);
});

test("KG62 mutant: without the 0800h-08FFh test a load into MON-3's stack is taken", async () => {
  const svc = await mon3Variant([
    [".stack:\n  ld a,d\n  cp $08\n  jr z,.outside  ; starts in 08xxh\n  ret nc         ; starts above it\n  ld a,h\n  cp $08\n  ccf\n  ret nc         ; ends below it\n  jr nz,.outside    ; runs through it\n  ld a,l\n  cp 1\n  ccf            ; ends inside it\n  ret\n", ".stack:\n  or a\n  ret\n"],
  ]);
  await assert.rejects(refusedLoads(svc), /LOAD THREE\.BIN 700: \?/);
});

// MON3.SVC's size, its life over warm boot, reset and UNLOAD, and
// Tecos with it installed and no session.

test("KG63 size and tpa", async () => {
  const C = MON3_CEILING;
  const svc = await mon3Build();
  assert.ok(svc.image <= C.bytes, `the header and image, ${svc.image} bytes, within ${C.bytes.toLocaleString("en")}`);
  assert.deepEqual([...svc.file.subarray(12, 15)], [0, 0, 0], "stack use declared: BDOS 0, BIOS 0, CCP 0");
  await cardMon3(svc);
  const m = boot({ "MON3.SVC": svc.file });
  installMon3(m);
  const [line_] = services(m);
  const pages = Number(line_.split(" ")[1]);
  assert.deepEqual(services(m), [`MON3 ${pages}`], "one service");
  assert.ok(pages <= C.pages, `${pages} pages, at most ${C.pages}`);
  assert.ok(word(m, 6) >= C.top, `(0006h) ${word(m, 6).toString(16)}h, at least ${C.top.toString(16)}h on the starter card`);
  assert.ok(word(m, 6) - 0x100 >= C.tpa, `TPA ${word(m, 6) - 0x100}, at least ${C.tpa}`);
  console.log(`MON3.SVC: file ${svc.file.length} bytes, header and image ${svc.image}, ${pages} pages, TPA ${word(m, 6) - 0x100}`);
  // The fail input: buffers added to the ceiling and one byte more.
  const big = await mon3Variant([["  DS 80\nStackTop:\n", `  DS 80+${C.bytes + 1 - svc.image}\nStackTop:\n`]]);
  assert.equal(big.image, C.bytes + 1, "the larger build is one byte over the ceiling");
  const b = boot({ "MON3.SVC": big.file });
  installMon3(b);
  assert.deepEqual(services(b), [`MON3 ${C.pages + 1}`], "and takes a page more than the ceiling");
});

test("KG63 warm boot and reset", async () => {
  const m = await installed();
  m.mark = m.output.length;
  m.type("\x03");
  m.expect(/\r\nA(:\S*)?>$/);
  m.command("X");
  assert.deepEqual(services(m), [FIG.line], "warm boot keeps it");
  assert.ok(line(m, "MON3.SVC").mon3, "and it enters");
  leave(m, { mon3: true });
  m.reset();
  m.expect(/A(:\S*)?>$/, { from: m.output.length, maxCycles: 400_000_000 });
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
  assert.deepEqual(services(m), [], "a reset removes it");
  assert.equal(word(m, 6), 0xb8f5, "B8F5h (B87Eh before the ROM's LCD console, ABI 6.6; B8F0h before the ROM's GLCD console's state, ABI 6.5)");
});

async function unloads(svc) {
  svc ??= await mon3Build();
  for (const how of ["EXIT", "XP.BIN"]) {
    const m = await installed(svc.file);
    assert.ok(line(m, "MON3.SVC").mon3);
    exitBy(m, how);
    m.command("UNLOAD");
    assert.deepEqual(services(m), [], `after ${how}: UNLOAD takes the pages`);
    assert.equal(word(m, 6), 0xb8f5, `after ${how}: (0006h) back at B8F5h`);
    assert.equal(warmTarget(m), m.sym("WBOOTR"), `after ${how}: the hook is out`);
    assert.match(line(m, "X", { maxCycles: 100_000_000 }).out, /A(:\S*)?>$/, `after ${how}: a .COM exits to the prompt`);
  }
}
test("KG63 unload", () => unloads());

test("KG63 mutant: a REMOVE that leaves the hook has UNLOAD leave the target in freed pages", async () => {
  const svc = await mon3Variant([["  res 0,(hl)     ; not ready first\n  jp unhook\n", "  res 0,(hl)     ; not ready first\n  ret\n"]]);
  await assert.rejects(unloads(svc), /XP\.BIN: the hook is out/);
});

// The existing tests' bodies, run unchanged in a child process whose every
// machine installs MON3.SVC from its card's startup file first
// (test/lib/machine.mjs).
const INACTIVE = {
  "test/system.test.mjs": ["BDOS file functions pass the probe", "warm boot clears RST 1 to 6 whatever they hold, a jump into ROM too, and a stale RST returns"],
  "test/tas.test.mjs": ["TAS assembles a program on Tecos and the program runs"],
  "test/svc.test.mjs": ["a jump into a service is kept over warm boot, and RST 38h reaches a kept 0038h"],
  "test/times.test.mjs": ["with VDP.SVC loaded and a JP held in RST 1, BAZC takes RST 1 while it compiles and gives the JP back before it exits, TIMES runs, and the VDP is still the console"],
  "test/ted-baza.test.mjs": [
    "TED on TIMES.BAS: F9 builds with BAZC and comes back clean, F5 runs TIMES.BAS under BAZ, and a syntax error brings TED back on its line, under SHELL.SVC",
    "TED on TIMES.BAS: F9 builds with BAZC and comes back clean, F5 runs TIMES.BAS under BAZ, and a syntax error brings TED back on its line, under the transient A:SHELL.COM",
    "a project on B: builds with A:'s BAZC, which finds BAZC.RTL on its load drive",
  ],
};

test("KG63 inactive", { timeout: 3_600_000 }, async () => {
  const dir = resolve(ROOT, "build/ks53");
  mkdirSync(dir, { recursive: true });
  const svcPath = resolve(dir, "MON3.SVC");
  const log = resolve(dir, "inactive.log");
  // Installed only: with bit 1 clear the startup line installs it and enters nothing.
  writeFileSync(svcPath, (await mon3Variant([["ExState: DB 2", "ExState: DB 0"]])).file);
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
  for (const e of entries) assert.ok(e.entry <= FIG.top, `${e.file}: MON3.SVC installed, (0006h) ${e.entry.toString(16)}h`);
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
  // The map describes the card's standalone MON3.SVC, which takes RST 10h
  // (e81d174); the compatibility notes keep the session's 0041h-004Fh.
  assert.match(doc("memory-map.md"), /The standalone `MON3\.SVC` installs `RST 10h` on client activation\. Warm boot restores that slot to its default\./);
  assert.match(doc("compatibility.md"), /A `MON3\.SVC` session holds `0041h` to `004Fh`/);
  assert.match(doc("compatibility.md"), /entered with HL 0100h, DE 0000h and A FFh from a startup line/);
  // docs/mon3.md's figures.
  const mon3 = doc("mon3.md");
  const svc = await mon3Build();
  // The figures as the build gives them.
  const fig = figures(svc);
  const h4 = (v) => `${v.toString(16).toUpperCase().padStart(4, "0")}h`;
  // The paragraph's figures are the starter card's standalone MON3.SVC's
  // (dist/MON3.SVC): its pages from its header's image and extra words.
  const cardSvc = readFileSync(resolve(ROOT, "dist/MON3.SVC"));
  const cardPages = Math.ceil(((cardSvc[6] | (cardSvc[7] << 8)) + (cardSvc[8] | (cardSvc[9] << 8))) / 256);
  assert.ok(mon3.includes(`it takes **${cardPages} pages**, ${cardSvc.length.toLocaleString("en")} bytes as a file`), "the size");
  const tpa = (top) => (top - 0x100).toLocaleString("en");
  // The starter card's four drive vectors take the bare ROM's word to B935h
  // (B8BEh before the ROM's LCD console, B733h before the drives field):
  // MON3.SVC's pages go below page B9h.
  const bare = (0xb9 - cardPages) << 8;
  // The starter card's transient SHELL.COM keeps no page:
  // MON3.SVC's pages go below the stub's, and VDP.SVC's three or GLCD.SVC's
  // four lower still.
  assert.ok(mon3.includes(`word at \`0006h\` to \`B935h\`, so \`MON3.SVC\` takes it to \`${h4(bare)}\` and the TPA from 47,157 bytes to **${tpa(bare)}**`), "(0006h) and the TPA under the transient shell");
  assert.ok(mon3.includes(`it is \`${h4(bare - 0x300)}\`, a TPA of **${tpa(bare - 0x300)}**`), "and with VDP.SVC too");
  assert.ok(mon3.includes(`\`${h4(bare - 0x400)}\`, **${tpa(bare - 0x400)}**`), "or with GLCD.SVC");
  // With the resident shell: (0006h) is B400h with SHELL.SVC alone on a
  // starter card that holds it, its five pages, as shell2.test measures it.
  const shellTop = 0xb400;
  const withMon3 = shellTop - cardPages * 0x100;
  assert.ok(mon3.includes(`from \`${h4(shellTop)}\` to \`${h4(withMon3)}\` and the TPA from ${tpa(shellTop)} bytes to ${tpa(withMon3)}`), "(0006h) and the TPA with the resident shell");
  assert.ok(mon3.includes(`it is \`${h4(withMon3 - 0x300)}\`, ${tpa(withMon3 - 0x300)}, or \`${h4(withMon3 - 0x400)}\`, ${tpa(withMon3 - 0x400)}`), "and with VDP.SVC or GLCD.SVC too");
  const src = mon3Text();
  const equ = (n) => Number(new RegExp(`^${n} EQU \\$([0-9A-F]+)`, "m").exec(src)[1].replace(/^/, "0x"));
  assert.ok(mon3.includes(`| SP | ${h4(equ("MON3_SP") - 2)}, holding the return address ${h4(equ("GO_RET"))} |`), "GO's SP and return");
  for (const [n, name] of [["USER_INT", "USER_INT"], ["USER_NMI", "USER_NMI"], ["SYS_MODE", "SYS_MODE"], ["PROTMODE", "PROT_MODE"]])
    assert.ok(mon3.includes(`\`${name}\` (${h4(equ(n))})`), `mon3.md: ${name} at ${h4(equ(n))}`);
  // The calls the doc lists as built are those the service's table does not send to the error display.
  // Names are in any case (MD-16), so the table and its words are read without it.
  const table = src.slice(src.search(/\nAPITABLE:/i)).split("\n\n")[0];
  const words = [...table.matchAll(/^\s+DW (.*)$/gm)].flatMap((x) => x[1].replace(/;.*$/, "").split(",").map((w) => w.trim().toUpperCase()));
  assert.equal(words.length, 63, "MON-3's 63 calls");
  // RTCAPI answers every function with carry, as MON-3 a missing one. The
  // translated calls run on Tecos's resources: the session and the latch.
  const TRANSLATED = { 2: "PREINIT", 41: "SETCAPS", 43: "SETPROT", 48: "FLIPCAPS" };
  for (const [n, w] of Object.entries(TRANSLATED)) assert.equal(words[n], w, `call ${n} is ${w} in the table`);
  const built = words.flatMap((w, i) => ((w === "DISPERR" && i !== 11) || w === "RTCAPI" ? [] : [i]));
  const listedIn = (head) => [...mon3.slice(mon3.indexOf(head)).split(". ")[0].matchAll(/(\d+) `/g)].map((x) => Number(x[1]));
  assert.deepEqual(listedIn("calls implemented, 42 of them:"), built.filter((i) => !(i in TRANSLATED)), "the implemented calls");
  assert.deepEqual(listedIn("Translated, on Tecos's resources, 4 of them:"), Object.keys(TRANSLATED).map(Number), "the translated calls");
  assert.match(mon3, /accepted disk hazard\.\*\* A MON-3 program that writes from the bare BDOS entry through BFFFh \(`B935h` on the starter, `B8F5h` on the two-volume reference card\)/);
  // The refused calls the doc lists are those the table sends to the error display, and RTCAPI.
  const refusedCalls = words.flatMap((w, i) => ((w === "DISPERR" && i !== 11) || w === "RTCAPI" ? [i] : []));
  const notBuilt = mon3.slice(mon3.indexOf("Not built, and refused:")).split(". Each")[0];
  assert.deepEqual([...notBuilt.matchAll(/(\d+) `/g)].map((x) => Number(x[1])).sort((a, b) => a - b), refusedCalls, "the refused calls");
  for (const n of ["DISFROM", "C_FILENO", "0600h–07FFh", "Z and C set, as a key press gives", "Tables damaged: EXIT and reset"]) assert.ok(mon3.includes(n), `mon3.md: ${n}`);
  assert.match(mon3, /Not built:\*\* `RST 18h`'s calls 21 to 33/);
  // The graphics calls the doc lists as built are those of the service's
  // RST 18h table, and the refused ones the rest of MON-3's 34.
  const gtable = src.slice(src.indexOf("\nGfxTable:")).split("\n\n")[0];
  const gwords = [...gtable.matchAll(/^\s+DW (\S+)/gm)].map((x) => x[1]);
  assert.equal(gwords.length, 21, "RST 18h's table: 21 calls");
  const gbuilt = gwords.flatMap((w, i) => (w === "DISPERR" ? [] : [i]));
  assert.deepEqual(listedIn("Graphics calls implemented, 21 of them:"), gbuilt, "the graphics calls implemented");
  const gref = mon3.slice(mon3.indexOf("Deferred, and refused: 21")).split(". They")[0];
  assert.deepEqual([...gref.matchAll(/(\d+) `/g)].map((x) => Number(x[1])), Array.from({ length: 13 }, (_, i) => 21 + i), "the graphics calls refused");
  assert.match(src, /^  cp 21          ; calls 0 to 20$/m, "RST 18h refuses 21 and above");
  // The GLCD console: GLCD.SVC's console's bytes (the ROM's until KD-488), when CON: is UC1:.
  const glcmod = /^GLCMOD: DB (.*)$/m.exec(readFileSync(resolve(ROOT, "services/glcd.asm"), "utf8"))[1];
  assert.equal(/^GLCDMODE: DB (.*)$/im.exec(src)[1], glcmod, "the restore's bytes are GLCMOD's");
  assert.ok(mon3.includes(`mode bytes, ${glcmod.split(",").map((b) => `${b.slice(1)}h`).join(", ").replace(/, (\S+)$/, " and $1")}, the same as its \`GLCMOD\``), "mon3.md names GLCMOD's bytes");
  for (const s of ["when CON: is `UC1:` (IOBYTE AND 3 is 3)", "whatever driver holds it", "It reads no status", "On any other console the panel stays", "`CLRBUF` (0E0Ch) zero is the session's choice"]) assert.ok(mon3.includes(s), `mon3.md: ${s}`);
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
