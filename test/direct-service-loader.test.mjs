import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DirectServiceLoader, recordReader } from '../tools/lib/direct-service-loader.mjs';
import { packSvc } from '../tools/lib/svc.mjs';

const put = (bytes, at, value) => { bytes[at] = value & 255; bytes[at + 1] = value >> 8; };
function service({ image = 389, extra = 19, deps = [], fixups = [2, 260], flags = 1 } = {}) {
  const bytes = new Uint8Array(image).fill(0x35);
  bytes[0] = 0x44;
  bytes[3] = flags;
  put(bytes, 8, extra);
  bytes.fill(0, 12, 15);
  bytes.set(Buffer.from('MODEL   '), 17);
  return packSvc(bytes, { INIT: 0x119, REMOVE: 0x119 }, fixups, { deps }).file;
}
function disk(bytes) {
  const out = new Uint8Array(Math.ceil(bytes.length / 128) * 128).fill(0xe7);
  out.set(bytes);
  return out;
}
function model(options = {}) {
  return new DirectServiceLoader({ memory: new Uint8Array(65536).fill(0xa6),
    ceiling: 0xb935, protectedEnd: 0x8100, bentry: 0xc123, ...options });
}
function untouchedOutside(loader, before, base, image) {
  assert.deepEqual(loader.memory.subarray(0, base), before.subarray(0, base));
  assert.deepEqual(loader.memory.subarray(base + image), before.subarray(base + image));
}
function state(loader) {
  return structuredClone({ ceiling: loader.ceiling, owners: loader.owners,
    room: loader.stackRoom, rst7: loader.rst7Busy, records: loader.records });
}

test('two compatible allocations, direct records, mixed tail and reverse unload preserve live memory', () => {
  const loader = model({ records: [{ name: 'PROVIDER', version: 2 }] });
  const before = loader.memory.slice();
  const first = loader.load(recordReader(disk(service())));
  assert.equal(first.base, 0xb700);
  assert.equal(first.pages, 2);
  assert.equal(first.pageWaste, 104);
  assert.equal(first.ceilingSlack, 53);
  assert.equal(first.remainingTpa, 0xb600);
  assert.equal(first.scratchBytes, 128);
  assert.equal(first.io.directRecords, 2);
  assert.equal(first.io.imageBytes, 389);
  untouchedOutside(loader, before, first.base, first.image);
  const afterFirst = loader.memory.slice();
  const second = loader.load(recordReader(disk(service({ deps: [{ name: 'PROVIDER', version: 2 }] }))));
  assert.equal(second.base, 0xb500);
  assert.equal(loader.memory[second.base + 8], first.base / 256);
  untouchedOutside(loader, afterFirst, second.base, second.image);
  assert.throws(() => loader.unload(first.base), /unload refused/);
  loader.unload(second.base);
  assert.equal(loader.ceiling, first.base);
  assert.deepEqual(loader.memory.subarray(first.base), afterFirst.subarray(first.base));
  loader.unload(first.base);
  assert.equal(loader.ceiling, 0xb935);
  assert.deepEqual(loader.memory.subarray(0, 0x8100), before.subarray(0, 0x8100));
  assert.throws(() => loader.unload(), /unload refused/);
});

test('actual nonaligned ceiling, exact protected boundary and one-byte overlap', () => {
  const file = disk(service({ image: 256, extra: 256, fixups: [2] }));
  const exact = model({ ceiling: 0x8235, protectedEnd: 0x8000 });
  assert.equal(exact.load(recordReader(file)).base, 0x8000);
  const overlap = model({ ceiling: 0x8235, protectedEnd: 0x8001 });
  const before = overlap.memory.slice();
  assert.throws(() => overlap.load(recordReader(file)), /overlaps protected/);
  assert.deepEqual(overlap.memory, before);
  const floor = model({ ceiling: 0x7bff, protectedEnd: 0x100 });
  assert.throws(() => floor.load(recordReader(file)), /below service floor/);
  const fitsFloor = model({ ceiling: 0x7c00, protectedEnd: 0x100 });
  assert.equal(fitsFloor.load(recordReader(file)).base, 0x7a00);
});

test('image reduction within a page does not free target space', () => {
  const a = model().load(recordReader(disk(service({ image: 300, extra: 0, fixups: [2] }))));
  const b = model().load(recordReader(disk(service({ image: 299, extra: 0, fixups: [2] }))));
  assert.equal(a.base, b.base);
  assert.equal(a.remainingTpa, b.remainingTpa);
  assert.equal(b.pageWaste, a.pageWaste + 1);
});

test('metadata crossing records stays in scratch, extra RAM is not cleared, trailing records ignored', () => {
  const file = service({ image: 130, extra: 1, fixups: [1],
    deps: Array.from({ length: 29 }, () => ({ name: 'RECORD', version: 1 })) });
  const loader = model({ records: [{ name: 'RECORD', version: 1 }] });
  const before = loader.memory.slice();
  const padded = new Uint8Array(disk(file).length + 128).fill(0xff);
  padded.set(disk(file));
  let calls = 0;
  const reader = recordReader(padded);
  const loaded = loader.load(target => { calls += 1; return reader(target); });
  assert.equal(calls, Math.ceil(file.length / 128));
  assert.equal(loaded.io.directRecords, 0);
  untouchedOutside(loader, before, loaded.base, loaded.image);
});

