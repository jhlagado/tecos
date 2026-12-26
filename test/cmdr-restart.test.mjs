// Commander's restart vectors, RST 1 and RST 3 to RST 5. The start copies them
// from the image. A program may write there, and each way back into Commander
// has to leave them right: a program that returns, one that ends through 0000h,
// a service, a script that starts Commander again, and F10 with a new start.
// RST 0, RST 6 and RST 7 are never written, and nor is RST 2, which is MON3's:
// every write to 0010h to 0017h is watched with the instruction that made it.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, TC, bytes, ctrl, inEditor, launch, press, quit, screen, state, tcCard, tcSym, textFile, type, waiting } from "./lib/cmdr.mjs";
import { boot, service } from "./lib/fixtures.mjs";

// Fill 0008h to 002Fh with RST 0, then end.
const wipe = (...end) => Uint8Array.from([0x21, 0x08, 0x00, 0x11, 0x09, 0x00, 0x01, 0x27, 0x00, 0x36, 0xc7, 0xed, 0xb0, ...end]);
const script = Buffer.from("WIPE\r\nA:CMDR A: B:\r\n\x1a".padEnd(128, "\x1a"));

const slots = (m, from = 8, n = 0x28) => Array.from({ length: n }, (_, i) => m.read(from + i));
const LEN = tcSym("VECLEN"), LEN3 = tcSym("VEC3LEN");
const FOREIGN = [0xc3, 0x34, 0x12, 0xa1, 0xb2, 0x5c, 0x6d, 0x7e];

function right(m, label) {
  assert.deepEqual(slots(m, 8, LEN), slots(m, tcSym("VECTAB"), LEN), `${label}: RST 1`);
  assert.deepEqual(slots(m, 0x18, LEN3), slots(m, tcSym("VEC3TAB"), LEN3), `${label}: RST 3 to RST 5`);
  assert.deepEqual([m.read(8 + LEN), m.read(0x18 + LEN3), m.read(0x30)], [0, 0, 0], `${label}: nothing past them, and RST 6 left alone`);
  assert.deepEqual(slots(m, 0x10, 8), FOREIGN, `${label}: the handler at RST 2`);
}

/**
 * Watch 0010h to 0017h on M from here on. A foreign handler goes there as each
 * run of Commander starts, by the test and not the machine, and every write is
 * kept with the program counter that made it and what was loaded. Bad holds
 * each D7h Commander executes and each instruction that runs in the slot.
 */
function watch(m) {
  const t = { starts: 0, writes: [], bad: [] };
  const own = () => [0, 1, 2, 3, 4, 5, 6, 7].every((i) => m.read(0x100 + i) === TC.bytes[i]);
  const step = m.step.bind(m), { hardware } = m.cpu, { memWrite } = hardware;
  let at = 0;
  hardware.memWrite = (addr, value) => {
    if ((addr & 0xffff) >= 0x10 && (addr & 0xffff) < 0x18) t.writes.push({ addr: addr & 0xffff, pc: at, from: at >= 0xc000 ? "ROM" : own() ? "Commander" : "another program" });
    memWrite(addr, value);
  };
  m.step = () => {
    at = m.pc;
    if (at === 0x100 && own()) {
      t.starts += 1;
      FOREIGN.forEach((b, i) => m.write(0x10 + i, b));
    }
    if (at < 0xc000 && own() && (m.read(at) === 0xd7 || (at >= 0x10 && at < 0x18))) t.bad.push(at);
    return step();
  };
  return t;
}

const name = (m) => state(m, m.read(tcSym("ACTIVE"))).cursor;

/** The panel's keys, which pass through all four. */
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

for (const [display, o] of [["LCD", {}], ["VDP at 40", { tms: true, width: 40 }]]) if (display === "VDP at 40") test(`${display}: the vectors are right at the start and after each way back into Commander`, async () => {
  const m = boot(tcCard([
    { geometry: "G2M", label: "SYSTEM", mount: "A", files: { "A1.TXT": bytes(128) } },
    { geometry: "G2M", label: "WORK", mount: "B", files: { "B1.TXT": bytes(128), "B2.TXT": bytes(256), "NOTE.TXT": textFile("one\ntwo\nthree\n"), "WIPE.COM": wipe(0xc9), "WIPE0.COM": wipe(0xc3, 0, 0), "RES.SVC": await service("res"), "WIPES.CMD": script } },
  ]), { matrix: true, ...o });
  // The warm boot entry at 0000h, the debugger's RST 6 and the interrupt
  // vector are not a program's to write.
  const others = () => [slots(m, 0, 3), slots(m, 0x30, 8), slots(m, 0x38, 8)];
  const before = others();
  const slot2 = watch(m);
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
  // On B:, the editor, a save, Find, a copy and Help.
  press(m, KEY.RIGHT);
  press(m, KEY.LEFT, KEY.CTRL);
  for (let i = 0; i < 10 && name(m) !== "NOTE.TXT"; i += 1) press(m, KEY.DOWN);
  press(m, ...KEY.EDIT, waiting);
  assert.ok(inEditor(m));
  type(m, "x");
  press(m, KEY.DOWN, KEY.SHIFT, waiting);
  ctrl(m, "c");
  ctrl(m, "v");
  ctrl(m, "f");
  type(m, "two");
  press(m, KEY.ENTER, undefined, waiting);
  ctrl(m, "s");
  assert.ok(inEditor(m));
  assert.ok(screen(m).some((l) => l.includes("Saved")), screen(m).join("|"));
  press(m, KEY.ESC, undefined, waiting);
  assert.ok(!inEditor(m), screen(m).join("|"));
  press(m, ...KEY.INFO, waiting);
  press(m, KEY.ESC, undefined, waiting);
  press(m, KEY.ONE, KEY.FN, waiting);
  press(m, KEY.ESC, undefined, waiting);
  press(m, ...KEY.COPY, waiting, 2_000_000_000);
  right(m, "a session");
  quit(m);
  assert.deepEqual(slots(m), Array.from({ length: 0x28 }, (_, i) => (i % 8 === 7 ? 0xc9 : 0)), "their defaults after F10");
  assert.deepEqual(others(), before, "RST 0, RST 6 and RST 7 after F10");
  launch(m);
  right(m, "a new start");
  keys(m, "a new start");
  const by = {};
  for (const w of slot2.writes) {
    const k = `${w.from} at ${w.pc.toString(16)}h`;
    by[k] = (by[k] ?? 0) + 1;
  }
  console.log(`TC restart 0010h to 0017h: ${slot2.starts} starts, writes ${JSON.stringify(by)}`);
  assert.equal(slot2.starts, 6, "the start, a program, one through 0000h, a service, a script and a new start");
  assert.deepEqual(slot2.writes.filter((w) => w.from === "Commander"), [], "no write from Commander");
  assert.ok(slot2.writes.some((w) => w.from === "ROM") && slot2.writes.some((w) => w.from === "another program"), "the watch sees the warm boot's and WIPE.COM's");
  assert.deepEqual(slot2.bad, [], "no rst 10h, and nothing run there");
  assert.deepEqual(m.violations, []);
});
