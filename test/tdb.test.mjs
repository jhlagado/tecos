// TDB as built: within H3's budget, relocatable by its bitmap, and working
// on the machine: SEQ loads with its debug file and source, lists with its
// labels, hints and comments, stops at a breakpoint, steps, and Q reaches
// the CCP. The loader's options are refused when out of range.

import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { ROOT, card, boot } from "../tools/tecos.mjs";
import { desktopAtom } from "../tools/desktop.mjs";
import { buildTdb } from "../tools/build-tdb.mjs";

const built = buildTdb();

test("TDB is within H3's 8,192 bytes, and every relocation differs by one page", () => {
  assert.ok(built.resident <= 8192, `${built.resident} bytes resident`);
  assert.ok(built.relocs > 0);
  const b0 = readFileSync(resolve(ROOT, "build/tdb/b0.bin"));
  const b1 = readFileSync(resolve(ROOT, "build/tdb/b1.bin"));
  const map = readFileSync(resolve(ROOT, "build/tdb/BITMAP.BIN"));
  for (let i = 0; i < built.bodyLen; i += 1) {
    const marked = (map[i >> 3] >> (7 - (i & 7))) & 1;
    assert.equal(b1[i], (b0[i] + marked) & 0xff, `byte ${i}`);
  }
});

function machine(extra = {}) {
  const src = readFileSync(resolve(ROOT, "corpus/suite/SEQ.ASM"));
  const d = desktopAtom({ "SEQ.ASM": src }, "SEQ.ASM", ["SEQ.COM"]);
  const files = {
    "TDB.COM": readFileSync(resolve(ROOT, "build/tdb/TDB.COM")),
    "SEQ.COM": d.outputs["SEQ.COM"],
    "SEQ.DBG": readFileSync(resolve(ROOT, "evidence/t1/dbg/suite-SEQ.DBG")),
    "SEQ.ASM": Buffer.from(src.toString("latin1").replace(/\r?\n/g, "\r\n") + "\x1a", "latin1"),
    ...extra,
  };
  const m = boot(card(files));
  return (line, re = /\r\n(>|A>)$/) => {
    m.mark = m.output.length;
    m.type(line + "\r");
    return m.expect(re, { maxCycles: 400_000_000 }).replace(/\r/g, "");
  };
}

test("on the machine: load, list, break, step and leave", () => {
  const say = machine();
  const start = say("TDB SEQ");
  assert.match(start, /PC=0100 /);
  assert.match(start, /^START:$/m);
  assert.match(start, /^0100    LD   HL,TABLE  ; unprefixed$/m);
  assert.match(say("L $10F,1"), /^010F    LD   IY,TABLE\+2  ; FD prefix$/m);
  say("B PUTHEX");
  assert.match(say("G"), /PC=013B [\s\S]*^PUTHEX:$/m);
  assert.match(say("T 2"), /PC=013D /);
  assert.match(say("F PUTHEX.NIB"), /\$0144/);
  assert.match(say("G"), /0E\nexit by RET/);
  assert.match(say("Q", /\r\nA>$/), /A>$/);
});

test("the loader refuses a vector or arena it cannot have", () => {
  const say = machine();
  assert.match(say("TDB /V31 SEQ", /\r\nA>$/), /option\?/);
  assert.match(say("TDB /AF000 SEQ", /\r\nA>$/), /option\?/);
  assert.match(say("TDB /V28 SEQ"), /PC=0100 /);
});
