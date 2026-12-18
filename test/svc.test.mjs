// Services and the registry: SVCDEMO and its variants, loaded as the
// shell will load them, through the ROM file loader. Each
// failure compares the whole state before and after, by name: page zero,
// every resident page and the workspace, less the buffers listed in ranges().
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { relative, resolve } from "node:path";
import { checkInterfaces, DHLEN, encoders, makeSvc, onDisk } from "../tools/lib/svc.mjs";
import { Machine } from "./lib/machine.mjs";
import { ABI, ROOT, TEST_CLOCK, boot, fcbType, romFor, standardCard, volume, withShell } from "./lib/fixtures.mjs";
import { finishBarePrompt, publicContext, recoveryInput } from "./lib/public-caller.mjs";
import { finishBareVideoPrompt } from "./lib/video-public-caller.mjs";

const STUB = 0x0060; // JR $, where a call comes back
const VARIANTS = ["V_FAIL", "V_PROBE", "V_LOAD", "V_UNL", "V_GLVEC", "V_HOOK", "V_HOOKFL", "V_VEC", "V_VECX", "V_VECFL", "V_CHI", "V_CHR", "V_CHN", "V_WB", "V_REMWB", "V_STK", "V_DEP", "V_WILD", "V_LINK", "V_CYCLE", "V_TABLE", "V_NONE", "V_REFUSE", "V_LATE", "V_END", "V_CHAIN", "V_REMWIN", "V_LONG", "V_TWO", "V_HANG"];
const made = new Map();

/** SVCDEMO with OVER set; opt as makeSvc's. */
async function svc(over = {}, opt = {}) {
  const key = JSON.stringify([over, opt]);
  if (!made.has(key)) {
    const defs = { ...Object.fromEntries(VARIANTS.map((v) => [v, 0])), VECAT: 8, FLAGS: 1, XTRA: 0, STKB: 0, STKI: 0, STKC: 0, DEPTH: 0, HOOKAT: 10, CHAINB: 1, HDRNAME: '"DEMO    "', RECNAME: '"DEMO    "', RECVER: 2, ...over };
    made.set(key, await makeSvc(resolve(ROOT, "test/programs/svcdemo.asm"), { defs, work: resolve(ROOT, "build/svc"), ...opt }));
  }
  return made.get(key);
}
const client = (over = {}) => svc({ V_DEP: 1, HDRNAME: '"CLIENT  "', RECNAME: '"CLIENT  "', ...over }, { deps: [{ name: "DEMO", version: 2 }] });

/** Complete only an explicitly owned bare input, outside operation snapshots. */
function completeInput(m) {
  assert.ok(m.classicBankIn, "observe the original classic outcome before settling or completing input");
  const word = at => m.read(at) | (m.read(at + 1) << 8);
  const before = {
    pc: m.pc, sp: m.cpu.cpu.sp, cycles: m.cycles, output: m.output.length,
    text: m.text(m.mark), cardSHA256: createHash("sha256").update(m.sdImage).digest("hex"),
    depth: m.read(m.sym("HKDEP")), busy: m.read(m.sym("HKBUSY")),
    queue: Array.from({ length: m.read(m.sym("HKCNT")) }, (_, i) => m.read(m.sym("HKQ") + i)),
    entry: word(6), ceiling: word(m.sym("PZTOP")), registry: word(m.sym("REGHEAD")),
    head: m.read(m.sym("SVCHEAD")), generation: m.read(m.sym("SVCGEN")), serviceBusy: m.read(m.sym("SVCBSY")),
  };
  m.runUntil(() => m.ready() || recoveryInput(m), 400_000_000, "ordinary or recovery input before a separate completion");
  assert.equal(recoveryInput(m), false, "bootstrap recovery is an outcome, not permission to retry it");
  const settled = { pc: m.pc, sp: m.cpu.cpu.sp, cycles: m.cycles, output: m.text(before.output) };
  const completion = m.videoConsole() ? finishBareVideoPrompt(m) : finishBarePrompt(m);
  return { before, settled, completion };
}

/** Direct-loader benches return their initial input before any staging. */
function bench(m, { direct = false } = {}) {
  const completions = direct ? [completeInput(m)] : [];
  m.write(STUB, 0x18);
  m.write(STUB + 1, 0xfe);
  const c = m.cpu.cpu;
  const top = m.sym("CSTKTOP");
  const word = (a) => m.read(a) | (m.read(a + 1) << 8);
  const poke = (a, v) => {
    m.write(a, v & 0xff);
    m.write(a + 1, v >> 8);
  };
  const put = (at, bytes) => bytes.forEach((b, i) => m.write(at + i, b));
  const directContext = () => {
    publicContext(m);
    assert.ok(m.pc === STUB || m.pc === m.sym("MLGOT"), "a direct caller is parked at a real normal return");
  };
  // A call as the CCP makes it, from the top of its stack. It ends at the
  // return, or at warm boot's entry to the CCP.
  const call = (addr, regs = {}) => {
    directContext();
    Object.assign(c, regs);
    poke(top - 2, STUB);
    c.sp = top - 2;
    c.pc = addr;
    m.runUntil(() => m.pc === STUB || m.pc === m.sym("CCPENT"), 60_000_000, `return from ${addr.toString(16)}`);
    if (m.pc === STUB) publicContext(m);
    return { sp: c.sp, back: m.pc === STUB, carry: c.flags.C, a: c.a, hl: (c.h << 8) | c.l };
  };
  const entry = () => assert.ok(word(6) === word(m.sym("STUBAD")) || (word(6) & 0xff) === 0, "(0006h) is the stub or a page's start");
  // Supply records at CALL 5 so registry probes still compare the
  // entire workspace without unrelated directory and cache writes.
  // direct-service-z80.test.mjs covers the same loader on real cards.
  const load = (file) => {
    directContext();
    const step = m.step;
    let dma, pos = 0, closed = false;
    m.step = function () {
      if (closed || m.pc !== 5) return step.call(this);
      c.a = 0;
      switch (c.c) {
        case 15: break;
        case 26: dma = c.d * 256 + c.e; break;
        case 20:
          if (pos >= file.length) c.a = 1;
          else {
            for (let i = 0; i < 128; i++) m.write(dma + i, file[pos + i] ?? 0x1a);
            pos += 128;
          }
          break;
        case 16: closed = true; break;
        default: assert.fail("unexpected loader function " + c.c);
      }
      c.pc = word(c.sp);
      c.sp += 2;
      return { cycles: 0 };
    };
    try {
      const r = { ...call(m.sym("SVCGO")), rc: m.read(m.sym("SVCRC")) };
      if (r.back) entry();
      return r;
    } finally {
      m.step = step;
    }
  };
  const unload = () => {
    const text = m.command("UNLOAD");
    entry();
    return text;
  };
  const inputOutcome = (mark) => {
    m.runUntil(() => recoveryInput(m) || (m.ready() && /\r\n\d*[A-P](:\S*)?>$/.test(m.text(mark))), 400_000_000, "normal or recovery CCP input");
    return { outcome: recoveryInput(m) ? "recovery" : "normal", text: m.text(mark), pc: m.pc, sp: c.sp, cycles: m.cycles };
  };
  const prompt = () => {
    directContext();
    const mark = m.output.length;
    m.mark = mark;
    c.sp = top;
    c.pc = m.sym("STARTED");
    m.expect(/\r\n[A-P](:\S*)?>$/, { maxCycles: 200_000_000 });
    return inputOutcome(mark);
  };
  const warmBoot = () => {
    m.mark = m.output.length;
    c.pc = 0;
    return inputOutcome(m.mark);
  };
  const continueWarm = () => {
    assert.equal(m.pc, m.sym("CCPENT"), "continue the actual nonlocal warm-boot path");
    m.mark = m.output.length;
    return inputOutcome(m.mark);
  };
  const find = (name, least = 1) => {
    directContext();
    put(0x300, [...Buffer.from(name.padEnd(8), "latin1")]);
    return call(m.sym("TEC_SVC"), { b: least, c: 13, d: 3, e: 0 });
  };
  const nth = (i) => call(m.sym("TEC_SVC"), { b: i, c: 14 });
  const head = () => m.read(m.sym("SVCHEAD")) << 8;
  const finishInput = () => {
    const receipt = completeInput(m);
    completions.push(receipt);
    return receipt;
  };
  return { m, word, poke, put, call, load, unload, prompt, warmBoot, continueWarm, find, nth, head, directContext, finishInput, completions };
}

async function machine(opts = {}) {
  return bench(boot(standardCard(), opts), { direct: true });
}

const snapshot = (m) => Uint8Array.from({ length: 0xc000 }, (_, i) => m.read(i));

function countedPromptOwner(t) {
  const { m } = t;
  assert.ok(m.classicBankIn && m.ready());
  assert.equal(m.read(m.sym("HKDEP")), 1);
  assert.equal(m.read(m.sym("HKBUSY")), 0);
  assert.equal(m.lineBuf, m.sym("CMDBUF"));
  const oldsp = t.word(m.sym("OLDSP"));
  assert.equal(oldsp, m.sym("CSTKTOP") - 2);
  const back = t.word(oldsp);
  assert.deepEqual(Array.from({ length: 5 }, (_, i) => m.read(back - 5 + i)), [0x0e, 10, 0xcd, 5, 0]);
}

