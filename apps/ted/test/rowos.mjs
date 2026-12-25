// node test/rowos.mjs dist/TED.COM
// Exercise real display drivers, including the byte path with probing off.
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";
import { tedAddrs } from "./tedsym.mjs";

const { boot, standardCard, volume } = await import(pathToFileURL(resolve(process.env.TECOS ?? resolve(import.meta.dirname, "../../.."), "test/lib/fixtures.mjs")));
const path = process.argv[2];
const at = tedAddrs(path, ["CFGFLA", "CODEBASE", "ABIMIN", "TEC_SVC", "TN_ROW", "STASIZ", "PDADD0", "TEXLIM"]);
const initial = "one\ntwo\nthree\n";
const edited = "one\nXtwo\nthree\n";
const word = (m, a) => m.read(a) | (m.read(a + 1) << 8);

function check(display, width, probe = true) {
  const image = standardCard();
  const ted = readFileSync(path);
  if (!probe) ted[at.CFGFLA - at.CODEBASE] = 0;
  volume(image, "A").write("TED.COM", ted);
  volume(image, "A").write("NOTES.TXT", Buffer.from(initial), { text: true });
  const board = { display, width, matrix: true, tms: display === "vdp" };
  const m = boot(image, board);
  const screen = m => board.tms ? m.screen() : display === "lcd" ? m.lcdScreen() : m.glcdScreen();
  const minor = m.read(at.ABIMIN);
  const direct = probe && minor >= 11;
  let rows = 0, positions = 0;
  const step = m.step.bind(m);
  m.step = () => {
    if (m.pc === at.TEC_SVC && m.cpu.cpu.c === at.TN_ROW) {
      if (m.cpu.cpu.b) rows++;
      else positions++;
    }
    return step();
  };
  const type = (machine, keys, done) => {
    machine.typeMatrix(keys);
    machine.runUntilChecked(() => machine.waitingForInput() && done(), 400_000_000, JSON.stringify(keys));
  };
  type(m, "ted notes.txt\r", () => screen(m)[0] === "one");
  assert.equal(m.read(m.sym("VWID")), width);
  assert.equal(rows > 0, direct);
  assert.equal(positions > 0, direct);
  if (width <= 32) {
    type(m, "\x1b[F" + " ".repeat(10), () => screen(m).at(-1).includes("C14"));
    assert.match(screen(m).at(-1), /NOTES.*F1.*L1 C14/);
    type(m, "\x08".repeat(10) + "\x1b[H", () => screen(m)[0].trim() === "one");
  }
  const beforeHelp = screen(m);
  type(m, "\x1bOP", () => /^TED Help/.test(screen(m)[0]));
  if (display !== "vdp") {
    type(m, "\x1b[C", () => !/^TED Help/.test(screen(m)[0]));
    type(m, "\x1b[D", () => /^TED Help/.test(screen(m)[0]));
  }
  type(m, "\x1bOP", () => screen(m)[0] === "one");
  assert.deepEqual(screen(m), beforeHelp);
  const initialRows = rows, initialPositions = positions;
  const room = word(m, at.TEXCAP);
  assert.equal(word(m, at.TEXLIM), word(m, 6) - at.STASIZ - (direct ? 0 : 1920));
  assert.equal(room, word(m, at.TEXLIM) - at.PDADD0);
  type(m, "\x04X", () => screen(m)[1] === "Xtwo");
  assert.deepEqual(["VROW", "VCOL"].map(n => m.read(m.sym(n))), [1, 1]);
  assert.equal(rows > initialRows, direct);
  assert.equal(positions > initialPositions, direct && minor >= 12);
  const quitPrompt = () => screen(m).some(line => line.includes("Save? Y/N/Esc"));
  type(m, "\x11", quitPrompt);
  type(m, "A", quitPrompt);
  type(m, "\x1b", () => !quitPrompt() && screen(m)[1] === "Xtwo");
  type(m, "\x11", quitPrompt);
  type(m, "y", () => screen(m).some(line => /^A(:[^>]*)?>/.test(line)));
  assert.equal(Buffer.from(volume(image, "A").read("NOTES.TXT", { text: true })).toString(), edited);
  assert.deepEqual(m.violations, []);
  const again = boot(image, { ...board, ramFill: 0x76 });
  type(again, "ted notes.txt\r", () => screen(again)[1] === "Xtwo");
  assert.deepEqual(again.violations, []);
  console.log(JSON.stringify({ display, width, probe, minor, rows, positions, room, ok: true }));
}

for (const width of [80, 40, 32]) check("vdp", width);
check("glcd", 21);
check("lcd", 20);
check("vdp", 80, false);
