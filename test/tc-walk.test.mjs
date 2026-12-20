import { tecos } from "../tools/platform.mjs";
// KG-TC7: one session with Commander from the standard shell, on the
// LCD with matrix keys. Edit and save a file, mark a group, put another
// volume on the other panel, copy the group, rename, move and delete the
// copies, stop a batch with a key, reset and read every file back from the
// card, then run a program, return to it and quit to a working prompt.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, ctrl, data, enter, filesOf, hit, inEditor, launch, names, noteRow, panel, press, queueKey, quit, rows, state, tcCard, tcMachine, tcSym, textFile, type, waiting } from "./lib/tc.mjs";
const { withTransient } = await tecos("test/lib/transient.mjs");

const RET = Uint8Array.from([0x1e, 0x72, 0x0e, 0x02, 0xcd, 0x05, 0x00, 0xc9]); // prints r
const WORK = { "ONE.TXT": textFile("one\n"), "TWO.TXT": textFile("two\n"), "BIG.DAT": data(128 * 40, 3), "RET.COM": RET };
/** File A from the card holds B, in whole records. */
const same = (a, b) => a.length === Math.ceil(b.length / 128) * 128 && Buffer.from(a.subarray(0, b.length)).equals(Buffer.from(b));

/** Put panel N's cursor, the active one, on NAME. */
function to(m, n, name) {
  press(m, KEY.LEFT, KEY.CTRL);
  for (let i = 0; i < 40 && names(m, n)[panel(m, n).cursor] !== name; i += 1) press(m, KEY.DOWN);
  assert.equal(names(m, n)[panel(m, n).cursor], name, `${name} under the cursor`);
}

/** Mark each of LIST on the active panel N. */
function mark(m, n, list) {
  for (const name of list) {
    to(m, n, name);
    press(m, KEY.SPACE);
  }
  assert.deepEqual(state(m, n).marks.sort(), [...list].sort());
}