/** What a comparison leaves out, by name. */
function ranges(m) {
  const s = (n) => m.sym(n);
  return {
    load: {
      "the CCP's stack": [s("CSTKBAS"), s("CSTKTOP")],
      SlDisk: [s("SlDisk"), s("SlDisk") + 1],
      dependency: [s("MNBUF"), s("MNBUF") + 9],
      LOADTOP: [s("LOADTOP"), s("LOADTOP") + 2],
      SLN: [s("SLN"), s("SLN") + 2],
      SLDL: [s("SLDL"), s("SLDL") + 1],
      "SVCRC and SVCRA": [s("SVCRC"), s("SVCRA") + 1],
      LOADBUF: [s("LOADBUF"), s("LOADBUF") + 128],
    },
    // A command typed, or a warm boot: what any disk read and console line change.
    command: {
      "the CCP's and BDOS's state and stacks": [s("CCPRAM"), s("BDOSRME")],
      "the BIOS stack": [s("BSTKB"), s("BSTK")],
      "the BIOS's block state": [s("DSKCUR"), s("DRVTAB")],
      DIRBUF: [s("DIRBUF"), s("DIRBUF") + 128],
      LOGINV: [s("LOGINV"), s("LOGINV") + 2],
      "the SD and cache state": [s("SDBYTE"), s("KBMASK")],
      "the keyboard's scan": [s("KBMASK"), s("GLVEC")],
      "the terminal's cursor and parser": [s("VROW"), s("VCURV") + 1],
      "RXFULL and RXCHAR": [s("RXFULL"), s("RXCHAR") + 1],
      "XMDST to MVREST": [s("XMDST"), s("MVREST") + 2],
      LINEBUF: [s("LINEBUF"), s("LINEBUF") + 80],
      "the mount scratch": [s("MNTCNT"), s("LINEBUF")],
      // KS32: cleared as each command is taken, FF00h after an error.
      PRGCODE: [s("PRGCODE"), s("PRGCODE") + 2],
    },
  };
}

/** Addresses that changed outside the TPA below CEILING and the named buffers. */
function changed(m, before, after, ceiling, sets = ["load"], allow = {}) {
  const r = ranges(m);
  const out = Object.values(Object.assign({}, ...sets.map((k) => r[k]), allow));
  const bad = [];
  for (let i = 0; i < 0xc000; i += 1) {
    if (i >= 0x100 && i < ceiling) continue;
    if (before[i] !== after[i] && !out.some(([a, b]) => i >= a && i < b)) bad.push(i.toString(16));
  }
  return bad;
}

/** Load FILE, holding the state before and after. */
function transaction(t, file) {
  const before = snapshot(t.m);
  const ceiling = t.word(6) & 0xff00;
  const r = t.load(file);
  return { r, ceiling, differs: () => changed(t.m, before, snapshot(t.m), ceiling) };
}

const untouched = (t, x) => assert.deepEqual(x.differs(), []);

for (const width of [80, 40, 32]) {
  test(`${width} columns: a service installs, is found and enumerated, is called and unloads, leaving everything as it was`, async () => {
  const t = await machine({ width });
  const d = await svc();
  const before = snapshot(t.m);
  const ceiling = t.word(6) & 0xff00;
  const stub = t.word(6);
  assert.equal(t.load(d.file).carry, 0);
  const base = t.head();
  assert.equal(t.word(6), base, "(0006h) is the page's start");
  assert.equal(t.word(t.m.sym("PZTOP")), base);
  assert.equal(t.m.read(base), 0xc3);
  assert.equal(t.word(base + 1), t.m.sym("BENTRY"), "the JP is straight into the BDOS");
  const f = t.find("DEMO");
  assert.equal(f.carry, 0);
  assert.equal(t.call(f.hl).a, 1);
  assert.equal(t.call(f.hl).a, 2);
  assert.equal(t.find("DEMO", 3).carry, 1, "below the least version");
  assert.equal(t.nth(0).carry, 0);
  assert.equal(t.nth(1).carry, 1);
  t.prompt();
  t.unload();
  assert.equal(t.word(6), stub);
  assert.equal(t.m.read(t.m.sym("SVCGEN")), 1, "the generation is raised");
  const gen = t.m.sym("SVCGEN");
  const rawAfter = snapshot(t.m);
  assert.equal(before[t.m.sym("HKDEP")], 0);
  countedPromptOwner(t);
  assert.deepEqual(changed(t.m, before, rawAfter, ceiling, ["load", "command"], { SVCGEN: [gen, gen + 1] }), [t.m.sym("HKDEP").toString(16)], "the raw final input owns exactly the one additional depth byte");
  t.finishInput();
  assert.equal(t.m.read(gen), 1, "separate input completion does not change the removal generation");
  assert.deepEqual(changed(t.m, before, snapshot(t.m), ceiling, ["load", "command"], { SVCGEN: [gen, gen + 1] }), []);
  assert.deepEqual(t.m.violations, []);
  });
}

test("a load refused by the window reports refused", async () => {
  const t = await machine();
  assert.equal(t.load((await svc({ V_FAIL: 1 })).file).rc, 1);
  t.m.write(t.m.sym("SVCBSY"), 0x80);
  const r = t.load((await svc()).file);
  assert.deepEqual([r.carry, r.rc], [1, 0]);
  t.m.write(t.m.sym("SVCBSY"), 0);
});

test("every image byte is its file's, and only the fixups gain the page, across gaps of 255 and more", async () => {
  const t = await machine();
  const d = await svc({ V_LONG: 1 });
  assert.ok(d.data.includes(255), "the data steps over a long gap");
  assert.equal(t.load(d.file).carry, 0);
  const base = t.head();
  const fixups = new Set(d.fixups);
  for (let i = 0; i < d.image - DHLEN; i += 1) {
    const want = (d.file[DHLEN + i] + (fixups.has(i) ? base >> 8 : 0)) & 0xff;
    assert.equal(t.m.read(base + DHLEN + i), want, `image byte ${i}`);
  }
});

test("every dependency is checked, and with all present the relocation data still follows them", async () => {
  const deps = [{ name: "DEMO", version: 2 }, { name: "OTHER", version: 1 }];
  const two = await svc({ V_DEP: 1, HDRNAME: '"CLIENT  "', RECNAME: '"CLIENT  "' }, { deps });
  const t = await machine();
  t.load((await svc()).file);
  const x = transaction(t, two.file);
  assert.deepEqual([x.r.carry, x.r.rc], [1, 0], "the second is absent");
  untouched(t, x);
  t.load((await svc({ HDRNAME: '"OTHER   "', RECNAME: '"OTHER   "', RECVER: 1 })).file);
  assert.equal(t.load(two.file).carry, 0);
  assert.equal(t.find("CLIENT").carry, 0);
});

test("the older registry follows a service's last record, so every record stays found", async () => {
  const t = await machine();
  t.load((await svc({ RECNAME: '"OLDER   "' })).file);
  t.load((await svc({ V_TWO: 1 })).file);
  for (const name of ["DEMO", "SECOND", "OLDER"]) assert.equal(t.find(name).carry, 0, name);
  assert.deepEqual([0, 1, 2, 3].map((i) => t.nth(i).carry), [0, 0, 0, 1]);
});

test("a record whose end leaves the service's pages is refused", async () => {
  const t = await machine();
  const page = t.word(6) >> 8;
  t.m.write((page << 8) + 9, page - 1); // past the end: a table's high byte the check would accept
  t.poke(((page - 1) << 8) + 253, 0); // the record's link: the last
  const r = t.load((await svc({ V_END: 1 })).file);
  assert.deepEqual([r.carry, r.rc], [1, 1]);
  assert.equal(t.word(t.m.sym("REGHEAD")), 0);
});

test("enumerate returns the record itself and the generation", async () => {
  const t = await machine();
  t.load((await svc()).file);
  t.prompt();
  t.unload();
  t.finishInput();
  t.load((await svc()).file);
  const n = t.nth(0);
  assert.equal(n.hl, t.word(t.m.sym("REGHEAD")));
  assert.equal(Buffer.from([2, 3, 4, 5].map((i) => t.m.read(n.hl + i))).toString(), "DEMO");
  assert.equal(n.a, 1, "one removal so far");
  assert.equal(t.find("DEMO").a, 1);
});

test("the final record needs no following read", async () => {
  const t = await machine();
  assert.equal(t.load(good.file).carry, 0);
});

for (const [entry, at] of [[0, 0xfffe], [16, 46]]) {
  test(`the scan reaches the table's entry ${entry}`, async () => {
    const t = await machine();
    const r = t.load((await svc({ V_HOOK: 1, V_HOOKFL: 1, HOOKAT: at })).file);
    assert.deepEqual([r.carry, r.rc], [1, 2]);
  });
}

