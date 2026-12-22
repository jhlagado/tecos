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
import { tecos } from "../tools/platform.mjs";
import {
  KEY, TC, cardWrites, data, filesOf, hit, launch, measure, names, noteRow, panelRows, press, protect, queueKey, quit, reboot,
  rows, state, tcCard, tcMachine, tcSym, textFile, type, waiting,
} from "./lib/tc.mjs";
const { boot, volume } = await tecos("test/lib/fixtures.mjs");

const pad = (t) => t.padEnd(20);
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
const prompt = (src, typed = src) => [pad(`Copy ${src}`), pad(`to   ${typed}_`), pad("on   B:WORK"), pad("Enter yes  Esc no")];

/** The LCD as TC starts on the copy's file while F runs. */
function during(m, f) {
  const step = m.step.bind(m), at = tcSym("OPONE");
  let seen;
  m.step = () => {
    if (m.pc === at) seen ??= rows(m);
    return step();
  };
  try {
    f();
  } finally {
    m.step = step;
  }
  return seen;
}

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

test("F5 with both panels on B: asks for a name, copies A.TXT to C.TXT, lists it in both panels and keeps it after a reset", () => {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  to(m, "A.TXT");
  let sp = tcSym("STKTOP");
  sp = Math.min(sp, measure(m, () => f5(m)).sp);
  assert.deepEqual(rows(m), prompt("A.TXT"), "the prompt, the field holding the source's name");
  type(m, "\b\b\b\b\bc.txt");
  assert.deepEqual(rows(m), prompt("A.TXT", "C.TXT"));
  const t = measure(m, () => op(m, "\r"));
  sp = Math.min(sp, t.sp);
  cost("C.TXT from A.TXT", t);
  assert.equal(rows(m)[3], noteRow("Copied"));
  assert.equal(t.bdos[23], 1, "one rename: C.$$$ to C.TXT");
  const b = filesOf(image, "B");
  assert.ok(b["C.TXT"].equals(Buffer.from(A_TXT)), "A.TXT's exact bytes");
  assert.ok(!("C.$$$" in b), "no scratch name left");
  const { "C.TXT": made, ...rest } = b;
  assert.deepEqual(rest, filesOf(before, "B"), "B:'s other files as before");
  assert.deepEqual(filesOf(image, "A"), filesOf(before, "A"), "A:'s files as before");
  for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), [], `${d}: consistent`);
  assert.ok(names(m, 0).includes("C.TXT") && names(m, 1).includes("C.TXT"), "both panels list C.TXT");
  assert.equal(state(m, 0).cursor, "C.TXT", "the active panel's cursor on the copy");
  assert.ok(sp >= tcSym("STKBASE"), `TC's stack: ${tcSym("STKTOP") - sp} of 64 bytes`);
  console.log(`the LCD: TC's stack ${tcSym("STKTOP") - sp} of 64`);

  // After F10 and a reset Commander lists C.TXT with the same bytes.
  quit(m);
  reboot(m);
  press(m, KEY.TAB);
  assert.ok(names(m, 1).includes("C.TXT"), "listed after a reset");
  assert.ok(filesOf(image, "B")["C.TXT"].equals(Buffer.from(A_TXT)), "the same bytes after a reset");
});

test("BIG.DAT copies to BIG2.DAT with its exact bytes across extents", () => {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  to(m, "BIG.DAT");
  let t;
  const shown = during(m, () => (t = copyAs(m, "BIG2.DAT")));
  assert.deepEqual(shown, [pad("Copy BIG.DAT"), pad("from B:WORK"), pad("to   B:WORK"), pad("")], "the copy screen while it runs");
  cost("BIG2.DAT from BIG.DAT, 300 records", t);
  assert.ok(tcSym("STKTOP") - t.sp <= 64, "within TC's stack");
  assert.equal(rows(m)[3], noteRow("Copied"));
  assert.equal(t.bdos[21], 300, "one write a record");
  const b = filesOf(image, "B");
  assert.ok(b["BIG2.DAT"].equals(Buffer.from(BIG)), "BIG.DAT's 300 records");
  assert.ok(volume(image, "B").find("BIG2.DAT").entries.length > 1, "more than one extent");
  assert.ok(!("BIG2.$$$" in b));
  const { "BIG2.DAT": made, ...rest } = b;
  assert.deepEqual(rest, filesOf(before, "B"));
  assert.equal(state(m, 0).cursor, "BIG2.DAT");
  assert.deepEqual(volume(image, "B").verify(), []);
});

