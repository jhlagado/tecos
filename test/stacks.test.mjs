// How deep each stack goes: the lowest address written in it, in the four
// runs that reach furthest of the many once measured. The BDOS's stack is
// deepest as CON VDP and CON GLCD load their services, the BIOS's when a
// volume written behind is flushed, and the CCP's and the worker's when a
// refused write fails a drive change. A keypad NMI is pressed whenever SP
// reaches a new low in a stack while 0066h holds RETN. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { Machine } from "./lib/machine.mjs";
import { createContainer } from "../tools/lib/container.mjs";
import { GLCD_SVC, VDP_SVC, TEST_CLOCK, program, romFor, volume } from "./lib/fixtures.mjs";
import { run, watch } from "./lib/census.mjs";
import { SHELL_COM } from "./lib/transient.mjs";

/** B: logged and written behind: its lines are flushed inside a directory write, and by warm boot after DIRTY. */
async function writeBehind() {
  const { rom, symbols } = romFor();
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G8M", label: "WORK", mount: "B" },
  ]);
  for (const n of ["dirty", "put"]) volume(image, "A").write(`${n.toUpperCase()}.COM`, (await program(n)).bytes);
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, highCapacity: true, tms: false, matrix: false });
  const depths = watch(m);
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  for (const line of ["B:\r", "A:PUT 4 S.COM\r", "A:DIRTY\r", "A:\r"]) run(m, line);
  assert.deepEqual(m.violations, []);
  return depths();
}

/**
 * A line such as CON VDP loading VDP.SVC, on a card with the display's files
 * and SHELL.COM, whose DIR and TYPE a line runs by name.
 */
async function deepPaths(lines, opts = { tms: true, matrix: true, glcd: true }, { files = {} } = {}) {
  const { rom, symbols } = romFor();
  const image = createContainer([{ geometry: "G1M", label: "SYSTEM", mount: "A" }]);
  const a = volume(image, "A");
  a.write("VDP.SVC", VDP_SVC);
  a.write("GLCD.SVC", GLCD_SVC);
  a.write("SHELL.COM", SHELL_COM);
  for (const [name, bytes] of Object.entries(files)) a.write(name, bytes);
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, highCapacity: true, tms: false, matrix: false, ...opts });
  const depths = watch(m);
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 200_000_000, "the first input request");
  for (const line of lines) (Array.isArray(line) ? run(m, ...line) : run(m, line));
  assert.deepEqual(m.violations, []);
  const row3 = String.fromCharCode(...m.tec1g.state.lcdCtrl.lcd.slice(60, 80)).trimEnd();
  return { ...depths(), conmod: m.read(m.sym("CONMOD")), row3, display: m.consoleDisplay() };
}

/** Bare CD's descriptor, changed-selection and failed-prerequisite paths. */
function recoveryRun(refusing = false) {
  const { rom, symbols } = romFor();
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G1M", label: "GAMES" },
  ], { drives: 4 });
  const main = symbols.get("MAINLOOP");
  volume(image, "A").write("WR.COM", Uint8Array.from([
    0x11, 0x5c, 0x00, 0x0e, 22, 0xcd, 0x05, 0x00, 0x06, 32,
    0xc5, 0x11, 0x5c, 0x00, 0x0e, 21, 0xcd, 0x05, 0x00, 0xc1, 0x10, 0xf4,
    0xc3, main & 0xff, main >> 8,
  ]));
  const m = new Machine({ rom, symbols, sdImage: image, clock: TEST_CLOCK, glcd: false });
  const depths = watch(m);
  m.runUntil(() => m.ready(), 200_000_000, "bare recovery prompt");
  run(m, "CD ?\r");
  if (refusing) {
    m.mark = m.output.length;
    m.type("WR W.DAT\r");
    m.runUntil(() => m.pc === main, 400_000_000, "WR's direct return");
    m.sd.commitWrite = () => {
      m.sd.writeState = null;
      m.sd.pendingResponse = [0x0d, 0xff];
      m.sd.delayBytes = 1;
    };
    m.runUntil(() => m.ready() && /\r\nA:SYSTEM>$/.test(m.text(m.mark)), 400_000_000, "pending-write refusal prompt");
  }
  run(m, "CD D:GAMES\r");
  const result = m.read(m.sym("PRGCODE")) | (m.read(m.sym("PRGCODE") + 1) << 8);
  assert.equal(result, refusing ? 0xff00 : 0);
  assert.equal(m.read(m.sym("DRVIDX") + 3), refusing ? 0 : 2);
  assert.match(m.text(m.mark), refusing ? /CD FAILED/ : /D:GAMES/);
  run(m, "CD D:\r");
  run(m, "CD A:SYSTEM\r");
  assert.deepEqual(m.violations, []);
  return depths();
}

test("each stack keeps a quarter of its reservation free, and no STKGUARD byte is written", async () => {
  const runs = {
    writeBehind: await writeBehind(),
    conVdp: await deepPaths(["CON VDP\r", "A:SHELL.COM DIR /W\r"]),
    conGlcd: await deepPaths(["CON GLCD\r", "A:SHELL.COM DIR /W\r"]),
    refused: recoveryRun(true),
  };
  const deepest = Object.fromEntries(["bdos", "ccp", "bios", "worker"].map((k) => [k, Math.max(...Object.values(runs).map((r) => r[k].deepest))]));
  console.log(JSON.stringify(deepest));
  assert.equal(runs.conVdp.display, "vdp", "CON VDP took the VDP");
  assert.equal(runs.conGlcd.display, "glcd", "CON GLCD took the GLCD");
  // Services may add SVCLIM (BDOS, BIOS, CCP) and an NMI two bytes (KE-173).
  const { rom, symbols } = romFor();
  for (const [i, k] of ["bdos", "bios", "ccp"].entries()) {
    const { reserved } = runs.refused[k], limit = rom[symbols.get("SVCLIM") - 0xc000 + i];
    assert.ok((deepest[k] + limit + 2) * 4 <= reserved * 3, `${k}: ${deepest[k]}, services' limit ${limit} and an NMI take more than three quarters of ${reserved}`);
  }
  assert.ok((deepest.worker + 12 + 2) * 4 <= runs.refused.worker.reserved * 3, "worker: with a BIOS hook and an NMI a quarter stays free");
});
