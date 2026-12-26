// The warm boot keeps the drives logged in: a drive nothing has
// changed keeps its allocation vector, a changed one is rebuilt to its
// directory's mark, and every vector after a warm boot is the one a full
// scan of the card gives. Emulator evidence.

import { test } from "node:test";
import assert from "node:assert/strict";
import { alv, rebuilt, rig } from "./lib/warmboot.mjs";

test("after a file is written and closed the warm boot rebuilds A from its directory up to the mark", () => {
  const r = rig();
  r.fcb(1, "X       COM");
  assert.notEqual(r.bdos(22), 0xff);
  for (let i = 0; i < 16; i += 1) assert.equal(r.bdos(21), 0);
  assert.notEqual(r.bdos(16), 0xff);
  const x = r.warm();
  assert.ok(x.reads >= 1 && x.reads < 16, `${x.reads} blocks`);
  assert.deepEqual(alv(r.m, 0), rebuilt(r.image, 0));
  assert.equal(r.warm().reads, 0, "clean again");
});