test("one marked file is the source wherever the cursor is and loses its mark, and two marks give Many marks", () => {
  const image = card();
  const m = onB(image);
  to(m, "B.TXT");
  press(m, KEY.SPACE); // B.TXT marked
  to(m, "A.TXT");
  f5(m);
  assert.deepEqual(rows(m), prompt("B.TXT"), "the marked file, not the cursor's");
  type(m, "\b\b\b\b\bD.TXT");
  op(m, "\r");
  assert.equal(rows(m)[3], noteRow("Copied"));
  assert.ok(filesOf(image, "B")["D.TXT"].equals(Buffer.from(B_TXT)), "B.TXT's bytes");
  assert.deepEqual(state(m, 0), { marks: [], cursor: "D.TXT" }, "the mark gone, the cursor on the copy");

  const before = image.slice();
  const w = cardWrites(m);
  to(m, "A.TXT");
  press(m, KEY.SPACE);
  press(m, KEY.SPACE); // A.TXT and the next marked
  f5(m);
  assert.equal(rows(m)[3], noteRow("Many marks"));
  assert.equal(state(m, 0).marks.length, 2, "both marks kept");
  assert.equal(w.blocks.length, 0, "no block written");
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
});

test("Escape, the same name, existing, hidden and bad names, read-only drives and a full panel are refused with nothing written", () => {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  to(m, "A.TXT");
  const was = { left: state(m, 0), right: state(m, 1) };
  const w = cardWrites(m);
  let sp = tcSym("STKTOP");
  const check = (what, want) => {
    assert.equal(rows(m)[3], noteRow(want), what);
    assert.equal(w.blocks.length, 0, `${what}: no block written`);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)), `${what}: the card's image`);
    assert.deepEqual({ left: state(m, 0), right: state(m, 1) }, was, `${what}: both panels`);
  };
  f5(m);
  sp = Math.min(sp, measure(m, () => press(m, KEY.ESC, undefined, waiting)).sp);
  check("Escape", "Cancelled");
  f5(m);
  sp = Math.min(sp, measure(m, () => op(m, "\r")).sp);
  check("the unchanged name", "Same file");
  for (const [want, name] of [["Exists", "B.TXT"], ["Exists", "HID.SYS"], ["Bad name", "A?.TXT"], ["Bad name", "*.TXT"], ["Bad name", ""]]) {
    sp = Math.min(sp, copyAs(m, name).sp);
    check(JSON.stringify(name), want);
  }
  quit(m);

  for (const [what, vol, soft] of [["a read-only volume", { readOnly: true }], ["BDOS 28", {}, true]]) {
    const image = card({}, { vol });
    const before = image.slice();
    const m = tcMachine(image);
    if (soft) protect(m, 1);
    else launch(m);
    bothB(m);
    to(m, "A.TXT");
    const w = cardWrites(m);
    sp = Math.min(sp, copyAs(m, "N.TXT").sp);
    assert.equal(rows(m)[3], noteRow("Read-only"), what);
    assert.equal(w.blocks.length, 0, what);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)), what);
  }

  const many = Object.fromEntries(Array.from({ length: 512 }, (_, i) => [`${i}.DAT`, new Uint8Array(0)]));
  const full = card(many, { plain: true, geometry: "G8M" });
  const was512 = full.slice();
  const f = onB(full);
  assert.equal(names(f, 0).length, 512);
  const fw = cardWrites(f);
  sp = Math.min(sp, copyAs(f, "N.DAT").sp);
  assert.equal(rows(f)[3], noteRow("Panel full"));
  assert.equal(fw.blocks.length, 0);
  assert.ok(Buffer.from(full).equals(Buffer.from(was512)));
  assert.ok(sp >= tcSym("STKBASE"), `TC's stack on refusals: ${tcSym("STKTOP") - sp} of 64 bytes`);
  console.log(`refusals: TC's stack ${tcSym("STKTOP") - sp} of 64`);
});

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

