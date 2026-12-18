import assert from "node:assert/strict";
import { test } from "node:test";
import { resolve } from "node:path";
import { makeSvc } from "../tools/lib/svc.mjs";
import { ROOT, program } from "./lib/fixtures.mjs";
import { card, machine, runFor, runTo, word } from "./lib/mon3.mjs";

// The resident in the key path is test/programs/keywatch.asm, which hooks
// the RAM BIOS CONST and CONIN as a debugger does and counts their calls.
// The card's debugger, LIVE, debugs a project it builds itself and cannot
// be put under this fixture's read.
const watch = await makeSvc(resolve(ROOT, "test/programs/keywatch.asm"), { work: resolve(ROOT, "build/svc") });

const fixture = await program("bdosline");
const { BEFORE, AFTER, RETURNS, LOWGUARD, LINEBUF, HIGHGRD, DONE, DMABUF } = fixture.symbols;

function setKey(m, key, down) {
  m.tec1g.applyMatrixKey(key >> 3, key & 7, down);
}

function press(m, key, shifted = false) {
  if (shifted) setKey(m, 0, true);
  setKey(m, key, true);
  runFor(m, 100_000);
  setKey(m, key, false);
  if (shifted) setKey(m, 0, false);
  runFor(m, 100_000);
}

function readLine({ leak = false, resident = false } = {}) {
  const files = { "BDOSLINE.COM": fixture.bytes };
  if (resident) files["KEYWATCH.SVC"] = watch.file;
  const m = machine(card(files), { tms: true, matrix: true });
  const counts = () => {
    const page = m.read(m.sym("SVCHEAD")) << 8;
    return { stats: word(m, page + watch.symbols.STATS), reads: word(m, page + watch.symbols.READS) };
  };
  if (resident) {
    m.type("KEYWATCH.SVC\r");
    m.runUntil(() => m.ready() && m.read(m.sym("SVCHEAD")) !== 0, 45_000_000, "the resident installed");
  }
  m.type("BDOSLINE\r");
  m.runUntil(() => m.lineBuf === LINEBUF && m.waitingForInput(),
    45_000_000, "fixture's matrix input wait");
  press(m, 0x24, true); // A
  press(m, 0x25, true); // B
  assert.match(m.text(), /AB$/);
  const readState = () => ({
    callerStack: word(m, m.sym("OLDSP")),
    parameter: word(m, m.sym("PARAM")),
    dma: word(m, m.sym("CURDMA")),
    cursor: m.read(m.sym("LINPOS")),
    count: m.read(LINEBUF + 1),
    bytes: [m.read(LINEBUF + 2), m.read(LINEBUF + 3)],
    depth: m.read(m.sym("HKDEP")),
  });
  const pending = readState();
  assert.equal(pending.dma, DMABUF);
  assert.equal(pending.parameter, LINEBUF);
  assert.equal(pending.count, 2);
  assert.deepEqual(pending.bytes, [0x41, 0x42]);
  assert.equal(m.read(RETURNS), 0, "BDOS is still reading the line");
  if (resident) {
    const before = counts();
    setKey(m, 1, true); // Ctrl
    setKey(m, 12, true); // Esc: a debugger's break chord
    runFor(m, 400_000);
    setKey(m, 12, false);
    setKey(m, 1, false);
    runFor(m, 100_000);
    const after = counts();
    assert.ok(after.reads > before.reads, "the chord reaches the resident's CONIN hook");
    assert.deepEqual(readState(), pending, "the interrupted line and its BDOS call state survive Ctrl+Esc");
    assert.equal(m.read(RETURNS), 0, "the line is still being read");
  }
  if (leak) press(m, 0x3b, true); // X, an intentionally leaked debugger key
  press(m, 0x26, true); // C
  press(m, 0x0a); // Return
  runTo(m, DONE);
  assert.equal(word(m, BEFORE), word(m, AFTER), "the read restores SP");
  assert.equal(m.read(RETURNS), 1);
  assert.equal(word(m, m.sym("CURDMA")), DMABUF, "the caller's DMA survives");
  assert.equal(m.read(m.sym("HKDEP")), 0, "the original call leaves BDOS once");
  assert.equal(m.read(LOWGUARD), 0xa5);
  assert.equal(m.read(HIGHGRD), 0x5a);
  const length = m.read(LINEBUF + 1);
  return String.fromCharCode(...Array.from({ length }, (_, i) => m.read(LINEBUF + 2 + i)));
}

test("the uninterrupted matrix input control returns ABC once", () => {
  assert.equal(readLine(), "ABC");
});

test("the line comparison detects an extra matrix keystroke", () => {
  assert.equal(readLine({ leak: true }), "ABXC");
});

test("a resident in the key path leaves a pending BDOS read alone, Ctrl+Esc included", () => {
  assert.equal(readLine({ resident: true }), "ABC");
});
