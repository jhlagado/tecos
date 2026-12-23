import assert from "node:assert/strict";
import { test } from "node:test";
import { createContainer, parseContainer } from "../tools/lib/container.mjs";
import { volume } from "./lib/fixtures.mjs";
import { rig, w } from "./lib/warmboot.mjs";

for (const mount of [false, true]) {
  test(`failed ${mount ? "default-drive mount" : "ordinary login"} requires a fresh scan before allocation`, () => {
    const image = createContainer([
      { geometry: "G1M", label: "SYSTEM", mount: "A" },
      { geometry: "G8M", label: "WORK", mount: "B" },
      { geometry: "G1M", label: "DATA", mount: "-" },
    ], { drives: 3 });
    const data = volume(image, "DATA");
    // OLD occupies the first entry in the second directory sector.
    const original = Buffer.alloc(128, 0x44);
    for (let i = 0; i < 16; i++) data.write(`F${i}.DAT`, original);
    data.write("OLD.DAT", original);
    const r = rig(image), { m } = r;
    const select = () => r.bdos(14, 1);
    const replace = () => r.call(m.sym("TEC_SVC"), { bc: 0x0109, de: 2 });
    if (mount) assert.equal(select(), 0);
    else assert.equal(replace(), 0);
    r.bdos(45, 0xff);
    const block = parseContainer(image).volumes[2].start + 1;
    const handle = m.sd.handleCommand.bind(m.sd);
    let refuse = true, failures = 0, retries = 0;
    m.sd.handleCommand = (cmd) => {
      if (cmd.cmd === 17 && m.sd.resolveAddress(cmd.arg) === block * 512) {
        if (refuse) {
          failures++;
          m.sd.pendingResponse = [0x04];
          m.sd.delayBytes = 1;
          return;
        }
        retries++;
      }
      return handle(cmd);
    };
    const result = mount ? replace() : select();
    const carry = m.cpu.cpu.flags.C;
    const login = w(m, m.sym("LOGINV")) & 2;
    assert.ok(failures > 0);
    refuse = false;
    assert.equal(r.bdos(14, 0), 0); // bind A before opening on B
    r.fcb(2, "NEW     DAT");
    assert.notEqual(r.bdos(22), 0xff);
    const reread = retries;
    for (let i = 0; i < 128; i++) m.write(0x80 + i, 0x77);
    assert.equal(r.bdos(21), 0);
    assert.notEqual(r.bdos(16), 0xff);
    assert.equal(r.bdos(48), 0);
    const saved = volume(new Uint8Array(image), "DATA");
    assert.deepEqual({ result, carry: mount && Boolean(carry), login, rescanned: reread > 0,
      old: saved.read("OLD.DAT")[0], added: saved.read("NEW.DAT")[0] },
      { result: mount ? 1 : 255, carry: mount, login: 0, rescanned: true, old: 0x44, added: 0x77 });
    assert.deepEqual(Buffer.from(saved.read("OLD.DAT")), original);
    assert.deepEqual(Buffer.from(saved.read("NEW.DAT")), Buffer.alloc(128, 0x77));
  });
}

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
