// The answer A to the Replace question: yes for the file in it and for every
// later clash of the same copy or move. A read-only file is still refused, N
// and Y answer for one file, a key still interrupts, and the next operation
// asks again. A delete takes no A. Keys typed before the question are dropped.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { tecos } from "../tools/platform.mjs";
import { KEY, columns, filesOf, hit, launch, noteRow, press, queueKey, screen, state, tcCard, tcSym, textFile, type, waiting } from "./lib/tc.mjs";
const { boot } = await tecos("test/lib/fixtures.mjs");

const DISPLAYS = { LCD: {}, GLCD: { display: "glcd" }, "VDP at 40": { tms: true, width: 40 } };
const NAMES = ["A.TXT", "B.TXT", "C.TXT", "D.TXT"];
const NEW = Object.fromEntries(NAMES.map((n) => [n, textFile(`new ${n}\n`)]));
const OLD = textFile("old\n");

for (const [display, o] of Object.entries(DISPLAYS)) {
  /** NAMES marked on A:, and OLD on B: under each of CLASH, RO of them read-only. */
  const start = (clash, ro = []) => {
    const m = boot(tcCard([
      { geometry: "G1M", label: "SYSTEM", mount: "A", files: NEW },
      { geometry: "G8M", label: "WORK", mount: "B", files: Object.fromEntries(clash.map((n) => [n, { bytes: OLD, readOnly: ro.includes(n) }])) },
    ]), { matrix: true, ...o });
    // Every question the run asks, by its file.
    const step = m.step.bind(m), asked = [], at = tcSym("YESNO");
    m.step = () => {
      if (m.pc === at) asked.push(1);
      return step();
    };
    launch(m);
    for (const _ of NAMES) press(m, KEY.SPACE, undefined, waiting);
    return Object.assign(m, { asked });
  };
  const box = (m) => screen(m).slice(0, 4).map((l) => l.slice(columns(m)[0]).slice(0, 20).trimEnd());
  const ask = (name) => [`Replace ${name}`, "on   B:WORK", "", "Y yes  N no  A all"];
  const note = (m) => {
    const x = columns(m)[0];
    return screen(m).at(-1).padEnd(x + 20).slice(x, x + 20);
  };
  const answer = (m, c) => type(m, c, 4_000_000_000);
  const have = (m, want) => {
    const b = filesOf(m.sdImage, "B");
    assert.deepEqual(Object.keys(b).sort(), Object.keys(want).sort(), "the files on B:");
    for (const [n, w] of Object.entries(want)) assert.ok(b[n].equals(Buffer.from(w)), n);
  };

  test(`${display}: A replaces this file and every later one`, () => {
    const m = start(["B.TXT", "D.TXT"]);
    hit(m, KEY.COPY);
    assert.deepEqual(box(m), ask("B.TXT"));
    answer(m, "a");
    assert.equal(note(m), noteRow("Copied", "4/4"));
    assert.equal(m.asked.length, 1, "one question");
    have(m, NEW);
    assert.deepEqual(state(m, 0).marks, []);

    // The next operation asks again, and one file takes A as Y.
    press(m, KEY.LEFT, KEY.CTRL, waiting);
    while (state(m, 0).cursor !== "A.TXT") press(m, KEY.DOWN, undefined, waiting);
    hit(m, KEY.COPY);
    assert.deepEqual(box(m), ask("A.TXT"), "asked again");
    answer(m, "A");
    assert.equal(note(m), noteRow("Copied"));

    // A move, by the same answer.
    for (const _ of NAMES) press(m, KEY.SPACE, undefined, waiting);
    const marked = state(m, 0).marks;
    hit(m, KEY.MOVE);
    assert.deepEqual(box(m), ask(marked[0]));
    answer(m, "a");
    assert.equal(note(m), noteRow("Moved", `${marked.length}/${marked.length}`));
    assert.equal(m.asked.length, 3);
    have(m, NEW);
  });

  test(`${display}: a read-only file is refused after A and keeps its mark`, () => {
    const m = start(["B.TXT", "D.TXT"], ["D.TXT"]);
    hit(m, KEY.COPY);
    answer(m, "a");
    assert.equal(note(m), noteRow("Read-only", "3/4"));
    assert.equal(m.asked.length, 1);
    assert.deepEqual(state(m, 0).marks, ["D.TXT"]);
    have(m, { ...NEW, "D.TXT": OLD });
  });

  test(`${display}: N then A, and Y then A`, () => {
    for (const [first, kept] of [["n", "A.TXT"], ["y", null]]) {
      const m = start(["A.TXT", "B.TXT", "D.TXT"]);
      hit(m, KEY.COPY);
      assert.deepEqual(box(m), ask("A.TXT"));
      answer(m, first);
      assert.deepEqual(box(m), ask("B.TXT"), "still asked");
      answer(m, "a");
      assert.equal(note(m), noteRow("Copied", kept ? "3/4" : "4/4"));
      assert.equal(m.asked.length, 2);
      assert.deepEqual(state(m, 0).marks, kept ? [kept] : []);
      have(m, kept ? { ...NEW, [kept]: OLD } : NEW);
    }
  });

  test(`${display}: a key interrupts after A, and the next copy asks`, () => {
    const m = start(NAMES);
    hit(m, KEY.COPY);
    const did = tcSym("DID"), blast = m.sym("KBLAST");
    m.enqueueInput("a", "matrix");
    m.runUntil(() => (m.pumpInput(), m.read(did) === 1), 4_000_000_000, "the first copy");
    m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, true);
    m.runUntil(() => m.read(blast) === KEY.ESC, 4_000_000_000, "Escape");
    m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, false);
    m.runUntil(() => waiting(m), 4_000_000_000, "Commander");
    assert.match(note(m), /^ Cancelled +[12]\/4$/);
    const left = state(m, 0).marks;
    assert.ok(left.length >= 2 && !left.includes("A.TXT"), `${left}`);
    hit(m, KEY.COPY);
    assert.deepEqual(box(m), ask(left[0]), "the next copy asks");
    answer(m, "n");
    assert.deepEqual(box(m), ask(left[1]));
    hit(m, KEY.ESC);
    assert.equal(m.asked.length, 3);
  });
}

test("a delete takes no A, and keys typed before the Replace question are dropped", () => {
  const m = boot(tcCard([
    { geometry: "G1M", label: "SYSTEM", mount: "A", files: NEW },
    { geometry: "G8M", label: "WORK", mount: "B", files: { "A.TXT": OLD } },
  ]), { matrix: true });
  launch(m);
  hit(m, KEY.DEL);
  assert.equal(screen(m)[3], "Y yes  N no");
  type(m, "a");
  assert.equal(screen(m)[3], "Y yes  N no", "still asked");
  type(m, "n");
  queueKey(m, KEY.COPY);
  m.runUntil(() => (m.pumpInput(), m.pc === tcSym("OPONE")), 400_000_000, "the copy's start");
  const asked = tcSym("YESNO");
  m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, true);
  m.runUntil(() => m.pc === asked, 4_000_000_000, "the question");
  m.tec1g.applyMatrixKey(KEY.ESC >> 3, KEY.ESC & 7, false);
  m.runUntil(() => waiting(m), 4_000_000_000, "Commander");
  assert.equal(screen(m)[3], "Y yes  N no  A all", "the question waits");
  assert.ok(filesOf(m.sdImage, "B")["A.TXT"].equals(Buffer.from(OLD)), "nothing replaced");
  type(m, "n");
});
