import { test } from 'node:test';
import assert from 'node:assert/strict';
import { Machine } from './lib/machine.mjs';
import { ABI, romFor, TEST_CLOCK, volume } from './lib/fixtures.mjs';
import { createContainer, parseContainer } from '../tools/lib/container.mjs';
import { finishBarePrompt, publicContext } from './lib/public-caller.mjs';

/** A machine on a three-volume card at its first prompt, logged on B: when LOGGED is "B". */
function start({ logged = "A", ...opts } = {}) {
  const image = createContainer([
    { geometry: 'G1M', label: 'SYSTEM', mount: 'A' },
    { geometry: 'G8M', label: 'WORK', mount: 'B' },
    { geometry: 'G1M', label: 'OTHER' },
  ], { drives: 4 });
  volume(image, 'A').write('KEEP.DAT', new Uint8Array(128).fill(0xaa));
  const m = new Machine({ ...romFor(), sdImage: image, clock: TEST_CLOCK, ...opts });
  m.expect(/A(:\S*)?>$/, { from: 0, maxCycles: 200_000_000 });
  m.runUntil(() => m.ready(), 10_000_000);
  if (logged === "B") {
    m.type("B:\r");
    m.expect(/B(:\S*)?>$/, { maxCycles: 200_000_000 });
    m.runUntil(() => m.ready(), 10_000_000);
  }
  const normalization = finishBarePrompt(m);
  return { m, image, normalization };
}
const bytes = (m, a, n) => Uint8Array.from({ length: n }, (_, i) => m.read(a + i));
const word = (m, n, v) => { m.write(m.sym(n), v & 255); m.write(m.sym(n) + 1, v >> 8); };
function runCall(m, name, regs = {}) {
  publicContext(m);
  m.write(0x3000, 0); m.write(0x3001, 0x20);
  Object.assign(m.cpu.cpu, { sp: 0x3000, pc: typeof name === 'number' ? name : m.sym(name), ...regs });
  m.runUntil(() => m.pc === 0x2000, 100_000_000, String(name));
  publicContext(m);
  assert.equal(m.cpu.cpu.sp, 0x3002, 'balanced return to the caller');
  return m.cpu.cpu.a;
}
function call(m, name, regs = {}) {
  assert.ok(name === 5 || name === 'TEC_SVC', 'a public call uses its actual entry wrapper');
  return runCall(m, name, regs);
}
function privateCall(m, name, regs = {}) {
  assert.ok(['BSELDSK', 'BWRITE', 'VSDSC'].includes(name), 'private setup names its actual handler');
  return runCall(m, name, regs);
}
// The volume services by their old operation: 0 mount, 1 unmount, 2 describe; drive C.
const svc = (m, a, c = 1, e = 2) => call(m, 'TEC_SVC', { b: c, c: [ABI.TN_MOUNT, 10, ABI.TN_DESC][a], e, h: 0x50, l: 0 });
function writeRecord(m, drive, sector, value) {
  privateCall(m, 'BSELDSK', { c: drive });
  word(m, 'DSKTRK', 2); word(m, 'DSKSEC', sector); word(m, 'DSKDMA', 0x4000);
  for (let i = 0; i < 128; i++) m.write(0x4000 + i, value);
  assert.equal(privateCall(m, 'BWRITE', { c: 0 }), 0);
}
function failIO(m, entry) {
  const step = m.step.bind(m);
  let count = 0;
  m.step = () => {
    if (m.pc === m.sym(entry)) {
      count++; m.cpu.cpu.a = 5; m.cpu.cpu.pc = m.sym('SDFAIL');
    }
    return step();
  };
  return { restore: () => { m.step = step; }, count: () => count };
}

