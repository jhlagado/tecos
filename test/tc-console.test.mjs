// Commander follows the console. On the serial terminal, the console with
// no display, it says what it needs and returns to the prompt with the card,
// the LCD's text and its CGRAM as they were. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHash } from "node:crypto";
import { tecos } from "../tools/platform.mjs";
import { cgram, launch, quit, rows, tcCard, textFile } from "./lib/tc.mjs";
const { boot } = await tecos("test/lib/fixtures.mjs");

const card = () => tcCard([
  { geometry: "G1M", label: "SYSTEM", mount: "A", files: {} },
  { geometry: "G8M", label: "WORK", mount: "B", files: { "A.TXT": textFile("one\n") } },
]);
const sha = (b) => createHash("sha256").update(b).digest("hex");

test("on the serial terminal CMDR says it needs a display and returns to the prompt with nothing changed", () => {
  const m = boot(card());
  assert.equal(m.consoleDisplay(), "serial");
  const image = sha(m.sdImage);
  const lcd = Array.from(m.tec1g.state.lcdCtrl.lcd);
  const glyphs = cgram(m);
  const out = m.command("CMDR");
  assert.match(out, /CMDR needs the LCD, GLCD or VDP\.\r\nUse SHELL on the serial terminal\.\r\n/);
  assert.match(out, /A(:\S*)?>$/, "the prompt");
  assert.equal(sha(m.sdImage), image, "the card's bytes");
  assert.deepEqual(Array.from(m.tec1g.state.lcdCtrl.lcd), lcd, "the LCD's text");
  assert.deepEqual(cgram(m), glyphs, "the LCD's CGRAM");
  assert.match(m.command("B:"), /B:WORK>$/, "the prompt takes a command after it");
});

for (const [what, opts] of [["the GLCD", { display: "glcd" }], ["the VDP at 40 columns", { tms: true, width: 40 }]]) {
  test(`with ${what} as the console CMDR still shows its panel on the LCD`, () => {
    const m = boot(card(), { matrix: true, ...opts });
    assert.equal(m.consoleDisplay(), opts.display ?? "vdp");
    launch(m);
    assert.deepEqual([rows(m)[0].slice(0, 9), rows(m)[3]], [">CMDR.COM", "→A:SYSTEM     B:WORK"], JSON.stringify(rows(m)));
    quit(m);
    assert.equal(m.consoleDisplay(), opts.display ?? "vdp", "the console kept");
  });
}
