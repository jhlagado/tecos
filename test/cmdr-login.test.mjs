// A drive half logged in: the BDOS marks a drive logged in before it reads the
// directory, so a card read that fails part way leaves used blocks free and a
// later copy or save takes them. Commander resets that drive before the next
// key, whichever call logged it in. Each path that once did not is run here to
// the write that did the damage, with every old file compared after it. Then
// each key that can log a drive in has its first reads refused in turn, and no
// drive may be left logged in with a used block free.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, TC, ctrl, failReads, filesOf, hit, inEditor, launch, names, press, screen, shiftF4, state, tcCard, tcSym, textFile, type, waiting } from "./lib/cmdr.mjs";
import { createContainer } from "../tools/lib/container.mjs";
import { boot, volume } from "./lib/fixtures.mjs";

const DISPLAYS = { LCD: {}, GLCD: { display: "glcd" }, "VDP at 40": { tms: true, width: 40 } };
const data = (seed, n) => Uint8Array.from({ length: n }, (_, i) => (seed * 37 + i * 7 + (i >> 7)) & 0xff);
const old = (n) => Object.fromEntries(Array.from({ length: n }, (_, i) => [`OLD${String(i).padStart(2, "0")}.DAT`, data(i, 4096)]));
const NEW = data(99, 40960);
const A = (files) => ({ geometry: "G8M", label: "SYSTEM", mount: "A", files });
const B = (files) => ({ geometry: "G8M", label: "WORK", mount: "B", files });
const key = (m, k, mod) => press(m, k, mod, waiting, 4_000_000_000);
const logged = (m, d) => (m.read(m.sym("LOGINV")) >> d) & 1;
const active = (m) => m.read(tcSym("ACTIVE"));
const shows = (m, text) => screen(m).some((l) => l.includes(text));

function to(m, name) {
  for (let i = 0; i < 99 && state(m, active(m)).cursor !== name; i += 1) key(m, KEY.DOWN);
  assert.equal(state(m, active(m)).cursor, name);
}

/** NEW.DAT copied from the active panel, then every file of volume V that was there BEFORE the same. */
function copyNew(m, v, before) {
  to(m, "NEW.DAT");
  hit(m, KEY.COPY);
  assert.ok(shows(m, "Copied"), screen(m).join("|"));
  same(m, v, before);
  assert.ok(filesOf(m.sdImage, v)["NEW.DAT"].equals(NEW), "the copy");
}

function same(m, v, before, but = []) {
  const now = filesOf(m.sdImage, v);
  const bad = Object.keys(before).filter((n) => !but.includes(n) && !(now[n] && before[n].equals(now[n])));
  assert.deepEqual(bad, [], `${v}: files damaged, of ${Object.keys(before).length}`);
}

/** A card with every drive taken and SPARE on none, and Commander on it from B:. */
function full(o = {}) {
  const vols = [
    A({ "NEW.DAT": NEW }),
    B({ "W.TXT": textFile("w\n") }),
    { geometry: "G1M", label: "GAMES", mount: "C", files: {} },
    { geometry: "G1M", label: "TOOLS", mount: "D", files: {} },
    { geometry: "G8M", label: "SPARE", files: old(40) },
  ];
  const image = createContainer(vols.map(({ files, ...v }) => v), { drives: 4 });
  for (const v of vols) for (const [n, d] of Object.entries(v.files)) volume(image, v.label).write(n, d);
  volume(image, "SYSTEM").write("CMDR.COM", TC.bytes);
  const m = boot(image, { matrix: true, ...o });
  m.typeMatrix("B:\r");
  m.runUntil(() => m.ready() && m.read(4) % 16 === 1, 400_000_000, "B>");
  launch(m, "A:CMDR B: A:");
  assert.equal(m.read(m.sym("DEFDRV")), 1, "B: is the BDOS's current drive");
  return m;
}