for (const operation of ['describe', 'rejected mount', 'failed descriptor read']) {
  if (operation === "failed descriptor read") test(`${operation} invalidates the deblocking key before metadata reuse`, () => {
    const { m, image } = start();
    writeRecord(m, 0, 0, 0xaa);
    const offset = (parseContainer(image).volumes[0].start + 32) * 512;
    const before = image.slice(offset, offset + 512);
    const fault = operation === 'failed descriptor read' ? failIO(m, 'SDREAD') : null;
    const result = operation === 'rejected mount' ? svc(m, 0, 1, 0) : svc(m, 2);
    fault?.restore();
    assert.equal(result, operation === 'describe' ? 0 : ABI.TN_EBAD);
    if (fault) assert.ok(fault.count() > 0);
    assert.equal(m.read(m.sym('BUFOK')), 0);
    writeRecord(m, 0, 1, 0xbb);
    // A: coalesces: function 48 puts the pending block, both records, on the card.
    assert.equal(call(m, 5, { c: 48 }), 0);
    before.fill(0xaa, 0, 128);
    before.fill(0xbb, 128, 256);
    assert.deepEqual(image.slice(offset, offset + 512), before, 'all untouched records survive');
  });
}

{
  const op = 0; // mount: service 10, UNMOUNT, is retired at ABI 6.10
}

const bdos = (m, c, de) => call(m, 5, { c, d: de >> 8, e: de & 255 });
function fcb(m, drive = 0) {
  for (let i = 0; i < 36; i++) m.write(0x5000 + i, 0);
  m.write(0x5000, drive);
  for (let i = 0; i < 11; i++) m.write(0x5001 + i, 'KEEP    DAT'.charCodeAt(i));
}
function random(m, n) {
  for (let i = 0; i < 3; i++) m.write(0x5021 + i, n >> (8 * i) & 255);
}
for (const fn of [33, 34, 40]) for (const n of [0x10000, 0x3ffff, 0x40000, 0xffffff]) {
}

for (const fn of [34, 40]) if (fn === 40) test(`BDOS ${fn} accepts random record 65535 with exact extent and current record`, () => {
  const { m } = start();
  fcb(m, 2); assert.notEqual(bdos(m, 22, 0x5000), 255);
  bdos(m, 26, 0x4000);
  for (let i = 0; i < 128; i++) m.write(0x4000 + i, i ^ 0xa5);
  random(m, 65535);
  assert.equal(bdos(m, fn, 0x5000), 0);
  assert.equal(m.read(0x500c), 31);
  assert.equal(m.read(0x500e) & 63, 15);
  assert.equal(m.read(0x5020), 127);
  for (let i = 0; i < 128; i++) m.write(0x4000 + i, 0);
  assert.equal(bdos(m, 33, 0x5000), 0);
  assert.deepEqual(bytes(m, 0x4000, 128), Uint8Array.from({ length: 128 }, (_, i) => i ^ 0xa5));
});

