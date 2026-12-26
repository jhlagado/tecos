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
import { ROOT, boot, standardCard, volume } from "./lib/fixtures.mjs";
import { withTransient } from "./lib/transient.mjs";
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
  /** The registry's records, counted along REGHEAD's links. */
  const records = () => {
    let n = 0;
    for (let at = word(m.sym("REGHEAD")); at && n < 600; at = word(at)) n += 1;
    return n;
  };
  const head = () => m.read(m.sym("SVCHEAD")) << 8;
  const finishInput = () => {
    const receipt = completeInput(m);
    completions.push(receipt);
    return receipt;
  };
  return { m, word, poke, put, call, load, unload, prompt, warmBoot, continueWarm, find, records, head, directContext, finishInput, completions };
}

async function machine(opts = {}) {
  return bench(boot(standardCard(), opts), { direct: true });
}

const snapshot = (m) => Uint8Array.from({ length: 0xc000 }, (_, i) => m.read(i));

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

test("a chain of 255 records is taken and 256 is refused", async () => {
  const t = await machine();
  const r = t.load((await svc({ V_CHAIN: 1, CHAINB: 255, XTRA: 3400 })).file);
  assert.equal(r.carry, 0);
  assert.equal(t.records(), 255);
  const u = await machine();
  const s = u.load((await svc({ V_CHAIN: 1, CHAINB: 0, XTRA: 3400 })).file);
  assert.deepEqual([s.carry, s.rc], [1, 1]);
});

// KE-AR4: the registry, VDP.SVC's record with the other services', holds at
// most 256 records, all that TN_FIND walks; a service that would pass that is
// refused. Counted by walking REGHEAD's links.
// The ROM has no record since KD-485: the board's CON VDP startup line loads
// VDP.SVC, whose record, the first loaded, is the registry's last.
const vdpBoard = async () => bench(boot(standardCard(), { tms: true, matrix: true }), { direct: true });
function registry(t) {
  const names = [];
  for (let at = t.word(t.m.sym("REGHEAD")); at && names.length < 600; at = t.word(at)) names.push(String.fromCharCode(...Array.from({ length: 8 }, (_, k) => t.m.read(at + 2 + k))).trimEnd());
  return names;
}
const chain = (n) => svc({ V_CHAIN: 1, CHAINB: n, XTRA: 13 * n });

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
  if (refuses === 1) test(`cyclic registry rollback, REMOVE refusal ${refuses} (KE-AR13)`, async () => {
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

for (const [name, over] of [
  ["INIT fails cleanly", { V_FAIL: 1 }],
  ["a record outside the image", { V_WILD: 1 }],
  ["a link outside the image", { V_LINK: 1 }],
  ["a cyclic chain", { V_CYCLE: 1 }],
  ["an entry table outside the image", { V_TABLE: 1 }],
]) {
  if (name === "an entry table outside the image") test(`${name}: failed, and the state is as it was`, async () => {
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
  if (name === "a removal") test(`INIT calling ${name} is refused`, async () => {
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

test("a failed INIT's claimed RST 7 goes, even with a jump outside its pages, so a retry loads", async () => {
  const t = await machine();
  const r = t.load((await svc({ V_VEC: 1, V_VECX: 1, V_VECFL: 1, VECAT: 0x38, FLAGS: 0x81 })).file);
  assert.deepEqual([r.carry, r.rc], [1, 1]);
  assert.deepEqual(slot(t.m, 0x38), DEFAULT38);
  assert.equal(t.load((await svc({ V_VEC: 1, VECAT: 0x38, FLAGS: 0x81 })).file).carry, 0);
});


// Nothing a service needs lies below (0006h).
for (const opts of [{}, { tms: true, matrix: true }]) {
  test(`SH11 a program setting SP from (0006h) leaves SERVICES and UNLOAD working, ${opts.tms ? "VDP" : "serial"}`, async () => {
    const image = withTransient(standardCard()); // SERVICES is the shell's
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
      assert.match(m.screen().join("\n"), /TWO +\d+\s+ONE +\d+\s+VDP +3\s+A(:\S*)?>/, "the loaded two and VDP.SVC");
    } else assert.match(say("SERVICES"), /TWO +\d+\r\nONE +\d+\r\nA(:\S*)?>$/);
    assert.doesNotMatch(say("UNLOAD"), /UNLOAD\?/);
    assert.doesNotMatch(say("UNLOAD"), /UNLOAD\?/);
    say("KEEP.SVC");
    say("SMASH");
    assert.match(say("UNLOAD"), /UNLOAD\?/, "not removable, and refused as it should be");
    assert.deepEqual(m.violations, []);
  });
}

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