test("a chain of 255 records is taken and 256 is refused", async () => {
  const t = await machine();
  const r = t.load((await svc({ V_CHAIN: 1, CHAINB: 255, XTRA: 3400 })).file);
  assert.equal(r.carry, 0);
  assert.equal(t.nth(254).carry, 0);
  assert.equal(t.nth(255).carry, 1);
  const u = await machine();
  const s = u.load((await svc({ V_CHAIN: 1, CHAINB: 0, XTRA: 3400 })).file);
  assert.deepEqual([s.carry, s.rc], [1, 1]);
});

// KE-AR4: the registry, VDP.SVC's record with the other services', holds at
// most 256 records, all that TN_FIND walks; a service that would pass that is
// refused. Counted by walking REGHEAD's links, since TN_LIST's index is a byte.
// The ROM has no record since KD-485: the board's CON VDP startup line loads
// VDP.SVC, whose record, the first loaded, is the registry's last.
const vdpBoard = async () => bench(boot(standardCard(), { tms: true, matrix: true }), { direct: true });
function registry(t) {
  const names = [];
  for (let at = t.word(t.m.sym("REGHEAD")); at && names.length < 600; at = t.word(at)) names.push(String.fromCharCode(...Array.from({ length: 8 }, (_, k) => t.m.read(at + 2 + k))).trimEnd());
  return names;
}
const chain = (n) => svc({ V_CHAIN: 1, CHAINB: n, XTRA: 13 * n });

test("the registry at 256 records: VDP is the last and TN_FIND finds it (KE-AR4)", async () => {
  const t = await vdpBoard();
  assert.deepEqual(registry(t), ["VDP"]);
  assert.equal(t.load((await chain(128)).file).carry, 0);
  assert.equal(t.load((await chain(127)).file).carry, 0, "255 loaded records beside VDP");
  const names = registry(t);
  assert.deepEqual([names.length, names[255]], [256, "VDP"]);
  assert.equal(t.find("VDP").carry, 0, "VDP found");
});

test("a service whose records would take the registry past 256 is refused, and the registry works after (KE-AR4)", async () => {
  const t = await vdpBoard();
  assert.equal(t.load((await chain(128)).file).carry, 0);
  const top = t.word(6);
  const r = t.load((await chain(128)).file);
  assert.deepEqual([r.carry, r.rc], [1, 1], "refused, REMOVE undoing INIT");
  assert.equal(t.word(6), top, "its pages given back");
  const names = registry(t);
  assert.deepEqual([names.length, names[128]], [129, "VDP"]);
  assert.equal(t.find("VDP").carry, 0, "TN_FIND: VDP");
  assert.equal(t.nth(0).carry, 0, "TN_LIST: the first service's newest");
  assert.equal(t.nth(128).carry, 0, "TN_LIST: the last, VDP");
  assert.equal(t.nth(129).carry, 1, "TN_LIST: past it");
  t.prompt();
  assert.doesNotMatch(t.unload(), /UNLOAD\?/);
  assert.deepEqual(registry(t), ["VDP"], "UNLOAD took the first service's records");
  t.finishInput();
  assert.equal(t.load((await chain(1)).file).carry, 0, "and another loads");
  assert.equal(t.find("VDP").carry, 0);
});

// Natural return must be checked before any helper that resets PC or SP.
function loaderState(t) {
  return {
    top: t.word(6), ceiling: t.word(t.m.sym("PZTOP")),
    registry: t.word(t.m.sym("REGHEAD")), owner: t.m.read(t.m.sym("SVCHEAD")),
    generation: t.m.read(t.m.sym("SVCGEN")), busy: t.m.read(t.m.sym("SVCBSY")),
    hook: t.word(t.word(1) + 10),
    vectors: Array.from({ length: 56 }, (_, i) => t.m.read(8 + i)),
  };
}
function returned(t, r) {
  assert.equal(r.back, true);
  assert.equal(t.m.pc, STUB);
  assert.equal(r.sp, t.m.sym("CSTKTOP"), "the caller's stack returned naturally");
  assert.equal(t.m.cpu.cpu.sp, r.sp);
  assert.equal(t.m.read(t.m.sym("SVCBSY")), 0, "INIT/REMOVE window closed");
}

for (const [existing, added] of [[255, 1], [256, 0], [256, 1]]) {
  test(`registry edge existing ${existing} plus ${added} (KE-AR13)`, async () => {
    const t = await vdpBoard();
    assert.equal(t.load((await chain(254)).file).carry, 0);
    if (existing === 256) assert.equal(t.load((await chain(1)).file).carry, 0);
    assert.equal(registry(t).length, existing);
    const before = loaderState(t);
    const d = await svc({ V_HOOK: 1, V_NONE: added === 0 ? 1 : 0 });
    const r = t.load(d.file);
    returned(t, r);
    assert.equal(t.m.read(t.m.sym("SVCRA")), existing + added > 256 ? 0 : 1);
    const after = loaderState(t);
    if (existing + added > 256) {
      assert.deepEqual([r.carry, r.rc], [1, 1]);
      assert.equal(t.m.read(((before.ceiling & 0xff00) - Math.ceil(d.image / 256) * 256) + d.symbols.RESULT), 2, "REMOVE executed");
      assert.deepEqual(after, before, "heads, ceiling, generation, hook and vectors restored");
    } else {
      assert.deepEqual([r.carry, r.rc], [0, 0]);
      assert.ok(after.top < before.top && after.top === after.ceiling);
      assert.notEqual(after.owner, before.owner);
      assert.equal(after.generation, before.generation);
      assert.deepEqual(after.vectors, before.vectors);
      if (!added) assert.equal(after.registry, before.registry, "zero records published");
    }
    assert.equal(registry(t).length, Math.min(256, existing + added));
    assert.equal(t.find("VDP").carry, 0, "tail remains reachable");
  });
}

for (const refuses of [0, 1]) {
  test(`cyclic registry rollback, REMOVE refusal ${refuses} (KE-AR13)`, async () => {
    const t = await vdpBoard();
    assert.equal(t.load((await chain(1)).file).carry, 0);
    const head = t.word(t.m.sym("REGHEAD"));
    t.poke(head, head);
    const before = loaderState(t);
    const d = await svc({ V_HOOK: 1, V_REFUSE: refuses });
    const r = t.load(d.file);
    returned(t, r);
    const base = (before.ceiling & 0xff00) - Math.ceil(d.image / 256) * 256;
    assert.equal(t.m.read(base + d.symbols.RESULT), 2, "REMOVE ran");
    assert.deepEqual([r.carry, r.rc], [1, refuses ? 2 : 1]);
    assert.equal(t.m.read(t.m.sym("SVCRA")), 0);
    const after = loaderState(t);
    if (!refuses) assert.deepEqual(after, before);
    else {
      assert.ok(after.top < before.top);
      assert.equal(after.top, base);
      assert.equal(after.ceiling, base);
      assert.equal(after.owner << 8, base);
      assert.deepEqual({ ...after, top: before.top, ceiling: before.ceiling, owner: before.owner }, before,
        "retained pages publish no records and preserve generation, hooks and vectors");
    }
    assert.equal(t.word(head), head, "the pre-existing corrupted registry is untouched");
  });
}

test("a shell load refuses a cyclic registry and the next command runs (KE-AR13)", async () => {
  const image = standardCard();
  volume(image, "A").write("NEXT.SVC", (await svc()).file);
  const t = bench(boot(image, { tms: true, matrix: true }));
  const head = t.word(t.m.sym("REGHEAD"));
  t.poke(head, head);
  assert.match(t.m.command("NEXT.SVC"), /NEXT\.SVC\?/);
  assert.equal(t.m.read(t.m.sym("SVCBSY")), 0);
  assert.match(t.m.command("ECHO NEXT"), /\r\nNEXT\r\n/);
});

test("INIT returning 0 installs a service with no records", async () => {
  const t = await machine();
  assert.equal(t.load((await svc({ V_NONE: 1 })).file).carry, 0);
  assert.notEqual(t.head(), 0);
  assert.equal(t.word(t.m.sym("REGHEAD")), 0);
  assert.equal(t.nth(0).carry, 1);
});

test("REMOVE calling the removal by its ROM address is refused, and UNLOAD goes on", async () => {
  const t = await machine();
  const d = await svc({ V_REMWIN: 1 }, { raw: { RAWUNL: t.m.sym("SVCUNL") } });
  t.load(d.file);
  const base = t.head();
  t.prompt();
  t.unload();
  assert.equal(t.m.read(base + d.symbols.RESULT), 1, "the call returned carry");
  assert.equal(t.m.read(t.m.sym("SVCBSY")), 0);
  assert.equal(t.m.read(t.m.sym("SVCHEAD")), 0);
});