test("an existing C.$$$ and a source X.$$$ give Exists with nothing written, and A.TXT copies to A.$$$", () => {
  for (const [extra, src, dst] of [[{ "C.$$$": B_TXT }, "A.TXT", "C.TXT"], [{ "X.$$$": B_TXT }, "X.$$$", "X.TXT"]]) {
    const image = card(extra);
    const before = image.slice();
    const m = onB(image);
    to(m, src);
    const w = cardWrites(m);
    copyAs(m, dst);
    assert.equal(rows(m)[3], noteRow("Exists"), `${src} to ${dst}`);
    assert.equal(w.blocks.length, 0, `${src} to ${dst}: no block written`);
    assert.ok(Buffer.from(image).equals(Buffer.from(before)), `${src} to ${dst}: the card's image`);
  }
  const image = card();
  const before = image.slice();
  const m = onB(image);
  to(m, "A.TXT");
  copyAs(m, "A.$$$");
  assert.equal(rows(m)[3], noteRow("Copied"));
  const { "A.$$$": made, ...rest } = filesOf(image, "B");
  assert.ok(made.equals(Buffer.from(A_TXT)), "A.TXT's exact bytes");
  assert.deepEqual(rest, filesOf(before, "B"), "no A.$$0 left, the rest as before");
  assert.equal(state(m, 0).cursor, "A.$$$");
});

/**
 * Copy NAME to COPY on one volume with block writes refused from the Nth,
 * then heal the card, quit and reset: every other file as before, the
 * scratch name only where row 2 names it and the copy only whole or split.
 */
function refused(name, copy, n) {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  to(m, name);
  const w = cardWrites(m, n);
  const t = copyAs(m, copy);
  assert.ok(tcSym("STKTOP") - t.sp <= 64, `write ${n}: TC's stack ${tcSym("STKTOP") - t.sp} of 64 bytes`);
  const shown = rows(m);
  const scratch = `${copy.split(".")[0]}.$$$`;
  w.heal();
  quit(m); // the warm boot retries what the card refused
  m.reset();
  m.runUntil(() => m.ready(), 400_000_000, "the prompt after a reset");
  const b = filesOf(image, "B");
  const { [copy]: made, [scratch]: left, ...rest } = b;
  assert.deepEqual(rest, filesOf(before, "B"), `write ${n}: B:'s other files, the source too`);
  assert.deepEqual(filesOf(image, "A"), filesOf(before, "A"), `write ${n}: A:'s files`);
  for (const d of ["A", "B"]) assert.deepEqual(volume(image, d).verify(), [], `write ${n}: ${d} consistent`);
  const check = shown[2].startsWith(`Check B:${scratch}`);
  if (!check) assert.equal(!!left, shown[2].startsWith(`Left  B:${scratch}`), `write ${n}: ${scratch} as row 2 says`);
  const split = shown[3] === noteRow("Split name");
  if (made && !split) assert.ok(made.equals(b[name]), `write ${n}: ${copy} whole`);
  return `${n}:${shown[3].trim()}${left ? "+left" : ""}${made ? "+copy" : ""} sp ${tcSym("STKTOP") - t.sp}`;
}

test("with block writes refused from each write the source and every other file stay, and a scratch name stays only where named", () => {
  const clean = refused("A.TXT", "C.TXT", Infinity);
  assert.match(clean, /^Infinity:Copied\+copy /);
  const image = card();
  const m = onB(image);
  to(m, "A.TXT");
  const w = cardWrites(m);
  copyAs(m, "C.TXT");
  quit(m);
  const out = [];
  for (let n = 0; n < w.blocks.length; n += 1) out.push(refused("A.TXT", "C.TXT", n));
  console.log(`TC same refusal outcomes, A.TXT: ${out.join(", ")}`);
  assert.ok(out.some((o) => !o.includes("+left") && !o.includes("+copy")), "a refusal that leaves nothing");
});