for (const [display, o] of Object.entries(DISPLAYS)) {
  test(`${display}: a read that fails as F7's mount logs the current drive in, then a copy to it`, () => {
    const m = full(o), before = filesOf(m.sdImage, "SPARE");
    key(m, ...KEY.DRIVE);
    key(m, KEY.RIGHT, KEY.CTRL);
    key(m, KEY.ENTER);
    assert.ok(shows(m, "Replace B:"), screen(m).join("|"));
    // The second read of the login that follows the mount.
    let inside = false, armed = false, n = 0;
    const at = tcSym("MOUNT"), login = m.sym("LOGIN"), step = m.step.bind(m);
    m.step = () => {
      if (m.pc === at) inside = true;
      if (inside && m.pc === login) armed = true;
      return step();
    };
    const bad = failReads(m, () => armed && ++n === 2);
    key(m, KEY.ENTER);
    bad.heal();
    m.step = step;
    assert.equal(bad.failed, 1, "one read failed");
    const listed = names(m, 0).length;
    key(m, KEY.TAB);
    copyNew(m, "SPARE", before);
    assert.equal(listed, 40, "every file listed after the mount");
  });

  /** F7 to SPARE on B:, with each read refused from the mount's login on: all of them, or only a login's. */
  const unread = (m, all) => {
    key(m, ...KEY.DRIVE);
    key(m, KEY.RIGHT, KEY.CTRL);
    key(m, KEY.ENTER);
    let inside = false, armed = false, mounts = 0;
    const at = tcSym("MOUNT"), service = tcSym("SVCIX"), login = m.sym("LOGIN"), step = m.step.bind(m);
    m.step = () => {
      if (m.pc === at) inside = ++mounts > 0;
      if (inside && m.pc === login) armed = true;
      if (!all && m.pc === service) armed = false;
      return step();
    };
    const bad = failReads(m, () => armed);
    key(m, KEY.ENTER);
    bad.heal();
    m.step = step;
    assert.ok(bad.failed > 0, "reads failed");
    assert.equal(mounts, 1, "mounted once");
  };
  const label = (m) => String.fromCharCode(...Array.from({ length: 11 }, (_, i) => m.read(tcSym("PAN0") + tcSym("PLBL") + i))).trim();

  test(`${display}: a volume F7 mounts and cannot read is the panel's, with Read error, and reads on the next try`, () => {
    const m = full(o), before = { SPARE: filesOf(m.sdImage, "SPARE"), WORK: filesOf(m.sdImage, "WORK") };
    unread(m, false);
    assert.ok(shows(m, "Read error"), screen(m).join("|"));
    assert.equal(label(m), "SPARE", "the panel is the new volume's");
    assert.deepEqual(names(m, 0), []);
    key(m, KEY.TAB);
    key(m, KEY.TAB);
    assert.equal(names(m, 0).length, 40, "read by the next key that shows it");
    key(m, KEY.TAB);
    copyNew(m, "SPARE", before.SPARE);
    same(m, "WORK", before.WORK);
  });

  test(`${display}: F7 with every read refused from the mount on says Not mapped, a copy there is refused and F7 again shows the volume`, () => {
    const m = full(o), before = { SPARE: filesOf(m.sdImage, "SPARE"), WORK: filesOf(m.sdImage, "WORK") };
    unread(m, true);
    assert.ok(shows(m, "Not mapped"), screen(m).join("|"));
    assert.equal(label(m), "WORK", "the panel keeps its volume");
    key(m, KEY.TAB);
    to(m, "NEW.DAT");
    hit(m, KEY.COPY);
    assert.ok(shows(m, "Changed"), screen(m).join("|"));
    for (const v of ["SPARE", "WORK"]) {
      same(m, v, before[v]);
      assert.deepEqual(Object.keys(filesOf(m.sdImage, v)), Object.keys(before[v]), `${v}: nothing copied`);
    }
    key(m, KEY.ESC);
    key(m, KEY.TAB);
    key(m, ...KEY.DRIVE);
    key(m, KEY.RIGHT, KEY.CTRL);
    key(m, KEY.ENTER);
    assert.equal(label(m), "SPARE");
    assert.equal(names(m, 0).length, 40, "every file listed");
    key(m, KEY.TAB);
    copyNew(m, "SPARE", before.SPARE);
    same(m, "WORK", before.WORK);
  });

  test(`${display}: a copy on one volume whose reads fail up to its note, then a copy to that volume`, () => {
    const m = boot(tcCard([A({ "NEW.DAT": NEW }), B({ "BIG.DAT": data(7, 60000), ...old(40) })]), { matrix: true, ...o });
    launch(m, "CMDR B: B:");
    to(m, "BIG.DAT");
    const before = filesOf(m.sdImage, "B");
    hit(m, KEY.COPY);
    type(m, `${"\b".repeat(12)}C.DAT`);
    // Every read from the 380th record.
    let records = 0;
    const at = tcSym("MARCH"), step = m.step.bind(m);
    m.step = () => {
      if (m.pc === at) records += 1;
      return step();
    };
    const bad = failReads(m, () => records >= 380);
    hit(m, KEY.ENTER);
    bad.heal();
    m.step = step;
    assert.ok(bad.failed > 0, "reads failed");
    assert.ok(shows(m, "Read error"), screen(m).join("|"));
    key(m, ...KEY.DRIVE);
    key(m, KEY.LEFT, KEY.CTRL);
    key(m, KEY.ENTER);
    copyNew(m, "B", before);
  });
}