test("NAME.SVC installs, from a drive too; a file that won't read and a refused load go to BADCMD", async () => {
  const image = standardCard();
  const good2 = (await svc()).file;
  volume(image, "A").write("OK.SVC", good2);
  volume(image, "B").write("OK2.SVC", good2);
  volume(image, "A").write("FAIL.SVC", (await svc({ V_FAIL: 1 })).file);
  const t = bench(boot(image));
  const stub = t.word(6);
  assert.match(t.m.command("NONE.SVC"), /NONE\.SVC\?/);
  assert.equal(fcbType(t.m), "SVC", "the loader's path, not the COM path's");
  assert.match(t.m.command("FAIL.SVC"), /FAIL\.SVC\?/);
  assert.equal(t.m.read(t.m.sym("SVCRC")), 1, "INIT ran and failed");
  assert.equal(t.word(6), stub);
  assert.doesNotMatch(t.m.command("OK.SVC"), /\?/);
  assert.doesNotMatch(t.m.command("B:OK2.SVC"), /\?/);
  assert.equal(t.word(6), (stub & 0xff00) - 0x200);
});

test("an old NAME.DRV is rejected without loading a service", async () => {
  const image = standardCard();
  volume(image, "A").write("OK.DRV", (await svc()).file);
  const m = boot(image);
  assert.match(m.command("OK.DRV"), /OK\.DRV\?/);
  assert.equal(m.read(m.sym("SVCHEAD")), 0, "nothing loaded");
});

test("SH11 SERVICES lists each service and its pages, the newest first, with none and after UNLOAD", async () => {
  const image = withShell(standardCard()); // SERVICES is the shell's, and lists it
  volume(image, "A").write("OK.SVC", (await svc()).file);
  volume(image, "A").write("TWO.SVC", (await svc({ HDRNAME: '"TWO     "', XTRA: 300 })).file);
  const t = bench(boot(image));
  assert.match(t.m.command("SERVICES"), /^SERVICES\r\r\nSHELL 5\r\nA(:\S*)?>$/, "the shell alone");
  t.m.command("OK.SVC");
  t.m.command("TWO.SVC");
  assert.match(t.m.command("SERVICES"), /TWO 2\r\nDEMO 1\r\nSHELL 5\r\n/);
  t.m.command("UNLOAD");
  assert.match(t.m.command("SERVICES"), /SERVICES\r\r\nDEMO 1\r\nSHELL 5\r\n/);
});

test("a demonstration file is 60 bytes: a 25-byte header, 31 of image, 4 of relocation", async () => {
  const d = await svc();
  assert.deepEqual([d.file.length, DHLEN, d.image - DHLEN, d.data.length], [60, 25, 31, 4]);
});

test("a dependency's name over 8 bytes is refused by the writer", async () => {
  await assert.rejects(svc({}, { deps: [{ name: "TOOLONGNAME", version: 1 }] }), /at most 8 bytes/);
});

test("the relocation data decodes to the same fixups by delta, and a long gap takes 255s", () => {
  assert.deepEqual([...encoders.delta([2, 9])], [3, 7]);
  assert.deepEqual([...encoders.delta([600])], [255, 255, 91]);
  assert.deepEqual([...encoders.bitmap([0, 9], 16)], [0x80, 0x40]);
  assert.deepEqual([...encoders.offsets([513])], [1, 2]);
});

test("the table has no removal: function 2 is refused and the service stays", async () => {
  const t = await machine();
  t.load((await svc()).file);
  assert.equal(t.call(t.m.sym("TEC_SVC"), { b: 0, c: ABI.TN_COUNT }).carry, 1); // past the last service
  assert.equal(t.find("DEMO").carry, 0);
});

test("the last service, TN_FRESH, is taken: it marks the next prompt and keeps the caller's registers", async () => {
  const t = await machine();
  const stpos = t.m.sym("STPOS");
  assert.equal(ABI.TN_FRESH, ABI.TN_COUNT - 1, "the last number");
  assert.equal(t.m.read(stpos) & 0x10, 0);
  const r = t.call(t.m.sym("TEC_SVC"), { b: 0x12, c: ABI.TN_FRESH, d: 0x34, e: 0x56, h: 0x78, l: 0x9a });
  const c = t.m.cpu.cpu;
  assert.deepEqual([r.back, r.carry, r.a, r.hl, c.b, c.c, c.d, c.e], [true, 0, 0, 0x789a, 0x12, ABI.TN_FRESH, 0x34, 0x56]);
  assert.equal(t.m.read(stpos) & 0x10, 0x10, "STPOS bit 4");
  assert.equal(t.m.read(stpos) & 0xef, 0x80, "its other bits as they were");
});

test("warm boot keeps a service, and a reset empties both", async () => {
  const t = await machine();
  const d = await svc();
  t.load(d.file);
  t.prompt();
  t.warmBoot();
  t.finishInput();
  assert.equal(t.find("DEMO").carry, 0);
  t.prompt();
  t.m.reset();
  const from = t.m.output.length;
  t.m.expect(/A(:\S*)?>$/, { from, maxCycles: 200_000_000 });
  assert.deepEqual([t.word(t.m.sym("REGHEAD")), t.m.read(t.m.sym("SVCHEAD"))], [0, 0]);
});

for (const [name, over] of [
  ["INIT fails cleanly", { V_FAIL: 1 }],
  ["a record outside the image", { V_WILD: 1 }],
  ["a link outside the image", { V_LINK: 1 }],
  ["a cyclic chain", { V_CYCLE: 1 }],
  ["an entry table outside the image", { V_TABLE: 1 }],
]) {
  test(`${name}: failed, and the state is as it was`, async () => {
    const t = await machine();
    const x = transaction(t, (await svc(over)).file);
    assert.deepEqual([x.r.carry, x.r.rc], [1, 1]);
    untouched(t, x);
    const top = t.word(6);
    t.prompt();
    t.warmBoot();
    assert.deepEqual([t.word(6), t.m.read(t.m.sym("SVCBSY"))], [top, 0]);
  });
}

test("INIT fails with a hook left: the pages stay, nothing is registered, UNLOAD refuses", async () => {
  const t = await machine();
  const x = transaction(t, (await svc({ V_HOOK: 1, V_HOOKFL: 1 })).file);
  assert.deepEqual([x.r.carry, x.r.rc], [1, 2]);
  const base = t.head();
  assert.notEqual(base, 0);
  assert.deepEqual([t.word(t.m.sym("PZTOP")), t.word(t.m.sym("REGHEAD"))], [base, 0]);
  assert.equal(t.find("DEMO").carry, 1);
  t.prompt();
  assert.match(t.unload(), /UNLOAD\?/);
  t.warmBoot();
  assert.equal(t.word(t.m.sym("PZTOP")), base, "warm boot keeps them");
});

test("INIT lies and REMOVE refuses: installed with no records, and the load says so", async () => {
  const t = await machine();
  const x = transaction(t, (await svc({ V_WILD: 1, V_REFUSE: 1 })).file);
  assert.deepEqual([x.r.carry, x.r.rc], [1, 2]);
  assert.equal(t.find("DEMO").carry, 1);
  assert.equal(t.word(t.m.sym("REGHEAD")), 0);
  assert.notEqual(t.head(), 0);
});

for (const [name, over, raw] of [
  ["a load", { V_LOAD: 1 }, ["RAWLOAD", "SVCGO"]],
  ["a removal", { V_UNL: 1 }, ["RAWUNL", "SVCUNL"]],
]) {
  test(`INIT calling ${name} is refused`, async () => {
    const t = await machine();
    t.load((await svc({ HDRNAME: '"FIRST   "', RECNAME: '"FIRST   "' })).file);
    const d = await svc(over, raw ? { raw: { [raw[0]]: t.m.sym(raw[1]) } } : {});
    assert.equal(t.load(d.file).carry, 0);
    assert.equal(t.m.read(t.head() + d.symbols.RESULT), 1, "the call returned carry");
    assert.equal(t.m.read(t.m.sym("SVCBSY")), 0);
    assert.equal(t.find("FIRST").carry, 0, "the service below stays");
  });
}

test("no client can see a record while its INIT runs", async () => {
  const t = await machine();
  const d = await svc({ V_PROBE: 1 });
  t.load(d.file);
  assert.equal(t.m.read(t.head() + d.symbols.RESULT), 1, "find returned carry inside INIT");
  assert.equal(t.find("DEMO").carry, 0);
});

