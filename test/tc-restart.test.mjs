// Commander's restart vectors, RST 1 to RST 5. The start copies them from the
// image to 0008h. A program may write there, and each way back into Commander
// has to leave them right: a program that returns, one that ends through 0000h,
// a service and a script that starts Commander again. RST 0, RST 6 and RST 7
// are never written. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import { KEY, bytes, launch, press, quit, rows, state, tcCard, tcMachine, tcSym, waiting } from "./lib/tc.mjs";
const { service } = await tecos("test/lib/fixtures.mjs");

// Fill 0008h to 002Fh with RST 0, then end.
const wipe = (...end) => Uint8Array.from([0x21, 0x08, 0x00, 0x11, 0x09, 0x00, 0x01, 0x27, 0x00, 0x36, 0xc7, 0xed, 0xb0, ...end]);
const script = Buffer.from("WIPE\r\nA:CMDR A: B:\r\n\x1a".padEnd(128, "\x1a"));

const slots = (m, from = 8, n = 0x28) => Array.from({ length: n }, (_, i) => m.read(from + i));
const LEN = tcSym("VECLEN");

function right(m, label) {
  assert.deepEqual(slots(m, 8, LEN), slots(m, tcSym("VECTAB"), LEN), `${label}: the vectors`);
  assert.deepEqual([m.read(8 + LEN), m.read(0x30)], [0, 0], `${label}: nothing past them, and RST 6 left alone`);
}

const name = (m) => rows(m).find((r) => r.startsWith(">"))?.slice(1, 13).trim();

/** The panel's keys, which pass through all five. */
function keys(m, label) {
  press(m, KEY.LEFT, KEY.CTRL);
  const first = name(m);
  press(m, KEY.DOWN);
  assert.notEqual(name(m), first, `${label}: Down`);
  press(m, KEY.SPACE);
  assert.equal(state(m, m.read(tcSym("ACTIVE"))).marks.length, 1, `${label}: Space`);
  press(m, KEY.ESC);
  press(m, KEY.UP);
  press(m, KEY.UP);
  assert.equal(name(m), first, `${label}: Up`);
}

test("the vectors are right at the start and after each way back into Commander", async () => {
  const m = tcMachine(tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: { "A1.TXT": bytes(128) } },
    { geometry: "G1M", label: "WORK", mount: "B", files: { "B1.TXT": bytes(128), "B2.TXT": bytes(256), "WIPE.COM": wipe(0xc9), "WIPE0.COM": wipe(0xc3, 0, 0), "RES.SVC": await service("res"), "WIPES.CMD": script } },
  ]));
  // The warm boot entry at 0000h, the debugger's RST 6 and the interrupt
  // vector are not a program's to write.
  const others = () => [slots(m, 0, 3), slots(m, 0x30, 8), slots(m, 0x38, 8)];
  const before = others();
  launch(m);
  assert.deepEqual(others(), before, "RST 0, RST 6 and RST 7 after the start");
  right(m, "the start");
  keys(m, "the start");
  for (const [file, wiped] of [["WIPE.COM", true], ["WIPE0.COM", true], ["RES.SVC", false], ["WIPES.CMD", true]]) {
    press(m, KEY.RIGHT);
    press(m, KEY.LEFT, KEY.CTRL);
    for (let i = 0; i < 10 && name(m) !== file; i += 1) press(m, KEY.DOWN);
    assert.equal(name(m), file);
    let seen = false;
    const step = m.step.bind(m), from = m.cycles;
    m.step = () => {
      if (m.read(8) === 0xc7 && m.read(0x2f) === 0xc7) seen = true;
      return step();
    };
    press(m, KEY.ENTER, undefined, () => m.cycles - from > 2_000_000 && waiting(m), 2_000_000_000);
    m.step = step;
    assert.equal(seen, wiped, `${file} wrote over them`);
    right(m, file);
    keys(m, file);
    assert.deepEqual(others(), before, `${file}: RST 0, RST 6 and RST 7`);
  }
  quit(m);
  assert.deepEqual(slots(m), Array.from({ length: 0x28 }, (_, i) => (i % 8 === 7 ? 0xc9 : 0)), "their defaults after F10");
  assert.deepEqual(others(), before, "RST 0, RST 6 and RST 7 after F10");
  assert.deepEqual(m.violations, []);
});