function pressureState(m) {
  assert.equal(m.expand?.length, 2, 'this pressure fixture uses the explicit two-window physical model');
  const classic = m.expand[0], cache = m.expand[1];
  const get = name => classic[m.sym(name) - 0x8000];
  const count = get('HKCNT');
  assert.ok(count <= m.sym('NLINES'));
  const queue = Array.from({ length: count }, (_, i) => classic[m.sym('HKQ') - 0x8000 + i]);
  const dirty = Array.from(cache.subarray(m.sym('CDIRTY') - 0x8000, m.sym('CDIRTY') - 0x8000 + m.sym('NLINES')));
  const entries = queue.map(line => {
    assert.ok(line < m.sym('NLINES'));
    const tag = Array.from(cache.subarray(m.sym('CTAB') - 0x8000 + line * 4, m.sym('CTAB') - 0x8000 + (line + 1) * 4));
    return { line, tag, block: tag.reduce((n, b, i) => n + b * 256 ** i, 0), dirty: dirty[line], payload: Array.from(cache.subarray(line * 512, (line + 1) * 512)) };
  });
  return { queue, dirty, entries, depth: get('HKDEP'), busy: get('HKBUSY') };
}
function pressureBackend(m, image, failed = new Set()) {
  const attempts = [], commit = m.sd.commitWrite.bind(m.sd);
  m.sd.commitWrite = () => {
    const { start, buffer } = m.sd.writeState;
    const block = start / 512, payload = Array.from(buffer), accepted = !failed.has(block);
    attempts.push({ block, payload, accepted });
    if (!accepted) {
      m.sd.writeState = null;
      m.sd.pendingResponse = [0x0d, 0xff];
      m.sd.delayBytes = 1;
      return;
    }
    commit();
    assert.equal(m.sd.pendingResponse[0], 0x05);
    assert.deepEqual(Array.from(image.subarray(start, start + 512)), payload, 'the actual accepted payload reached SD');
  };
  return attempts;
}
/** Record R of B:'s data area, from track 2, holding VALUE. */
function writeAt(m, r, value) {
  privateCall(m, 'BSELDSK', { c: 1 });
  const dph = m.cpu.cpu.h << 8 | m.cpu.cpu.l;
  const dpb = m.read(dph + 10) | m.read(dph + 11) << 8;
  const spt = m.read(dpb) | m.read(dpb + 1) << 8;
  word(m, 'DSKTRK', 2 + Math.floor(r / spt)); word(m, 'DSKSEC', r % spt); word(m, 'DSKDMA', 0x4000);
  for (let i = 0; i < 128; i++) m.write(0x4000 + i, value);
  assert.equal(privateCall(m, 'BWRITE', { c: 0 }), 0, `record ${r}`);
}
function seedPressure(m, image) {
  const b = parseContainer(image).volumes[1], disk = volume(image, 'B');
  const first = b.start + 2 * disk.d.spt / 4;
  const requested = Array.from({ length: m.sym('NLINES') }, (_, i) => {
    const block = first + i;
    const original = Array.from(image.subarray(block * 512, (block + 1) * 512));
    const payload = [...original];
    payload.fill(0x40 + i, 0, 128);
    return { block, original, payload };
  });
  for (let i = 0; i < requested.length; i++) writeAt(m, i * 4, 0x40 + i);
  const before = pressureState(m);
  assert.equal(before.queue.length, requested.length);
  assert.equal(new Set(before.queue).size, requested.length, 'every queue entry names a distinct cache line');
  assert.equal(new Set(before.entries.map(e => e.block)).size, requested.length, 'every queued absolute tag is distinct');
  assert.deepEqual(before.entries.map(e => e.block), requested.map(e => e.block), 'the actual queue identifies the requested track-two blocks in first-dirty order');
  assert.ok(before.dirty.every(v => v === 1));
  for (let i = 0; i < requested.length; i++) {
    assert.deepEqual(before.entries[i].payload, requested[i].payload, 'the full queued block matches the acknowledged record and original neighbours');
    assert.deepEqual(Array.from(image.subarray(requested[i].block * 512, (requested[i].block + 1) * 512)), requested[i].original, 'private setup has not committed the pending block');
  }
  return { before, oldCard: new Map(requested.map(e => [e.block, e.original])) };
}
/** Drive D's entry in the drive table, and its DPB through BSELDSK. */