test("a warm boot inside INIT rolls the ceiling back", async () => {
  const t = await machine();
  const before = snapshot(t.m);
  const ceiling = t.word(6) & 0xff00;
  const [top, pztop] = [t.word(6), t.word(t.m.sym("PZTOP"))];
  assert.equal(t.load((await svc({ V_WB: 1 })).file).back, false);
  t.m.runUntil(() => t.m.waitingForInput(), 200_000_000, "the prompt");
  assert.deepEqual([t.word(6), t.word(t.m.sym("PZTOP")), t.m.read(t.m.sym("SVCBSY"))], [top, pztop, 0]);
  const rawAfter = snapshot(t.m);
  assert.equal(before[t.m.sym("HKDEP")], 0);
  assert.equal(t.m.read(t.m.sym("HKDEP")), 1);
  assert.equal(t.m.read(t.m.sym("HKBUSY")), 0);
  assert.equal(t.m.pc, t.m.sym("CSTPOLL"), "the old raw stop is the CRLF output's status poll, before the prompt");
  const oldsp = t.word(t.m.sym("OLDSP"));
  assert.equal(oldsp, t.m.sym("CSTKTOP") - 2);
  const back = t.word(oldsp);
  assert.equal(back, t.m.sym("STCRLF") + 6, "STARTED's CRLF, past the LCD console's fresh-row test since KD-488");
  assert.deepEqual(Array.from({ length: 6 }, (_, i) => t.m.read(back - 6 + i)), [0x11, t.m.sym("CRLFMSG") & 0xff, t.m.sym("CRLFMSG") >> 8, 0xcd, t.m.sym("PUTSTR") & 0xff, t.m.sym("PUTSTR") >> 8]);
  assert.deepEqual([t.m.read(t.m.sym("PUTSTR")), t.m.read(t.m.sym("PUTSTR") + 1)], [0x0e, 9], "PUTSTR tail-enters BDOS 9");
  assert.deepEqual(changed(t.m, before, rawAfter, ceiling, ["load", "command"]), [t.m.sym("HKDEP").toString(16)], "the active output owner is the sole raw non-command difference");
  t.finishInput();
  assert.deepEqual(changed(t.m, before, snapshot(t.m), ceiling, ["load", "command"]), [], "compare returned root states separately after retaining the original raw output phase");
  assert.equal(t.load((await svc()).file).carry, 0, "the guard is down: a load works");
  t.prompt();
  t.unload();
  assert.deepEqual([t.word(6), t.m.read(t.m.sym("SVCHEAD"))], [top, 0], "and UNLOAD works");
});

test("a warm boot from inside REMOVE clears the guard, the service stays, and a later load works", async () => {
  const t = await machine();
  assert.equal(t.load((await svc({ V_REMWB: 1 })).file).carry, 0);
  const page = t.head();
  const top = t.word(6);
  t.prompt();
  t.m.mark = t.m.output.length;
  t.m.type("UNLOAD\r");
  t.m.runUntil(() => t.m.ready() && /[A-P](:\S*)?>$/.test(t.m.text(t.m.mark)), 200_000_000, "the prompt after a warm boot");
  assert.deepEqual([t.m.read(t.m.sym("SVCBSY")), t.head(), t.word(6)], [0, page, top], "the guard down and the service in");
  t.finishInput();
  assert.equal(t.load((await svc({ HDRNAME: '"SECOND  "', RECNAME: '"SECOND  "' })).file).carry, 0);
  assert.equal(t.word(6), top - ((await svc({ HDRNAME: '"SECOND  "', RECNAME: '"SECOND  "' })).image + 255 >> 8) * 256);
});

test("a warm boot inside INIT after a hook leaves it dangling, which is why hooks go last", async () => {
  const t = await machine();
  const top = t.word(6);
  t.load((await svc({ V_HOOK: 1, V_WB: 1 })).file);
  t.m.runUntil(() => t.m.waitingForInput(), 200_000_000, "the prompt");
  assert.equal(t.word(6), top);
  assert.ok(t.word(t.m.sym("RAMBIOS") + 13) < top, "CONOUT points below the ceiling");
});

test("a dependency absent is refused and nothing changes", async () => {
  const t = await machine();
  const x = transaction(t, (await client()).file);
  assert.deepEqual([x.r.carry, x.r.rc], [1, 0]);
  untouched(t, x);
});

test("a dependency below the least version is refused", async () => {
  const t = await machine();
  t.load((await svc({ RECVER: 1 })).file);
  const r = t.load((await client()).file);
  assert.deepEqual([r.carry, r.rc], [1, 0]);
});

test("a dependency present is bound at INIT, and last in is first out", async () => {
  const t = await machine();
  t.load((await svc()).file);
  const c = await client();
  assert.equal(t.load(c.file).carry, 0);
  const bound = t.word(t.head() + c.symbols.DEPTAB);
  t.prompt();
  t.unload();
  t.finishInput();
  assert.equal(t.find("CLIENT").carry, 1);
  assert.equal(t.find("DEMO").hl, bound);
  t.prompt();
  t.unload();
  t.finishInput();
  assert.equal(t.find("DEMO").carry, 1);
});

test("two services publishing one record: the newest, and removal uncovers the older", async () => {
  const t = await machine();
  t.load((await svc()).file);
  const older = t.find("DEMO").hl;
  t.load((await svc({ RECVER: 3, HDRNAME: '"NEWER   "' })).file);
  assert.notEqual(t.find("DEMO").hl, older);
  t.prompt();
  t.unload();
  t.finishInput();
  assert.equal(t.find("DEMO").hl, older);
});

for (const [name, over] of [["REMOVE refuses", { V_REFUSE: 1 }], ["not removable", { FLAGS: 0 }]]) {
  test(`${name}: UNLOAD says so and changes nothing`, async () => {
    const t = await machine();
    t.load((await svc(over)).file);
    t.prompt();
    const before = snapshot(t.m);
    const ceiling = t.word(6) & 0xff00;
    assert.match(t.unload(), /UNLOAD\?/);
    assert.deepEqual(changed(t.m, before, snapshot(t.m), ceiling, ["load", "command"]), []);
  });
}

for (const [i, field] of [[0, "STKB"], [1, "STKI"], [2, "STKC"]]) {
  test(`${field}: past its limit refused, at it installed, and a second past the sum refused`, async () => {
    const t = await machine();
    const limit = t.m.read(t.m.sym("SVCLIM") + i);
    const x = transaction(t, (await svc({ [field]: limit + 1 })).file);
    assert.deepEqual([x.r.carry, x.r.rc], [1, 0]);
    untouched(t, x);
    assert.equal(t.load((await svc({ [field]: limit })).file).carry, 0);
    const sum = t.load((await svc({ [field]: 1 })).file);
    assert.deepEqual([sum.carry, sum.rc], [1, 0]);
  });
}

// Since KD-485 TN_DRVR takes CRT alone, so the vector is CRT's, VDVEC, on a
// matrix board with no VDP.SVC: the ROM's GLCD console leaves CRT's slot free.
test("the scan can't see a VDVEC-style vector: INIT failed, pages freed, the vector left", async () => {
  const t = await machine({ matrix: true });
  assert.equal(t.word(t.m.sym("VDVEC")), 0, "CRT's slot free");
  const d = await svc({ V_GLVEC: 1 });
  const base = (t.word(6) & 0xff00) - Math.ceil(d.image / 256) * 256;
  const vector = base + d.symbols.VTAB;
  const returnPc = base + d.symbols.INIT + 10;
  const oldReturn = t.word(t.m.sym("APIRTPC")), oldVector = t.word(t.m.sym("VDVEC"));
  const x = transaction(t, d.file);
  assert.deepEqual([x.r.carry, x.r.rc], [1, 1]);
  assert.notEqual(t.word(t.m.sym("VDVEC")), 0);
  assert.equal(x.r.back, true);
  publicContext(t.m);
  assert.deepEqual(Array.from({ length: 12 }, (_, i) => t.m.read(base + d.symbols.INIT + i)), [0x06, 1, 0x21, vector & 0xff, vector >> 8, 0x0e, t.m.sym("TN_DRVR"), 0xcd, t.m.sym("TEC_SVC") & 0xff, t.m.sym("TEC_SVC") >> 8, 0x37, 0xc9], "the exact INIT call returns to SCF/RET before private rollback");
  assert.equal(t.word(t.m.sym("VDVEC")), vector);
  assert.equal(t.word(t.m.sym("APIRTPC")), returnPc, "the completed root call leaves its predicted, now-dead return record");
  const expected = [[t.m.sym("APIRTPC"), oldReturn, returnPc], [t.m.sym("VDVEC"), oldVector, vector]]
    .flatMap(([at, old, next]) => [0, 1].filter(i => ((old >> (8 * i)) & 0xff) !== ((next >> (8 * i)) & 0xff)).map(i => at + i))
    .sort((a, b) => a - b).map(at => at.toString(16));
  assert.deepEqual(x.differs(), expected, "only the independently predicted return record and dangling vector changed");
});

test("a program that makes a link a cycle can't loop find or enumerate", async () => {
  const t = await machine();
  t.load((await svc()).file);
  const rec = t.word(t.m.sym("REGHEAD"));
  t.poke(rec, rec);
  const f = t.find("ABSENT");
  assert.deepEqual([f.back, f.carry], [true, 1]);
  assert.equal(t.nth(255).back, true);
});

test("a resident that keeps a pointer past removal runs into freed pages, and the generation tells it", async () => {
  const t = await machine();
  const late = await svc({ V_LATE: 1, HDRNAME: '"LATE    "', RECNAME: '"LATE    "' });
  t.load(late.file);
  const table = t.find("LATE").hl;
  const demo = await svc();
  t.load(demo.file);
  t.call(table);
  const kept = t.find("DEMO").hl;
  t.prompt();
  t.unload();
  assert.ok(t.word(6) > kept, "the pages are the TPA's");
  t.finishInput();
  assert.equal(t.call(table + 3).a, 1, "the stale bytes still run");
  assert.equal(t.m.read((kept & 0xff00) + demo.symbols.COUNT), 1, "and write the TPA");
  t.put(kept, [0xc3, 0, 0]);
  assert.equal(t.call(table + 3).back, false, "a program's bytes run: here a warm boot");
  const resumed = t.continueWarm();
  assert.equal(resumed.outcome, "normal");
  assert.equal(t.m.read(t.m.sym("SVCBSY")), 0);
  t.finishInput();
  assert.equal(t.call(table + 6).carry, 1, "the checked call refuses");
});