test("F6 on one volume still says Same file, and F5 to the other volume copies under the same name", () => {
  const image = card();
  const before = image.slice();
  const m = onB(image);
  to(m, "A.TXT");
  const w = cardWrites(m);
  op(m, KEY.MOVE);
  assert.equal(rows(m)[3], noteRow("Same file"), "F6 on one volume");
  assert.equal(w.blocks.length, 0);
  assert.ok(Buffer.from(image).equals(Buffer.from(before)));
  quit(m);

  const n = tcMachine(image);
  launch(n);
  press(n, KEY.TAB); // B: active, A: the other panel
  press(n, KEY.LEFT, KEY.CTRL);
  while (state(n, 1).cursor !== "A.TXT") press(n, KEY.DOWN);
  f5(n);
  assert.equal(rows(n)[3], noteRow("Copied"), "no prompt to another volume");
  assert.ok(filesOf(image, "A")["A.TXT"].equals(Buffer.from(A_TXT)), "A:A.TXT");
  assert.ok(names(n, 0).includes("A.TXT"), "the other panel lists it");
  assert.equal(state(n, 1).cursor, "A.TXT", "the active cursor kept");
  assert.deepEqual(filesOf(image, "B"), filesOf(before, "B"), "B: as before");
});

test("on the GLCD the prompt and the copy match the LCD, and the cards match", () => {
  const files = (extra) => tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: extra },
    { geometry: "G1M", label: "WORK", mount: "B", files: { "A.TXT": A_TXT, "B.TXT": B_TXT, "HID.SYS": { bytes: HID, system: true } } },
  ]);
  const lcd = boot(files({ "CMDR.COM": TC.bytes, "GLCD.SVC": new Uint8Array(1024), "STARTUP.CMD": textFile("") }), { matrix: true });
  const term = boot(files({}), { matrix: true, display: "glcd" });
  const aBefore = [lcd, term].map((m) => filesOf(m.sdImage, "A"));
  let steps = 0, sp = tcSym("STKTOP");
  const plain = (b) => (b < 8 ? "^v*.>.*."[b] : b < 0x20 || b >= 0x80 ? "." : b === 0x7e ? ">" : b === 0x7f ? "<" : String.fromCharCode(b));
  const both = (label, f) => {
    f(lcd);
    const t = measure(term, () => f(term));
    sp = Math.min(sp, t.sp);
    steps += 1;
    const cells = lcd.tec1g.state.lcdCtrl.lcd;
    if (rows(lcd).map((l) => l.trimEnd()).join("\n") === panelRows(lcd).join("\n")) {
      // The LCD shows its panel: the GLCD shows its whole panel.
      assert.deepEqual(term.glcdScreen(21, 8).map((l) => l.trimEnd()), panelRows(term), label);
      return;
    }
    const want = [0, 1, 2, 3].map((r) => Array.from(cells.slice(r * 20, r * 20 + 20), plain).join("").trimEnd());
    assert.deepEqual(term.glcdScreen(21, 8).slice(0, 4).map((l) => l.slice(0, 20)), want, label);
  };
  both("start", (m) => launch(m));
  both("F7", (m) => hit(m, KEY.DRIVE));
  both("Down", (m) => hit(m, KEY.DOWN));
  both("Enter", (m) => hit(m, KEY.ENTER));
  both("Tab", (m) => press(m, KEY.TAB, undefined, waiting));
  both("Tab back", (m) => press(m, KEY.TAB, undefined, waiting));
  both("F5", (m) => f5(m));
  assert.deepEqual(rows(lcd), prompt("A.TXT"));
  for (const ch of "\b\b\b\b\bc.txt") both(`typed ${JSON.stringify(ch)}`, (m) => type(m, ch));
  both("Enter", (m) => op(m, "\r"));
  assert.equal(rows(lcd)[3], noteRow("Copied"));
  assert.equal(state(term, 0).cursor, "C.TXT");
  assert.deepEqual(filesOf(term.sdImage, "B"), filesOf(lcd.sdImage, "B"), "the cards' B: files");
  assert.deepEqual([lcd, term].map((m) => filesOf(m.sdImage, "A")), aBefore, "each card's A: files as before");
  assert.ok(filesOf(term.sdImage, "B")["C.TXT"].equals(Buffer.from(A_TXT)));
  assert.ok(steps > 12, `${steps} screens compared`);
  assert.ok(sp >= tcSym("STKBASE"), `TC's stack: ${tcSym("STKTOP") - sp} of 64 bytes`);
  console.log(`the GLCD: TC's stack ${tcSym("STKTOP") - sp} of 64`);
});
