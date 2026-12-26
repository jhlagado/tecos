import assert from "node:assert/strict";
import { test } from "node:test";
import { createContainer } from "../tools/lib/container.mjs";
import { volume } from "./lib/fixtures.mjs";
import { rig, w } from "./lib/warmboot.mjs";

test("a failed warm rebuild keeps its pending scan and is retried before allocation", () => {
  const image = createContainer([
    { geometry: "G1M", label: "SYSTEM", mount: "A" },
    { geometry: "G1M", label: "DATA", mount: "B" },
  ], { drives: 3 });
  const data = volume(image, "DATA");
  const original = Buffer.alloc(128, 0x44);
  for (let i = 0; i < 16; i++) data.write(`F${i}.DAT`, original);
  data.write("OLD.DAT", original);
  const r = rig(image), { m } = r;
  r.bdos(45, 0xff);
  const put = (name, value) => {
    r.fcb(2, name);
    assert.notEqual(r.bdos(22), 0xff);
    for (let i = 0; i < 128; i++) m.write(0x80 + i, value);
    assert.equal(r.bdos(21), 0);
    assert.notEqual(r.bdos(16), 0xff);
  };
  put("FIRST   DAT", 0x55); // leaves B: dirty
  assert.equal(r.bdos(48), 0);
  m.write(m.sym("WRFLAG"), 1);
  assert.equal(r.bdos(13), 0);
  const bit = (name) => w(m, m.sym(name)) & 2;
  assert.deepEqual([bit("LOGINV"), bit("WARMV")], [0, 2]);

  // Fail the scan's second directory record at the BIOS boundary.
  const read = m.sym("READDIR");
  const bad = m.sym("BADSECT");
  const step = m.step.bind(m);
  let calls = 0, refuse = true;
  m.step = () => {
    if (refuse && m.pc === read && ++calls === 2) m.cpu.cpu.pc = bad;
    return step();
  };
  assert.equal(r.bdos(14, 1), 0xff);
  refuse = false;
  assert.equal(calls, 2);
  assert.deepEqual([bit("LOGINV"), bit("WARMV")], [0, 2]);

  put("NEW     DAT", 0x77);
  assert.deepEqual([bit("LOGINV"), bit("WARMV")], [2, 0]);
  assert.equal(r.bdos(48), 0);
  const saved = volume(new Uint8Array(image), "DATA");
  for (const [name, value] of [["OLD.DAT", 0x44], ["FIRST.DAT", 0x55], ["NEW.DAT", 0x77], ["F15.DAT", 0x44]])
    assert.deepEqual(Buffer.from(saved.read(name)), Buffer.alloc(128, value), name);
});