// A.TXT on B: open in the editor, too long for its lines to fit the clipboard's
// first extent, with a free slot among the first 16 entries.
const LINES = Array.from({ length: 900 }, (_, i) => `line ${String(i).padStart(4, "0")} text`).join("\n");
const card = () => {
  const image = tcCard([A({ "NEW.DAT": NEW }), B({ "A.TXT": textFile(LINES.slice(0, 15100)), "GONE.TXT": textFile("x\n"), ...old(40) })]);
  volume(image, "B").erase("GONE.TXT");
  return image;
};
function edit() {
  const m = boot(card(), { matrix: true });
  launch(m);
  key(m, KEY.TAB);
  to(m, "A.TXT");
  press(m, ...KEY.EDIT, waiting, 4_000_000_000);
  assert.ok(inEditor(m), screen(m).join("|"));
  return m;
}

for (const how of ["save", "copy"]) {
  test(`a read that fails as Ctrl+V logs the edited file's drive in, then a ${how} to it`, () => {
    const m = edit(), before = filesOf(m.sdImage, "B");
    // A Ctrl+C that cannot read leaves B: to be logged in again.
    for (let n = 1; n < 6 && logged(m, 1); n += 1) {
      const bad = failReads(m, (i) => i === n);
      ctrl(m, "c");
      bad.heal();
    }
    assert.ok(!logged(m, 1), "B: not logged in");
    const bad = failReads(m, (i) => i === 2);
    ctrl(m, "v");
    bad.heal();
    assert.equal(bad.failed, 1, "one read failed");
    if (how === "save") {
      type(m, "z");
      ctrl(m, "s", 8_000_000_000);
      assert.ok(shows(m, "Saved"), screen(m).join("|"));
      same(m, "B", before, ["A.TXT"]);
    } else {
      key(m, KEY.ESC);
      key(m, KEY.TAB);
      copyNew(m, "B", before);
    }
  });
}

