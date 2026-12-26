// EXPAND 1, Tecos's own: one RAM check before the banner stops a board
// without it, cold boot clears it and warm boot leaves it, and the harness
// sees a program's write there. Function 50, MOVE and XMOVE went in KS36a,
// and with them MAIN 1's copy and EXPAND 1's warm-boot jump. The harness's
// matrix keys read KBLAST only while the classic bank is in. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { Machine } from "./lib/machine.mjs";
import { TEST_CLOCK, romFor, standardCard } from "./lib/fixtures.mjs";

test("without EXPAND 1, cold boot says Tecos needs 64K and stops, before the banner", () => {
  for (const mains of [1, 2]) {
    const { rom, symbols } = romFor();
    const m = new Machine({ rom, symbols, sdImage: standardCard(), ram96: true, mains, expands: 1, clock: TEST_CLOCK });
    m.runUntil(() => m.pc === m.sym("RAMSTOP"), 80_000_000, "RAMSTOP");
    const stop = m.cycles + 2_000_000;
    m.runUntil(() => m.cycles >= stop);
    assert.equal(m.pc, m.sym("RAMSTOP"));
    assert.equal(m.serialText(), "\r\nTecos needs 64K RAM\r\n", "nothing before it: no banner, no volumes");
  }
});