test('all record-edge image sizes confine DMA, including a failed DMA that writes its whole record', () => {
  for (const image of [26, 127, 128, 129, 255, 256, 257, 511, 512, 513]) {
    const loader = model(), before = loader.memory.slice();
    const read = recordReader(disk(service({ image, extra: 0, fixups: [0] })));
    const loaded = loader.load(target => {
      assert.equal(target.length, 128);
      return read(target);
    });
    untouchedOutside(loader, before, loaded.base, image);
  }
  const loader = model(), before = loader.memory.slice(), prior = state(loader);
  const read = recordReader(disk(service()));
  let calls = 0;
  assert.throws(() => loader.load(target => {
    if (++calls === 2) {
      target.fill(0xdd);
      return 8;
    }
    return read(target);
  }), /read error 8/);
  assert.deepEqual(state(loader), prior);
  untouchedOutside(loader, before, 0xb700, 389);
});

test('delta 255 advances without patch; zero gap preserves existing v4 semantics', () => {
  const file = service({ image: 600, extra: 0, fixups: [255, 256] });
  const loader = model();
  const loaded = loader.load(recordReader(disk(file)));
  assert.equal(loader.memory[loaded.base + 25 + 254], 0x35);
  assert.equal(loader.memory[loaded.base + 25 + 255], (0x35 + loaded.base / 256) & 255);
  const zero = service({ fixups: [] });
  put(zero, 10, 1);
  const withGap = new Uint8Array(zero.length + 1);
  withGap.set(zero);
  const second = model();
  const owner = second.load(recordReader(disk(withGap)));
  assert.equal(second.memory[owner.base + 24], (0x20 + owner.base / 256) & 255);
});

test('damaged headers, execution entries, flags and resource bounds reject', () => {
  for (const [change, error] of [
    [f => { f[0] = 0; }, /magic/],
    [f => { f[1] = 3; }, /format/],
    [f => put(f, 4, 24), /INIT or REMOVE/],
    [f => put(f, 15, 389), /INIT or REMOVE/],
    [f => put(f, 6, 24), /INIT or REMOVE/],
    [f => put(f, 8, 65535), /overflows/],
    [f => { f[3] = 2; }, /restart claim/],
    [f => { f[12] = 9; }, /stack allowance/],
    [f => { f.set([69, 88, 1], 25); put(f, 29, 389); }, /execution entry/],
  ]) {
    const loader = model();
    const file = service();
    change(file);
    const before = state(loader);
    assert.throws(() => loader.load(recordReader(disk(file))), error);
    assert.deepEqual(state(loader), before);
  }
});

test('dependency, malformed relocation and every truncated record recover without publishing an owner', () => {
  const badReloc = service({ image: 130, fixups: [] });
  put(badReloc, 10, 1);
  const beyond = new Uint8Array(badReloc.length + 1);
  beyond.set(badReloc);
  beyond[badReloc.length] = 106; // 24 + 106 is exactly the image end.
  const normal = disk(service());
  const failures = [
    [disk(service({ deps: [{ name: 'ABSENT', version: 1 }] })), /missing dependency/],
    [disk(service({ deps: [{ name: 'OLD', version: 2 }] })), /missing dependency/],
    [disk(beyond), /relocation outside/],
    ...Array.from({ length: normal.length / 128 }, (_, i) => [normal.subarray(0, i * 128), /truncated/]),
    [normal.subarray(0, normal.length - 1), /record read error/],
  ];
  for (const [file, error] of failures) {
    const loader = model({ records: [{ name: 'OLD', version: 1 }] });
    const existing = loader.load(recordReader(normal));
    const before = loader.memory.slice(), prior = state(loader);
    assert.throws(() => loader.load(recordReader(file)), error);
    assert.deepEqual(state(loader), prior);
    // A failed transfer may dirty its free image interval, never its peers.
    untouchedOutside(loader, before, existing.base - 512, 389);
    const recovered = loader.load(recordReader(normal));
    assert.equal(recovered.base, existing.base - 512);
    loader.unload();
    loader.unload();
    assert.equal(loader.ceiling, 0xb935);
  }
});

test('I/O failure after a successful relocation leaves only uncommitted bytes dirty', () => {
  const file = service({ image: 300, fixups: Array.from({ length: 200 }, (_, i) => i) });
  const loader = model(), before = loader.memory.slice(), prior = state(loader);
  const read = recordReader(disk(file));
  let calls = 0;
  assert.throws(() => loader.load(target => ++calls === 4 ? 7 : read(target)), /read error 7/);
  assert.deepEqual(state(loader), prior);
  untouchedOutside(loader, before, 0xb700, 300);
  assert.notEqual(loader.memory[0xb700 + 25], file[25]);
  assert.equal(loader.load(recordReader(disk(file))).base, 0xb700);
});

test('stack budgets accumulate, RST 7 conflicts and nonremovable owners refuse', () => {
  const loader = model();
  const file = service({ flags: 0x81 });
  file[12] = 5;
  loader.load(recordReader(disk(file)));
  assert.deepEqual(loader.stackRoom, [3, 12, 12]);
  assert.throws(() => loader.load(recordReader(disk(file))), /restart claim/);
  file[3] = 1;
  assert.throws(() => loader.load(recordReader(disk(file))), /stack allowance/);
  loader.unload();
  assert.equal(loader.rst7Busy, false);
  assert.deepEqual(loader.stackRoom, [8, 12, 12]);
  loader.load(recordReader(disk(service({ flags: 0 }))));
  assert.throws(() => loader.unload(), /unload refused/);
});
