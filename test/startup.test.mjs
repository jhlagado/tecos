// A:STARTUP.CMD at cold boot: the ROM runs every line, with or without
// SHELL.COM, the keypad's skip, and a card with VDP.SVC on boards with and
// without a VDP. The lines with no shell are tested at the end. Emulator
// evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { resolve } from "node:path";
import { makeSvc } from "../tools/lib/svc.mjs";
import { SHELL_COM } from "./lib/transient.mjs";
import { Machine } from "./lib/machine.mjs";
import { MARKS, ROOT, TEST_CLOCK, romFor, standardCard, startupFile, volume } from "./lib/fixtures.mjs";

/** A machine at reset with FILES on A:; with SHELL, SHELL.COM there and first in STARTUP.CMD. */
function start(files, { key = false, shell = false, rom, ...opts } = {}) {
  const image = standardCard();
  const a = volume(image, "A");
  a.write("HELLO.TXT", Buffer.from("hello\r\n\x1a", "latin1"));
  for (const [name, bytes] of Object.entries({ ...MARKS, ...files })) a.write(name, bytes);
  if (shell) {
    a.write("SHELL.COM", SHELL_COM);
    a.write("STARTUP.CMD", Buffer.concat([Buffer.from("SHELL.COM\r\n", "latin1"), Buffer.from(files["STARTUP.CMD"] ?? "\x1a")]));
  }
  if (rom) {
    const m = new Machine({ ...rom, sdImage: image, clock: TEST_CLOCK, ...opts });
    if (key) m.tec1g.applyKeySilent(0x01, true);
    return m;
  }
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, ...opts });
  if (key) m.tec1g.applyKeySilent(0x01, true);
  return m;
}

// Both entry paths execute the same position-independent input poll.
const keyBoot = await makeSvc(resolve(ROOT, "test/programs/keyboot.asm"), { work: resolve(ROOT, "build/svc") });
const keyBootCom = keyBoot.file.subarray(keyBoot.symbols.INIT, keyBoot.symbols.REMOVE);
const wordAt = (m, at) => m.read(at) | m.read(at + 1) << 8;

function promptInput(m) {
  const wait = m.sym(m.videoConsole() ? "CINMX" : "CINLP");
  m.runUntil(() => m.ready() && m.pc === wait, 100_000_000, "the prompt waiting for another key");
}

for (const [entry, matrix, cold] of [
  ["startup service", false, false],
  ["startup service", true, false],
  ["COM", false, false],
  ["COM", false, true],
]) {
  test(`${entry} with a buffered ${matrix ? "matrix" : "serial"} key at ${cold ? "cold reset" : "warm boot"}`, () => {
    const service = entry === "startup service";
    const files = service
      ? { "KEYBOOT.SVC": keyBoot.file, "STARTUP.CMD": startupFile("KEYBOOT.SVC") }
      : { "KEYBOOT.COM": keyBootCom };
    const m = start(files, { matrix, tms: matrix });
    if (!service) {
      promptInput(m);
      m.type("keyboot\r");
    }
    m.runUntil(() => m.pc === m.sym("FNSTAT"), 100_000_000, "KEYBOOT's BDOS 11 poll");
    const committedTop = wordAt(m, m.sym("PZTOP"));
    if (service) {
      assert.notEqual(m.read(m.sym("SVCBSY")), 0);
      assert.ok(wordAt(m, 6) < committedTop, "the service is staged for INIT");
    }
    if (matrix) {
      m.tec1g.applyMatrixKey(0, 0, true); // Shift+B
      m.tec1g.applyMatrixKey(4, 5, true);
    } else {
      m.tec1g.queueSerial([0x42]);
    }
    m.runUntil(() => m.pc === 0, 100_000_000, "the guest's jump to page zero");
    assert.equal(m.read(m.sym("PENDING")), 1);
    assert.equal(m.read(m.sym("PENDCHR")), 0x42);
    if (matrix) {
      m.tec1g.applyMatrixKey(4, 5, false);
      m.tec1g.applyMatrixKey(0, 0, false);
    }
    if (cold) m.reset();
    promptInput(m);
    assert.equal(wordAt(m, 6), committedTop);
    assert.equal(m.read(m.sym("SVCBSY")), 0);
    assert.equal(m.read(m.sym("SVCHEAD")), 0);
    assert.equal(m.read(m.sym("PENDING")), 0);
    assert.equal(m.read(m.sym("CMDLEN")), cold ? 0 : 1);
    if (cold) assert.equal(m.read(m.sym("PENDCHR")), 0);
    if (!cold) {
      assert.equal(m.read(m.sym("CMDBUF") + 2), 0x42);
      m.type(":\r");
      promptInput(m);
      assert.equal(m.read(4) & 15, 1, "the buffered B completed the drive command");
      assert.equal(m.read(m.sym("CMDLEN")), 0, "the key was consumed once");
    }
    assert.deepEqual(m.violations, []);
  });
}


/** Each line's output and BDOS calls from MLSKIP, where the CCP takes it, to the next MLREAD. */

/** A machine whose A:STARTUP.CMD record reads as a bad sector, run through up to 12 error keys. */

// --- The ROM's startup lines, with no shell ---------------------------------

