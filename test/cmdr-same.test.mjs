// Commander's copy under a new name on one volume. With both panels showing
// one volume, F5 asks for a name in the field F2 uses, starting with the
// source's name, and copies the one marked file or the cursor's to it through
// the verified copy: NAME.$$$ written, checked and renamed. Both panels are
// read again and the active panel's cursor lands on the copy. Escape, the
// source's own name, a name on the volume, hidden or not, a bad or wildcard
// name, a read-only or protected drive and a full panel are refused with
// nothing written. A full directory or disk leaves the card's files as they
// were. F6 on one volume and F5 to the other volume behave as before. The
// prompt and the copy match the LCD on the GLCD, and TC's stack stays within
// its bound. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, data, filesOf, hit, launch, measure, names, noteRow, press, queueKey, quit, rows, state, tcCard, tcMachine, tcSym, textFile, type, waiting } from "./lib/cmdr.mjs";
import { volume } from "./lib/fixtures.mjs";

const A_TXT = textFile("alpha\nbeta\n");
const B_TXT = textFile("b\n");
const HID = textFile("hidden\n");
const BIG = data(300 * 128, 5);
const cost = (what, t) => console.log(`TC same cost ${what}: ${JSON.stringify({ cycles: t.cycles, reads: t.reads, writes: t.writes, bdos: t.bdos, sp: tcSym("STKTOP") - t.sp })}`);

/** SYSTEM on A: with CMDR.COM, WORK on B: with A.TXT, B.TXT, BIG.DAT, the SYS file HID.SYS and B_FILES, VOL the rest of B's description. */
function card(b = {}, { vol = {}, plain = false, geometry = "G1M" } = {}) {
  const files = plain ? b : { "A.TXT": A_TXT, "B.TXT": B_TXT, "BIG.DAT": BIG, "HID.SYS": { bytes: HID, system: true }, ...b };
  return tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
    { geometry, label: "WORK", mount: "B", files, ...vol },
  ]);
}

/**
 * F7 on the left panel picks B:, so both panels show WORK with the left one
 * active. Tab there and back reads the right panel, as a panel reads when
 * first shown.
 */
function bothB(m) {
  hit(m, KEY.DRIVE);
  hit(m, KEY.DOWN);
  hit(m, KEY.ENTER);
  press(m, KEY.TAB);
  press(m, KEY.TAB);
  assert.deepEqual(names(m, 0), names(m, 1), "both panels on B:");
}

/** A machine on IMAGE with TC started and both panels on B:. */
function onB(image) {
  const m = tcMachine(image);
  launch(m);
  bothB(m);
  return m;
}

/** The left panel's cursor to NAME. */
function to(m, name) {
  press(m, KEY.LEFT, KEY.CTRL);
  while (state(m, 0).cursor !== name) press(m, KEY.DOWN);
}

/**
 * Queue KEY and run until TC waits again with no key pending. A long copy
 * reads no keys, so the key goes up once Tecos has it.
 */
function op(m, key) {
  queueKey(m, key);
  m.runUntil(() => (m.pumpInput(), m.pending.length === 0 && waiting(m)), 2_000_000_000, `TC after ${JSON.stringify(key)}`);
}

const f5 = (m) => op(m, KEY.COPY);

/** F5 on the cursor's or marked file, its name replaced by NAME, then Enter: the costs. */
function copyAs(m, name, rub = 12) {
  f5(m);
  type(m, "\b".repeat(rub) + name);
  return measure(m, () => op(m, "\r"));
}

/** Every file on A: and B: as in BEFORE, and both volumes consistent. */
function same(image, before) {
  for (const d of ["A", "B"]) {
    assert.deepEqual(volume(image, d).verify(), [], `${d}: consistent`);
    assert.deepEqual(filesOf(image, d), filesOf(before, d), `${d}: every file and its bytes`);
  }
}

test("a full directory and a full disk refuse the copy with the card's files as before and no C.$$$", () => {
  const fill = Object.fromEntries(Array.from({ length: 253 }, (_, i) => [`F${i}.DAT`, new Uint8Array(1)]));
  const dir = card({ "A.TXT": A_TXT, "B.TXT": B_TXT, "HID.SYS": { bytes: HID, system: true }, ...fill }, { plain: true });
  const free = volume(card(), "B").freeBytes();
  const disk = card({ "FILL.DAT": new Uint8Array(free).fill(7) });
  assert.equal(volume(disk, "B").freeBytes(), 0, "no block free");
  for (const [image, want] of [[dir, "Dir full"], [disk, "Disk full"]]) {
    const before = image.slice();
    const m = onB(image);
    to(m, "A.TXT");
    const t = copyAs(m, "C.TXT");
    cost(want, t);
    assert.equal(rows(m)[3], noteRow(want), want);
    const b = filesOf(image, "B");
    assert.ok(!("C.$$$" in b) && !("C.TXT" in b), `${want}: no C.$$$ or C.TXT`);
    same(image, before);
    quit(m);
  }
});

/**
 * Copy NAME to COPY on one volume with block writes refused from the Nth,
 * then heal the card, quit and reset: every other file as before, the
 * scratch name only where row 2 names it and the copy only whole or split.
 */

