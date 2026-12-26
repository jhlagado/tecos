// The answer A to the Replace question: yes for the file in it and for every
// later clash of the same copy or move. A read-only file is still refused, N
// and Enter answer for one file, a key still interrupts, and the next operation
// asks again. A delete takes no A. Keys typed before the question are dropped.
// Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { KEY, columns, filesOf, hit, launch, noteOn, press, screen, state, tcCard, tcSym, textFile, type, waiting } from "./lib/cmdr.mjs";
import { boot } from "./lib/fixtures.mjs";

const DISPLAYS = { LCD: {}, GLCD: { display: "glcd" }, "VDP at 40": { tms: true, width: 40 } };
const NAMES = ["A.TXT", "B.TXT", "C.TXT", "D.TXT"];
const NEW = Object.fromEntries(NAMES.map((n) => [n, textFile(`new ${n}\n`)]));
const OLD = textFile("old\n");

for (const [display, o] of Object.entries(DISPLAYS)) {
  /** NAMES marked on A:, and OLD on B: under each of CLASH, RO of them read-only. */
  const start = (clash, ro = []) => {
    const m = boot(tcCard([
      { geometry: "G2M", label: "SYSTEM", mount: "A", files: NEW },
      { geometry: "G2M", label: "WORK", mount: "B", files: Object.fromEntries(clash.map((n) => [n, { bytes: OLD, readOnly: ro.includes(n) }])) },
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
  const ask = (name) => [`Replace ${name}`, "on   B:WORK", "N skip  A all", "Enter yes  Esc no"];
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

  if (display === "LCD") test(`${display}: a read-only file is refused after A and keeps its mark`, () => {
    const m = start(["B.TXT", "D.TXT"], ["D.TXT"]);
    hit(m, KEY.COPY);
    answer(m, "a");
    assert.equal(note(m), noteOn(m, "Read-only", "3/4"));
    assert.equal(m.asked.length, 1);
    assert.deepEqual(state(m, 0).marks, ["D.TXT"]);
    have(m, { ...NEW, "D.TXT": OLD });
  });

}