test("a source naming a ROM address is refused; abi.inc's names pass", () => {
  assert.throws(() => checkInterfaces("        CALL    $C025\n", "raw.asm"), /ROM address \$C025/);
  assert.throws(() => checkInterfaces("        CALL    0C025h\n", "raw.asm"), /ROM address 0C025h/);
  assert.doesNotThrow(() => checkInterfaces("        CALL    TEC_SVC ; not $C025\n", "ok.asm"));
});

// Malformed files, each changing one thing in a good file.
const good = await svc();
const S = good.image;
const edit = (fn) => {
  const f = Uint8Array.from(good.file);
  fn(f, new DataView(f.buffer));
  return f;
};
const u16 = (at, v) => edit((_, d) => d.setUint16(at, v, true));
const top = 0xb8; // (0006h)'s page on the card in standardCard(): B8F6h at ABI 5.6, the CCP's history, pager and labels taking 144 bytes (B9xxh before)
const floor = 0x7a;
const extraFor = (n) => n - S;
const MALFORMED = [
  ["the file shorter than its header", good.file.slice(0, 16)],
  ["a wrong magic", edit((f) => (f[0] = 0x45))],
  ["format version 2, whose service reads the font at ABIFONT", edit((f) => (f[1] = 2))],
  ["the image size overflowing the address space", u16(6, 0xff80)],
  ["the image size past the file", u16(6, 0x4000)],
  ["the image size below the header", u16(6, 24)],
  ["image and extra overflowing", u16(8, 0xfff0)],
  ["a dependency list past the file", edit((f) => (f[2] = 200))],
  ["the relocation size past the file", u16(10, 0x1000)],
  ["the relocation size overflowing", u16(10, 0xfff0)],
  ["a fixup past the image", edit((f) => { f[S] = 200; f[S + 1] = 200; })],
  ["a fixup one byte past the image", edit((f) => { f[S] = S - DHLEN + 1; f[10] = 1; })],
  ["INIT before the image", u16(15, 24)],
  ["INIT at the image's end", u16(15, S)],
  ["INIT far outside", u16(15, 0xc000)],
  ["REMOVE before the image", u16(4, 3)],
  ["REMOVE at the image's end", u16(4, S)],
  ["a base below 7A00h", u16(8, extraFor(((top - floor) << 8) + 1))],
];
test("18 malformed files, each field", () => assert.equal(MALFORMED.length, 18));
for (const [name, file] of MALFORMED) {
  test(`refused, nothing changed: ${name}`, async () => {
    const t = await machine();
    assert.equal(t.word(6) >> 8, top);
    const x = transaction(t, file);
    assert.deepEqual([x.r.carry, x.r.rc], [1, 0]);
    untouched(t, x);
  });
}

test("a service at 7A00h survives warm boot", async () => {
  const t = await machine();
  assert.equal(t.load(u16(8, extraFor((top - floor) << 8))).carry, 0);
  assert.equal(t.word(6), floor << 8);
  t.prompt();
  t.warmBoot();
  t.finishInput();
  assert.equal(t.word(6), floor << 8);
  assert.equal(t.find("DEMO").carry, 0);
});

// With its other fixups gone INIT's record is wild, so these reach INIT and
// fail there, past every refusal.
test("accepted at the edge: a fixup on the image's last byte", async () => {
  const t = await machine();
  assert.equal(t.load(edit((f) => { f[S] = S - DHLEN; f[10] = 1; })).rc, 1);
});

test("accepted at the edge: INIT on the image's last byte, a RET", async () => {
  const t = await machine();
  const r = t.load(edit((f, d) => { d.setUint16(15, S - 1, true); f[S - 1] = 0xc9; }));
  assert.notEqual(r.rc, 0, "past every refusal, and INIT ran");
});

test("slack past the file's end is tolerated", async () => {
  const t = await machine();
  for (let i = 0; i < 128; i += 1) t.m.write(0x100 + good.file.length + i, 0x1a);
  assert.equal(t.load(good.file).carry, 0);
});

// The stack: a service as the console, each table routine using nothing, or six
// bytes, of its caller's stack. From a service's first instruction until control
// is back outside above that SP, the deepest it goes, per stack.
function entries(m, lo, hi) {
  const s = (n) => m.sym(n);
  const stacks = { bdos: [s("STKBASE"), s("STKTOP")], ccp: [s("CSTKBAS"), s("CSTKTOP")], bios: [s("BSTKB"), s("BSTK")] };
  const use = { bdos: 0, ccp: 0, bios: 0, other: 0 };
  let open = null;
  const step = m.step.bind(m);
  m.step = () => {
    const pc = m.pc;
    const sp = m.cpu.cpu.sp & 0xffff;
    const inside = pc >= lo && pc < hi;
    if (!open && inside) {
      const k = Object.keys(stacks).find((n) => sp >= stacks[n][0] && sp <= stacks[n][1]) ?? "other";
      open = { k, sp, low: sp, range: stacks[k] };
    } else if (open) {
      if ((inside || sp <= open.sp) && (!open.range || (sp >= open.range[0] && sp <= open.range[1]))) open.low = Math.min(open.low, sp);
      if (!inside && sp > open.sp) {
        use[open.k] = Math.max(use[open.k], open.sp - open.low);
        open = null;
      }
    }
    return step();
  };
  return use;
}

async function stackRun(depth, declared) {
  const m = new Machine({ ...romFor("debug80"), sdImage: standardCard(), clock: TEST_CLOCK, tms: false, matrix: true });
  m.mark = 0;
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.waitingForInput(), 10_000_000, "the prompt");
  const t = bench(m, { direct: true });
  const d = await svc({ V_STK: 1, DEPTH: depth, STKB: declared, STKI: declared, STKC: declared });
  const ceiling = t.word(6) & 0xff00;
  const use = entries(m, ceiling - Math.ceil(d.image / 256) * 256, ceiling);
  assert.equal(t.load(d.file).carry, 0);
  t.prompt();
  m.typeMatrix("CON CRT\r"); // the service's table, CRT's since KD-485: no VDP.SVC to load; typed on the ROM's GLCD console
  m.runUntil(() => m.read(3) % 4 === 1 && m.waitingForInput(), 200_000_000, "CON CRT");
  assert.equal(m.read(m.sym("CONMOD")), 1, "the service's table the console");
  m.cpu.cpu.pc = 0; // a warm boot, on the BIOS's stack
  m.runUntil(() => m.waitingForInput(), 200_000_000, "warm boot");
  m.typeMatrix("ECHO ON THE BDOS\r"); // on the BDOS's
  m.runUntil(() => m.waitingForInput(), 200_000_000, "ECHO");
  return { bdos: use.bdos, bios: use.bios, ccp: use.ccp };
}

test("each declared stack figure is proved by the watch, and a false one fails it", async () => {
  assert.deepEqual(await stackRun(0, 0), { bdos: 0, bios: 0, ccp: 6 }, "INIT's call to TN_DRVR, through the dispatcher");
  const used = await stackRun(1, 6);
  assert.deepEqual(used, { bdos: 6, bios: 6, ccp: 6 }, "declared 6 on each");
  assert.deepEqual(await stackRun(1, 2), used, "the ROM can't check what a file declares");
  assert.ok(Object.values(used).some((u) => u > 2), "a declaration of 2 fails");
});

for (const label of ["INIT", "REMOVE"]) {
  test(`makeSvc stops at a source with no ${label}, as TAS does`, async () => {
    const dir = mkdtempSync(resolve(ROOT, "build/svc-"));
    const text = readFileSync(resolve(ROOT, "test/programs/res.asm"), "utf8").replace(new RegExp(`^${label}:`, "m"), `X${label}:`);
    const path = resolve(dir, "NOLAB.asm");
    writeFileSync(path, text);
    await assert.rejects(makeSvc(path, { work: dir }), /INIT and REMOVE required/);
    rmSync(dir, { recursive: true });
  });
}

test("makeSvc copies in a file included below the ORG, and those it includes, and refuses one naming a ROM address", async () => {
  const dir = mkdtempSync(resolve(ROOT, "build/svc-"));
  const text = readFileSync(resolve(ROOT, "test/programs/res.asm"), "utf8");
  // RES.SVC's last line moved to a second file, which includes a third.
  const lines = text.trimEnd().split("\n");
  const last = lines.pop();
  writeFileSync(resolve(dir, "res.asm"), text);
  writeFileSync(resolve(dir, "split.asm"), `${lines.join("\n")}\n%INCLUDE "inc1.asm"\n`);
  writeFileSync(resolve(dir, "inc1.asm"), `%INCLUDE "inc2.asm"\n`);
  writeFileSync(resolve(dir, "inc2.asm"), `${last}\n`);
  const whole = await makeSvc(resolve(dir, "res.asm"), { work: dir });
  const split = await makeSvc(resolve(dir, "split.asm"), { work: dir });
  assert.deepEqual([...split.file], [...whole.file], "the same file from the split source");
  writeFileSync(resolve(dir, "inc2.asm"), `${last}\nBAD     EQU     $C003\n`);
  await assert.rejects(makeSvc(resolve(dir, "split.asm"), { work: dir }), /INC2\.ASM names the ROM address \$C003|inc2\.asm names the ROM address \$C003/);
  rmSync(dir, { recursive: true });
});

