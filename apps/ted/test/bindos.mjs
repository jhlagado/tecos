// TED must have a readable backing file before publishing a piece for it.
// Usage: node test/bindos.mjs TED.COM
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const { boot, standardCard, volume } = await import(pathToFileURL(resolve(process.env.TECOS ?? resolve(import.meta.dirname, "../../.."), "test/lib/fixtures.mjs")));
const ted = readFileSync(process.argv[2]);
const body = "alpha\nsecond line\n";
const source = "NOTES   TXT";
const temporary = "NOTES   $$$";
const budget = 150_000_000;

function setup() {
  const image = standardCard();
  const disk = () => volume(image, "A");
  disk().write("TED.COM", ted);
  disk().write("NOTES.TXT", Buffer.from(body), { text: true });
  const m = boot(image, { tms: true, width: 80, matrix: true });
  const contents = () => Buffer.from(disk().read("NOTES.TXT", { text: true })).toString("latin1");
  return { m, disk, contents };
}

// Arm when TED closes the validated source or completed temporary file.
// Fail its next open for the document, on either side of the rename.
function failReopen(m, closeName) {
  const step = m.step.bind(m);
  const cpu = m.cpu.cpu;
  let armed = false, fired = false;
  m.step = () => {
    if (!fired && m.pc === 5 && (cpu.c === 15 || cpu.c === 16)) {
      const fcb = cpu.d * 256 + cpu.e;
      const name = String.fromCharCode(...Array.from({ length: 11 }, (_, i) => m.read(fcb + 1 + i) & 0x7f));
      if (cpu.c === 16 && name === closeName) armed = true;
      if (armed && cpu.c === 15 && (name === source || name === temporary)) {
        cpu.a = cpu.l = 0xff;
        cpu.pc = m.read(cpu.sp) | (m.read(cpu.sp + 1) << 8);
        cpu.sp += 2;
        fired = true;
        m.step = step;
      }
    }
    return step();
  };
  return () => fired;
}

function loadFailure() {
  const { m, contents } = setup();
  const failed = failReopen(m, source);
  m.typeMatrix("ted notes.txt\r");
  m.runUntilChecked(() => m.waitingForInput() && failed(), budget, "failed startup open");
  assert.match(m.text(), /EDIT error 05/);
  assert.equal(contents(), body);
}

function saveFailure() {
  const { m, disk, contents } = setup();
  const status = () => m.screen()[23];
  m.typeMatrix("ted notes.txt\r");
  m.runUntilChecked(() => m.waitingForInput() && m.screen()[0] === "alpha", budget, "open");
  m.typeMatrix("X");
  m.runUntilChecked(() => m.waitingForInput() && m.screen()[0] === "Xalpha", budget, "edit");
  const failed = failReopen(m, temporary);
  m.typeMatrix("\x13");
  m.runUntilChecked(() => m.waitingForInput() && failed(), budget, "failed save open");
  assert.match(status(), /Save failed 17/);
  assert.equal(m.screen()[0], "Xalpha");
  assert.equal(contents(), body);
  for (const name of ["NOTES.$$$", "NOTES.BAK"]) assert.equal(Boolean(disk().find(name)), false);
  m.typeMatrix("Y\x13");
  m.runUntilChecked(() => m.waitingForInput() && /Saved/.test(status()), budget, "retry");
  assert.equal(contents(), "XY" + body);
}

for (const run of [loadFailure, saveFailure]) {
  try {
    run();
    console.log(run.name, "passed");
  } catch (error) {
    console.error(run.name, error.message);
    process.exitCode = 1;
  }
}