for (const failure of ['none', 'head', 'all']) {
  for (const [name, op, drive, index, handler] of [['MOUNT', 0, 2, 2, 'VSMNT'], ['DESCRIBE', 2, 0, 2, 'VSDSC']]) {
    test(`root ${name}, ${failure} backend refusal, preserves pressure results, data and public stack bound`, { timeout: 300_000 }, (t) => {
      const { m, image } = start({ ram96: true, logged: 'B' });
      const { before, oldCard } = seedPressure(m, image);
      const failed = new Set(failure === 'none' ? [] : failure === 'head' ? [before.entries[0].block] : before.entries.map(e => e.block));
      const table = bytes(m, m.sym('DRVTAB'), 36), dph = bytes(m, m.sym('DPHTAB'), 64);
      const output = new Uint8Array(32).fill(0xa7);
      output.forEach((v, i) => m.write(0x5000 + i, v));
      const attempts = pressureBackend(m, image, failed), handlerStates = [], allocations = [];
      const step = m.step.bind(m), write = m.cpu.hardware.memWrite;
      let lowSp = 0x3000, lowWrite = 0x3000, walkedOn = 0;
      const walks = new Set(['CLOOK', 'CTAKE', 'CFILL'].map(n => m.sym(n)));
      m.step = () => {
        if (m.pc === m.sym(handler)) handlerStates.push(pressureState(m));
        if (m.pc === m.sym('CTAKE')) allocations.push(pressureState(m));
        if (walks.has(m.pc) && m.cpu.cpu.iff1) walkedOn++;
        const sp = m.cpu.cpu.sp & 0xffff;
        if (sp >= 0x2f00 && sp < lowSp) lowSp = sp;
        return step();
      };
      m.cpu.hardware.memWrite = (address, value) => {
        if (address >= 0x2f00 && address < lowWrite) lowWrite = address;
        write(address, value);
      };
      m.cpu.cpu.iff1 = m.cpu.cpu.iff2 = 1;
      let result;
      try { result = svc(m, op, drive, index); }
      finally { m.step = step; m.cpu.hardware.memWrite = write; }
      assert.equal(lowSp, lowWrite, 'independent SP and memory-write stack observers agree');
      assert.ok(0x3000 - lowSp <= 24, 'unchanged public caller bound below return word');
      assert.equal(walkedOn, 0, 'cache walks exclude maskable interrupts');
      assert.equal(handlerStates.length, 1);
      assert.equal(handlerStates[0].depth, 1);
      assert.equal(handlerStates[0].busy, 0);
      assert.equal(handlerStates[0].queue.length, failure === 'none' ? m.sym('NLINES') - 1 : m.sym('NLINES'), 'ordinary entry acts before the functional handler');
      assert.ok(allocations.length > 0, 'descriptor work really reaches cache allocation');
      assert.equal(allocations[0].queue.length, failure === 'none' ? m.sym('NLINES') - 1 : m.sym('NLINES'));
      const succeeds = failure === 'none' || (op === 2 && failure === 'head');
      assert.equal(result, succeeds ? 0 : ABI.TN_EBAD);
      assert.equal(m.cpu.cpu.flags.C, succeeds ? 0 : 1);
      const after = pressureState(m);
      const committed = failure === 'none' && op === 2 ? before.entries.slice(0, 1) : before.entries.filter(e => !failed.has(e.block));
      const committedBlocks = new Set(committed.map(e => e.block));
      const retained = before.entries.filter(e => !committedBlocks.has(e.block));
      assert.deepEqual(after.entries, retained, 'all retained dirty tags and complete acknowledged payloads stay in first-dirty order');
      assert.equal(after.dirty.filter(Boolean).length, retained.length, 'no hidden dirty line is lost');
      assert.deepEqual(attempts.filter(a => a.accepted).map(a => a.block), committed.map(e => e.block), 'successful first-dirty progress is ordered and each block commits once');
      assert.equal(attempts[0].block, before.entries[0].block, 'the actual outer-entry attempt starts with the oldest line');
      for (const a of attempts) assert.deepEqual(a.payload, before.entries.find(e => e.block === a.block)?.payload, 'backend attempts contain the acknowledged full block');
      for (const e of before.entries) assert.deepEqual(Array.from(image.subarray(e.block * 512, (e.block + 1) * 512)), committedBlocks.has(e.block) ? e.payload : oldCard.get(e.block));
      if (!succeeds) {
        assert.deepEqual(bytes(m, m.sym('DRVTAB'), 36), table);
        assert.deepEqual(bytes(m, m.sym('DPHTAB'), 64), dph);
        if (op === 2) assert.deepEqual(bytes(m, 0x5000, 32), output, 'failed descriptor work publishes no output');
      } else if (op === 0) {
        assert.equal(m.read(m.sym('DRVIDX') + 2), index + 1);
        assert.equal(m.read(m.sym('DRVTAB') + 2 * 8 + 6), parseContainer(image).volumes[index].geometry);
      } else {
        const descriptor = Array.from(image.subarray(32 + index * 32, 64 + index * 32));
        descriptor[14] = 0xff;
        assert.deepEqual(Array.from(bytes(m, 0x5000, 32)), descriptor);
      }
      t.diagnostic(JSON.stringify({ name, failure, belowReturn: 0x3000 - lowSp, atHandler: handlerStates[0].queue.length, atAllocations: allocations.map(s => s.queue.length), attempts: attempts.map(({ block, accepted }) => ({ block, accepted })), retained: after.queue.length }));
    });
  }
}