// Restart vectors (Origo KD-434). RST 1 to 5 are programs', RST 6 the
// debugger's, RST 7 the interrupt vector, and a service may claim RST 7 alone.
// At warm boot, after an unload and after a failed INIT the sweep gives RST 1 to
// 6 their defaults whatever they hold, and keeps a jump at 0038h above the top;
// a claim of RST 7 while 0038h holds a jump refuses the load, and a claim of
// any of RST 1 to 6 refuses it whatever the slots hold.
const slot = (m, at) => Array.from({ length: 8 }, (_, i) => m.read(at + i));
const DEFAULT = [0, 0, 0, 0, 0, 0, 0, 0xc9];
const DEFAULT38 = [0xfb, 0xed, 0x4d, 0, 0, 0, 0, 0];
const jp = (a) => [0xc3, a & 0xff, a >> 8];
const pokes = (t, at, bytes) => bytes.forEach((b, i) => t.m.write(at + i, b));
const LOW6 = [0x08, 0x10, 0x18, 0x20, 0x28, 0x30];

test("a jump into a service is kept over warm boot, and RST 38h reaches a kept 0038h", async () => {
  const t = await machine();
  const d = await svc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 });
  assert.equal(t.load(d.file).carry, 0);
  t.prompt();
  const base = t.head();
  t.warmBoot();
  assert.deepEqual(slot(t.m, 0x38), [...jp(base + d.symbols.VHAND), 0, 0, 0, 0, 0]);
  t.finishInput();
  t.put(0x300, [0xff, 0xc9]);
  assert.equal(t.call(0x300).back, true);
  assert.equal(t.m.read(base + d.symbols.RESULT), 0x5a);
});

for (const [what, target, kept] of [["at or below the top goes", -1, false], ["at the top goes", 0, false], ["above the top stays", 1, true]]) {
  test(`the bound at 0038h: a jump ${what}`, async () => {
    const t = await machine();
    t.load((await svc()).file);
    t.prompt();
    const at = ((t.head() >> 8) << 8) + target;
    pokes(t, 0x38, jp(at));
    t.warmBoot();
    assert.deepEqual(slot(t.m, 0x38), kept ? [...jp(at), 0, 0, 0, 0, 0] : DEFAULT38);
  });
}

test("the bound with no service: a jump at 0038h into the stub's page below the stub goes, one past it stays", async () => {
  for (const [target, kept] of [[-1, false], [0, false], [3, true]]) {
    const t = await machine();
    const at = t.word(t.m.sym("STUBAD")) + target;
    pokes(t, 0x38, jp(at));
    t.warmBoot();
    assert.deepEqual(slot(t.m, 0x38), kept ? [...jp(at), 0, 0, 0, 0, 0] : DEFAULT38, `target ${at.toString(16)}`);
  }
});

test("RST 1 to 6 take their defaults at warm boot whatever they hold: a jump into a service, the ROM or the workspace", async () => {
  const t = await machine();
  const d = await svc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 });
  t.load(d.file);
  t.prompt();
  const into = [t.head() + d.symbols.VHAND, t.m.sym("TEC_SVC"), t.word(t.m.sym("STUBAD")) + 3, 0xffff, t.head() + 1, 0x4000];
  LOW6.forEach((at, i) => pokes(t, at, jp(into[i])));
  t.warmBoot();
  for (const at of LOW6) assert.deepEqual(slot(t.m, at), DEFAULT, `slot ${at.toString(16)}`);
  assert.equal(t.m.read(0x38), 0xc3, "the service's RST 7 kept");
});

test("UNLOAD gives a vector into its pages and its RST 7 claim their defaults, and reports success", async () => {
  const t = await machine();
  t.load((await svc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 })).file);
  t.prompt();
  const hw = t.m.sym("TEC_SVC");
  pokes(t, 0x38, jp(hw)); // declared: goes whatever it holds
  pokes(t, 0x20, jp(hw)); // RST 4: a program's, goes at the sweep
  assert.doesNotMatch(t.unload(), /UNLOAD\?/);
  assert.deepEqual(slot(t.m, 0x38), DEFAULT38);
  assert.deepEqual(slot(t.m, 0x20), DEFAULT);
});

test("a vector into freed pages goes at UNLOAD with no declaration", async () => {
  const t = await machine();
  t.load((await svc({ V_VEC: 1, VECAT: 0x38 })).file);
  t.prompt();
  assert.doesNotMatch(t.unload(), /UNLOAD\?/);
  assert.deepEqual(slot(t.m, 0x38), DEFAULT38);
});

test("a failed INIT's vector goes with its pages", async () => {
  const t = await machine();
  const r = t.load((await svc({ V_VEC: 1, V_VECFL: 1, VECAT: 0x38 })).file);
  assert.deepEqual([r.carry, r.rc], [1, 1]);
  assert.deepEqual(slot(t.m, 0x38), DEFAULT38);
});

test("a failed INIT's claimed RST 7 goes, even with a jump outside its pages, so a retry loads", async () => {
  const t = await machine();
  const r = t.load((await svc({ V_VEC: 1, V_VECX: 1, V_VECFL: 1, VECAT: 0x38, FLAGS: 0x81 })).file);
  assert.deepEqual([r.carry, r.rc], [1, 1]);
  assert.deepEqual(slot(t.m, 0x38), DEFAULT38);
  assert.equal(t.load((await svc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 })).file).carry, 0);
});

test("a warm boot inside INIT takes the vector it set", async () => {
  const t = await machine();
  assert.equal(t.load((await svc({ V_VEC: 1, V_WB: 1, VECAT: 0x38 })).file).back, false);
  t.m.runUntil(() => t.m.waitingForInput(), 200_000_000, "the prompt");
  assert.deepEqual(slot(t.m, 0x38), DEFAULT38);
});

test("a second claim of RST 7 is refused with nothing changed", async () => {
  const t = await machine();
  t.load((await svc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 })).file);
  const x = transaction(t, (await svc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81, HDRNAME: '"SECOND  "', RECNAME: '"SECOND  "' })).file);
  assert.deepEqual([x.r.carry, x.r.rc], [1, 0]);
  assert.deepEqual(x.differs(), []);
});

test("a claim of RST 7 on a free slot installs, flags of 1 claim nothing, and a claim of RST 1 to 6 is refused with nothing changed", async () => {
  const t = await machine();
  t.poke(0x38, 0);
  assert.equal(t.load((await svc({ FLAGS: 0x81 })).file).carry, 0);
  const held = await machine();
  pokes(held, 0x08, jp(held.m.sym("TEC_SVC")));
  assert.equal(held.load((await svc({ FLAGS: 1 })).file).carry, 0);
  for (const flags of [0x03, 0x05, 0x09, 0x11, 0x21, 0x41, 0xc1, 0xfe]) {
    const u = await machine();
    const x = transaction(u, (await svc({ FLAGS: flags })).file);
    assert.deepEqual([x.r.carry, x.r.rc], [1, 0], `flags ${flags.toString(16)}`);
    assert.deepEqual(x.differs(), [], `flags ${flags.toString(16)}: nothing changed`);
  }
});

test("a service with a vector is gone at a recognised reset, and the vector with it", async () => {
  const image = standardCard();
  volume(image, "A").write("VEC.SVC", (await svc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 })).file);
  const m = boot(image);
  m.command("VEC.SVC");
  assert.equal(m.read(0x38), 0xc3);
  m.reset();
  m.expect(/A(:\S*)?>$/, { from: m.output.length, maxCycles: 200_000_000 });
  assert.deepEqual(slot(m, 0x38), DEFAULT38);
  assert.equal(m.read(m.sym("SVCHEAD")), 0);
});