/** The drives logged in on M with a block their directory uses free in the BDOS's map. */
function gaps(m) {
  const w = (a) => m.read(a) | (m.read(a + 1) << 8), out = [];
  const on = { 0: "SYSTEM", 1: "WORK" };
  for (const p of ["PAN0", "PAN1"].map(tcSym)) {
    on[m.read(p + tcSym("PDRV"))] = String.fromCharCode(...Array.from({ length: 11 }, (_, i) => m.read(p + tcSym("PLBL") + i) & 0x7f)).trim();
  }
  for (const [d, label] of Object.entries(on)) {
    if (!logged(m, d)) continue;
    const map = w(m.sym("DPHTAB") + 16 * d + 14);
    const free = [...volume(m.sdImage, label).usedBlocks()].filter((b) => !(m.read(map + (b >> 3)) & (0x80 >> (b & 7))));
    if (free.length) out.push(`${label}: ${free.length} used blocks free`);
  }
  return out;
}

const browser = (line, ready = () => {}) => () => {
  const m = boot(tcCard([A({ "NEW.DAT": NEW, "RUN.TXT": textFile("x\n") }), B({ "BIG.DAT": data(7, 20000), ...old(40) })]), { matrix: true });
  launch(m, line);
  ready(m);
  return m;
};
const at = (name, ...k) => (m) => {
  to(m, name);
  if (k.length) hit(m, ...k);
  if (k.length && k[0] !== KEY.DEL) type(m, `${"\b".repeat(12)}C.DAT`);
};
const press1 = (...k) => (m) => key(m, ...k), enter = press1(KEY.ENTER);
// Each key that can log a drive in: the state it is pressed in, then the key.
const PATHS = {
  "Tab": [browser("CMDR"), press1(KEY.TAB)],
  "F9": [browser("CMDR"), press1(...KEY.INFO)],
  "F5 to the other volume": [browser("CMDR", at("NEW.DAT")), press1(...KEY.COPY)],
  "F5 on one volume": [browser("CMDR B: B:", at("BIG.DAT", KEY.COPY)), enter],
  "F6": [browser("CMDR", at("NEW.DAT")), press1(...KEY.MOVE)],
  "F2": [browser("CMDR B: B:", at("BIG.DAT", KEY.RENAME)), enter],
  "F8": [browser("CMDR B: B:", at("BIG.DAT", KEY.DEL)), (m) => press(m, "y", undefined, waiting, 4_000_000_000)],
  "F4": [browser("CMDR", at("RUN.TXT")), press1(...KEY.EDIT)],
  "Shift+F4, a new file's first save": [browser("CMDR B: B:", (m) => (shiftF4(m), type(m, "N.TXT"), key(m, KEY.ENTER), type(m, "z"))), (m) => ctrl(m, "s", 8_000_000_000)],
  "Enter, for TC.EXT": [browser("CMDR", at("RUN.TXT")), enter],
  "F7": [() => {
    const m = full();
    key(m, ...KEY.DRIVE);
    key(m, KEY.RIGHT, KEY.CTRL);
    key(m, KEY.ENTER);
    return m;
  }, enter],
  "Ctrl+C": [edit, (m) => ctrl(m, "c")],
  "Ctrl+X": [edit, (m) => ctrl(m, "x")],
  "Ctrl+V": [edit, (m) => ctrl(m, "v")],
  "Ctrl+S": [() => {
    const m = edit();
    type(m, "z");
    return m;
  }, (m) => ctrl(m, "s", 8_000_000_000)],
};
const READS = Number(process.env.READS ?? 3);

for (const [path, [start, act]] of Object.entries(PATHS)) {
  test(`${path}: with one of its first reads refused, or all from there, no drive is left half logged in`, () => {
    const seen = [];
    let refused = 0;
    for (const all of [false, true]) {
      for (let n = 1; n <= READS; n += 1) {
        const m = start();
        assert.deepEqual(gaps(m), [], "before it");
        // As any reset before it leaves them.
        m.write(m.sym("LOGINV"), 0);
        const bad = failReads(m, (i) => (all ? i >= n : i === n));
        act(m);
        bad.heal();
        refused += bad.failed;
        for (const g of gaps(m)) seen.push(`read ${n}${all ? " and on" : ""}, ${g}`);
      }
    }
    assert.deepEqual(seen, []);
    assert.ok(refused, "reads refused");
  });
}