test("a session: edit, save, mark, change volume, copy, rename, move, delete, stop a batch, reset, run a program and quit", () => {
  const image = withTransient(tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry: "G1M", label: "WORK", mount: "B", files: WORK },
    { geometry: "G1M", label: "SPARE", mount: "C", files: {} },
  ]));
  const m = tcMachine(image);
  launch(m);
  assert.equal(rows(m)[3], "→A:SYSTEM     B:WORK");

  // Edit ONE.TXT on the right panel, save and return.
  press(m, KEY.TAB);
  to(m, 1, "ONE.TXT");
  press(m, KEY.EDIT, undefined, waiting);
  assert.ok(inEditor(m));
  type(m, "new\r");
  press(m, KEY.UP, KEY.SHIFT, waiting); // select "new" and "one"
  ctrl(m, "c");
  assert.equal(rows(m)[3], "Copied to TC.CLP".padEnd(20));
  press(m, KEY.ESC, undefined, waiting);
  type(m, "y", 2_000_000_000);
  press(m, KEY.ESC, undefined, waiting);
  assert.ok(!inEditor(m), "back in the panels");
  assert.equal(names(m, 1)[panel(m, 1).cursor], "ONE.TXT", "the cursor on the saved file");
  const edited = textFile("new\none\n", { pad: 0x1a }); // a save pads the record with 1Ah
  assert.ok(same(filesOf(image, "B")["ONE.TXT"], edited), "the edit on the card");

  // Mark the two texts, put SPARE on the left panel and copy the group to it.
  mark(m, 1, ["ONE.TXT", "TWO.TXT"]);
  press(m, KEY.TAB);
  hit(m, KEY.DRIVE);
  for (let i = 0; i < 6 && !rows(m).some((r) => r.startsWith("→C:SPARE")); i += 1) press(m, KEY.DOWN);
  hit(m, KEY.ENTER);
  assert.equal(rows(m)[3], "→C:SPARE      B:WORK");
  assert.deepEqual(state(m, 1).marks.sort(), ["ONE.TXT", "TWO.TXT"], "the other panel's marks kept");
  press(m, KEY.TAB);
  const first = tcSym("OPONE");
  queueKey(m, KEY.COPY);
  m.runUntil(() => (m.pumpInput(), m.pc === first), 100_000_000, "the copy's start");
  assert.deepEqual(rows(m), ["Copy 2 files".padEnd(20), "from B:WORK".padEnd(20), "to   C:SPARE".padEnd(20), "".padEnd(20)], "shown while it copies at once");
  m.runUntil(() => (m.pumpInput(), m.pending.length === 0 && waiting(m)), 2_000_000_000, "TC after the copy");
  assert.equal(rows(m)[3], noteRow("Copied", "2/2"));
  assert.ok(same(filesOf(image, "C")["ONE.TXT"], edited) && same(filesOf(image, "C")["TWO.TXT"], WORK["TWO.TXT"]), "both copies on SPARE");

  // On SPARE: rename one copy, move it back to WORK and delete the other.
  press(m, KEY.TAB);
  to(m, 0, "ONE.TXT");
  hit(m, KEY.RENAME);
  type(m, "\b\b\bbak");
  hit(m, KEY.ENTER);
  assert.equal(rows(m)[3], noteRow("Renamed"));
  assert.equal(names(m, 0)[panel(m, 0).cursor], "ONE.BAK");
  hit(m, KEY.MOVE);
  assert.equal(rows(m)[3], noteRow("Moved"));
  to(m, 0, "TWO.TXT");
  hit(m, KEY.DEL);
  assert.equal(rows(m)[3], "Y yes  N no".padEnd(20));
  hit(m, KEY.YES);
  assert.equal(rows(m)[3], noteRow("Deleted"));
  assert.deepEqual(Object.keys(filesOf(image, "C")), [], "SPARE empty again");
  assert.ok(same(filesOf(image, "B")["ONE.BAK"], edited), "the moved copy on WORK");

  // Copy three files from WORK and stop the batch with a key after the first.
  press(m, KEY.TAB);
  mark(m, 1, ["BIG.DAT", "ONE.TXT", "TWO.TXT"]);
  const kblast = m.sym("KBLAST"), did = tcSym("DID");
  queueKey(m, KEY.COPY);
  m.runUntil(() => (m.pumpInput(), m.pc === first), 100_000_000, "the batch's start");
  m.runUntil(() => m.read(did) === 1, 2_000_000_000, "the first copy");
  m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, true);
  m.runUntil(() => m.read(kblast) === KEY.ESC, 2_000_000_000, "Escape");
  m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, false);
  m.runUntil(() => (m.pumpInput(), waiting(m)), 2_000_000_000, "TC");
  assert.equal(rows(m)[3], noteRow("Cancelled", "1/3"));
  const left = state(m, 1).marks;
  assert.equal(left.length, 2, "the two files not copied stay marked");
  const done = ["BIG.DAT", "ONE.TXT", "TWO.TXT"].filter((n) => !left.includes(n));

  // Reset with Commander running: the card holds exactly what the session said.
  m.reset();
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
  const b = filesOf(image, "B"), c = filesOf(image, "C");
  assert.deepEqual(Object.keys(b).sort(), ["BIG.DAT", "ONE.BAK", "ONE.TXT", "RET.COM", "TC.CLP", "TWO.TXT"]);
  assert.equal(Buffer.from(b["TC.CLP"]).toString("latin1").split("\x1a")[0], "new\r\none\r\n", "the clipboard from the edit");
  assert.deepEqual(Object.keys(c), done, "one whole copy and no scratch file on SPARE");
  for (const [n, want] of Object.entries({ ...WORK, "ONE.TXT": edited, "ONE.BAK": edited })) assert.ok(same(b[n], want), `B:${n} byte for byte`);
  assert.ok(same(c[done[0]], b[done[0]]), `C:${done[0]} byte for byte`);

  // Start again on WORK and SPARE, read the saved text, run a program and return to it.
  launch(m, "CMDR B: C:");
  assert.equal(rows(m)[3], "→B:WORK      C:SPARE");
  to(m, 0, "ONE.TXT");
  press(m, KEY.VIEW, undefined, waiting);
  assert.deepEqual(rows(m).slice(0, 2), ["new".padEnd(20), "one".padEnd(20)]);
  press(m, KEY.ESC, undefined, waiting);
  to(m, 0, "RET.COM");
  const before = m.text(0).length;
  const from = m.cycles;
  press(m, KEY.ENTER, undefined, () => m.cycles - from > 2_000_000 && waiting(m));
  assert.match(m.text(before), /B:WORK>RET\.COM\r\nr\r\nB:WORK>A:CMDR B:RET\.COM C:\r\n$/);
  assert.equal(names(m, 0)[panel(m, 0).cursor], "RET.COM", "the cursor on the program");
  press(m, KEY.TAB);
  assert.equal(rows(m)[3], " B:WORK     →C:SPARE", "both volumes as they were");
  assert.deepEqual(names(m, 1), done, "the other panel lists SPARE");

  // Q leaves a prompt that still takes a line.
  quit(m);
  const at = m.text(0).length;
  enter(m, "ECHO still here");
  m.runUntil(() => /still here\r\n[A-P]:\w*>$/.test(m.text(at)), 100_000_000, "ECHO at the prompt");
  assert.deepEqual(m.violations, []);
});