// The rule's mutants (Origo KD-434, lean-rom-mon3 gates RC-2 to RC-4), each a
// byte patch of the build's ROM found from a symbol, and the row each fails.
function patched(bytes, from, find, put) {
  const at = bytes.indexOf(Buffer.from(find), from);
  assert.ok(at >= from && at < from + 0x80, `the mutant's bytes ${Buffer.from(find).toString("hex")}`);
  Buffer.from(put).copy(bytes, at);
}
async function mutantMachine(patch) {
  const { rom, symbols } = romFor();
  const bytes = Buffer.from(rom);
  patch(bytes, (n) => symbols.get(n) - 0xc000);
  const m = new Machine({ rom: bytes, symbols, sdImage: standardCard(), clock: TEST_CLOCK });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 80_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  return bench(m, { direct: true });
}
const sweptLow = async (t) => {
  t.load((await svc()).file);
  t.prompt();
  LOW6.forEach((at) => pokes(t, at, jp(t.m.sym("TEC_SVC"))));
  t.warmBoot();
  return LOW6.every((at) => slot(t.m, at).every((b, i) => b === DEFAULT[i]));
};
const claimRefused = async (t) => {
  const r = t.load((await svc({ FLAGS: 0x03 })).file);
  return r.carry === 1 && r.rc === 0;
};
const unloadFrees = async (t) => {
  t.load((await svc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 })).file);
  t.prompt();
  pokes(t, 0x38, jp(t.m.sym("TEC_SVC")));
  t.unload();
  return slot(t.m, 0x38).every((b, i) => b === DEFAULT38[i]);
};
const keptAbove = async (t) => {
  t.load((await svc()).file);
  t.prompt();
  const at = ((t.head() >> 8) << 8) + 1;
  pokes(t, 0x38, jp(at));
  t.warmBoot();
  return slot(t.m, 0x38)[0] === 0xc3;
};
for (const [name, patch, scenario] of [
  ["M1 the sweep stopping after RST 1", (b, at) => patched(b, at("RSTZERO"), [0xfe, 0x38, 0x20], [0xfe, 0x10, 0x20]), sweptLow],
  ["M5 the sweep stopping before RST 6", (b, at) => patched(b, at("RSTZERO"), [0xfe, 0x38, 0x20], [0xfe, 0x30, 0x20]), sweptLow],
  ["M2 a claim of RST 1 to 6 let through", (b, at) => patched(b, at("SVCMOV"), [0x37, 0xc0], [0x37, 0x00]), claimRefused],
  ["M3 the release not clearing 0038h", (b, at) => patched(b, at("SVCFRE"), [0x32, 0x38, 0x00], [0x00, 0x00, 0x00]), unloadFrees],
  ["M4 the keep test at 0038h inverted", (b, at) => patched(b, at("RSTZERO"), [0x3f, 0xd0], [0x3f, 0xd8]), keptAbove],
]) {
  test(`restart mutant ${name}: the build passes the row and the mutant fails it`, async () => {
    assert.equal(await scenario(await machine()), true, "the build");
    assert.equal(await scenario(await mutantMachine(patch)), false, "the mutant");
  });
}

test("a file claiming RST 1 says NAME.SVC? at the prompt and installs nothing", async () => {
  const image = standardCard();
  volume(image, "A").write("RST1.SVC", (await svc({ FLAGS: 0x03 })).file);
  const m = boot(image);
  const top = m.read(6) | (m.read(7) << 8);
  assert.match(m.command("RST1.SVC"), /RST1\.SVC\?/);
  assert.equal(m.read(6) | (m.read(7) << 8), top, "(0006h) unchanged");
  assert.equal(m.read(m.sym("SVCHEAD")), 0);
});

// Nothing a service needs lies below (0006h).
for (const opts of [{}, { tms: true, matrix: true }]) {
  test(`SH11 a program setting SP from (0006h) leaves SERVICES and UNLOAD working, ${opts.tms ? "VDP" : "serial"}`, async () => {
    const image = withShell(standardCard()); // SERVICES is the shell's
    const a = volume(image, "A");
    a.write("ONE.SVC", (await svc({ HDRNAME: '"ONE     "', RECNAME: '"ONE     "' })).file);
    a.write("TWO.SVC", (await svc({ HDRNAME: '"TWO     "', RECNAME: '"TWO     "' })).file);
    a.write("KEEP.SVC", (await svc({ FLAGS: 0, HDRNAME: '"KEEP    "', RECNAME: '"KEEP    "' })).file);
    // LD HL,(0006h); LD SP,HL; LD HL,FFFFh; PUSH HL three times; JP 0
    a.write("SMASH.COM", Uint8Array.from([0x2a, 6, 0, 0xf9, 0x21, 0xff, 0xff, 0xe5, 0xe5, 0xe5, 0xc3, 0, 0]));
    const m = boot(image, opts);
    const say = (line) => {
      m.mark = m.output.length;
      if (m.videoConsole()) m.typeMatrix(`${line.toLowerCase()}\r`);
      else m.type(`${line}\r`);
      m.runUntil(() => m.waitingForInput() && /[A-P](:\S*)?>$/.test(m.text(m.mark)), 400_000_000, line);
      return m.text(m.mark);
    };
    say("ONE.SVC");
    say("TWO.SVC");
    const top = m.read(6) | (m.read(7) << 8);
    say("SMASH");
    assert.equal(m.read(top - 1), 0xff, "the six bytes below (0006h) are the program's");
    if (opts.tms) {
      // Since KD-485 the VDP's console is VDP.SVC, three pages, which the
      // board's CON VDP line loads after the shell.
      assert.equal(m.videoConsole(), true, "VDP.SVC's console");
      say("SERVICES");
      assert.match(m.screen().join("\n"), /TWO +\d+\s+ONE +\d+\s+VDP +3\s+SHELL +5\s+A(:\S*)?>/, "the loaded two, VDP.SVC and the shell");
    } else assert.match(say("SERVICES"), /TWO +\d+\r\nONE +\d+\r\nSHELL 5\r\n/);
    assert.doesNotMatch(say("UNLOAD"), /UNLOAD\?/);
    assert.doesNotMatch(say("UNLOAD"), /UNLOAD\?/);
    say("KEEP.SVC");
    say("SMASH");
    assert.match(say("UNLOAD"), /UNLOAD\?/, "not removable, and refused as it should be");
    assert.deepEqual(m.violations, []);
  });
}

test("a BDOS call is two jumps from CALL 5, with no service, one and two", async () => {
  const t = await machine();
  const entry = t.m.sym("BENTRY");
  const count = () => {
    t.directContext();
    t.put(0x300, [0x0e, 12, 0xcd, 5, 0, 0xc9]); // function 12, CALL 5, RET
    const c = t.m.cpu.cpu;
    t.poke(t.m.sym("CSTKTOP") - 2, STUB);
    Object.assign(c, { sp: t.m.sym("CSTKTOP") - 2, pc: 0x300 });
    const seen = [];
    while (t.m.pc !== entry) {
      if (t.m.pc !== 0x300 && t.m.pc !== 0x302) seen.push(t.m.pc);
      t.m.step();
    }
    t.m.runUntil(() => t.m.pc === STUB, 1_000_000, "the return");
    publicContext(t.m);
    assert.equal(t.m.cpu.cpu.sp, t.m.sym("CSTKTOP"));
    return seen;
  };
  assert.deepEqual(count(), [5, t.word(t.m.sym("STUBAD"))]);
  t.load((await svc({ HDRNAME: '"ONE     "', RECNAME: '"ONE     "' })).file);
  assert.deepEqual(count(), [5, t.head()]);
  t.load((await svc({ HDRNAME: '"TWO     "', RECNAME: '"TWO     "' })).file);
  assert.deepEqual(count(), [5, t.head()]);
});

// KB-21: function 47 from INIT or REMOVE is a warm boot there, as any other.
test("function 47 from INIT rolls the load back, and the chained line runs", async () => {
  const t = await machine();
  const top = t.word(6);
  assert.equal(t.load((await svc({ V_CHI: 1, V_CHN: 1 })).file).back, false);
  t.m.runUntil(() => t.m.waitingForInput() && /CON: TTY\r\n/.test(t.m.text(0)), 200_000_000, "the chained CON");
  assert.deepEqual([t.word(6), t.m.read(t.m.sym("SVCBSY")), t.m.read(t.m.sym("SVCHEAD"))], [top, 0, 0]);
  t.finishInput();
  assert.equal(t.load((await svc()).file).carry, 0, "the guard is down");
});

test("function 47 from REMOVE keeps the service listed, and the chained line runs", async () => {
  const t = await machine();
  t.load((await svc({ V_CHR: 1, V_CHN: 1 })).file);
  t.prompt();
  const page = t.head();
  t.m.mark = t.m.output.length;
  t.m.type("UNLOAD\r");
  t.m.runUntil(() => t.m.waitingForInput() && /CON: TTY\r\n/.test(t.m.text(t.m.mark)), 200_000_000, "the chained CON");
  assert.deepEqual([t.m.read(t.m.sym("SVCBSY")), t.head()], [0, page]);
});

test("makeSvc finds an include whatever its case, as CP/M and TAS do: ABI.INC is abi.inc (B2)", async () => {
  assert.equal(onDisk(resolve(ROOT, "services"), "../SRC/ABI.INC"), resolve(ROOT, "src/abi.inc"));
  assert.equal(onDisk(resolve(ROOT, "services"), "../src/abi.inc"), resolve(ROOT, "src/abi.inc"), "an exact spelling as it is");
  const dir = mkdtempSync(resolve(ROOT, "build/svc-case-"));
  const text = readFileSync(resolve(ROOT, "test/programs/res.asm"), "utf8").replace("        ORG     $0100", `%INCLUDE "${relative(dir, resolve(ROOT, "src")).toUpperCase().replace(/\\/g, "/")}/ABI.INC"\n        ORG     $0100`);
  writeFileSync(resolve(dir, "res.asm"), text);
  const { file } = await makeSvc(resolve(dir, "res.asm"), { work: resolve(dir, "work") });
  assert.equal(file[0], 0x44, "built");
  rmSync(dir, { recursive: true });
});
