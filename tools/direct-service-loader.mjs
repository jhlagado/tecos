#!/usr/bin/env node
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { basename, resolve } from 'node:path';
import { createHash } from 'node:crypto';
import { createZ80Runtime } from '@jhlagado/debug80-runtime/z80/runtime';
import { DirectServiceLoader, recordReader } from './lib/direct-service-loader.mjs';
import { packSvc } from './lib/svc.mjs';

const root = resolve(import.meta.dirname, '..');
const sha = bytes => createHash('sha256').update(bytes).digest('hex');
const rom = readFileSync(resolve(root, 'build/tecos/tecos.rom'));
const debug = JSON.parse(readFileSync(resolve(root, 'build/tecos/tecos.d8.json')));
const symbols = new Map(debug.symbols.map(s => [s.name.toUpperCase(), s.address ?? s.value]));
const at = name => {
  assert.ok(symbols.has(name), `missing ROM symbol ${name}`);
  return symbols.get(name);
};
const word = (bytes, at) => bytes[at] | bytes[at + 1] << 8;
const put = (bytes, at, value) => { bytes[at] = value & 255; bytes[at + 1] = value >> 8; };
const disk = bytes => {
  const out = new Uint8Array(Math.ceil(bytes.length / 128) * 128).fill(0x1a);
  out.set(bytes);
  return out;
};
// This is the two-volume reference stub, not the three-drive starter card.
const census = JSON.parse(readFileSync(resolve(root, 'build/tecos/census.json')));
assert.equal(census.sha256, sha(rom), 'census belongs to the built ROM');
const ceiling = census.ram.bdosVector;
const protectedEnd = 0x8100;
const makeModel = memory => new DirectServiceLoader({ memory, ceiling, protectedEnd, bentry: at('BENTRY') });

function compare(file, name) {
  const physical = disk(file);
  const memory = new Uint8Array(65536).fill(0xa6);
  memory.set(rom, 0xc000);
  const before = memory.slice();
  const loader = makeModel(memory);
  const result = loader.load(recordReader(physical));
  assert.deepEqual(memory.subarray(0, result.base), before.subarray(0, result.base));
  assert.deepEqual(memory.subarray(result.base + result.image), before.subarray(result.base + result.image));

  // Execute unchanged ROM SVCLOAD in a flat Z80 harness with the ordinary
  // staged file. Stop at its first callback, before INIT or any service code.
  const staged = before.slice();
  staged.set(physical, 0x100);
  put(staged, at('LOADTOP'), 0x100 + physical.length);
  put(staged, at('PZTOP'), ceiling);
  put(staged, at('REGHEAD'), 0);
  staged[at('SVCHEAD')] = 0;
  staged[at('SVCBSY')] = 0;
  staged[0x38] = 0;
  const cpu = createZ80Runtime({ memory: staged, startAddress: at('SVCLOAD') });
  const executed = cpu.hardware.memory;
  cpu.cpu.sp = 0x7000;
  put(executed, 0x7000, 0x60);
  let tstates = 0;
  while (cpu.cpu.pc !== at('SVCCALL') && cpu.cpu.pc !== 0x60) {
    const step = cpu.step();
    tstates += step.cycles ?? 0;
    assert.ok(!step.halted && tstates < 10_000_000, 'ROM loader must reach pre-INIT boundary');
  }
  assert.equal(cpu.cpu.pc, at('SVCCALL'), 'ROM rejected the unchanged service');
  assert.equal(word(executed, 6), result.base);
  assert.deepEqual(executed.subarray(result.base, result.base + result.image),
    memory.subarray(result.base, result.base + result.image), 'resident bytes match executed ROM before INIT');
  const stagingChangedProtected = !Buffer.from(executed.subarray(0x100, 0x100 + physical.length))
    .equals(Buffer.from(before.subarray(0x100, 0x100 + physical.length)));
  assert.ok(stagingChangedProtected);
  const residentSha256 = sha(memory.subarray(result.base, result.base + result.image));
  loader.unload();
  assert.equal(loader.ceiling, ceiling);
  return { name, fileBytes: file.length, fileSha256: sha(file),
    imageBytes: result.image, extraBytes: result.extra,
    relocationBytes: word(file, 10), dependencyBytes: file[2] * 9,
    occupiedPages: result.pages, occupiedBytes: result.pages * 256,
    pageWasteBytes: result.pageWaste, ceilingSlackBytes: result.ceilingSlack,
    base: result.base, remainingTpaBytes: result.remainingTpa,
    freeAboveProtectedBytes: result.freeAboveProtected,
    scratchBytes: result.scratchBytes, io: result.io,
    residentSha256, romPreInitBytesEqual: true, romLoaderTstates: tstates,
    stagingBytesInProtectedTpa: physical.length,
    directProtectedMemoryIntact: true, modelUnloadRestoredCeiling: true };
}

const bytes = new Uint8Array(389).fill(0x35);
bytes[0] = 0x44;
bytes[3] = 1;
bytes.fill(0, 8, 15);
bytes.set(Buffer.from('MODEL   '), 17);
const synthetic = packSvc(bytes, { INIT: 0x119, REMOVE: 0x119 }, [2, 260]).file;
const results = [compare(synthetic, 'synthetic'), ...process.argv.slice(2).map(path => compare(readFileSync(path), basename(path)))];
const lifo = makeModel(new Uint8Array(65536).fill(0xa6));
const first = lifo.load(recordReader(disk(synthetic)));
const second = lifo.load(recordReader(disk(synthetic)));
lifo.unload(second.base);
lifo.unload(first.base);
assert.equal(lifo.ceiling, ceiling);
let pairRejected = null;
if (process.argv.length === 4) {
  const pair = makeModel(new Uint8Array(65536).fill(0xa6));
  pair.load(recordReader(disk(readFileSync(process.argv[2]))));
  assert.throws(() => pair.load(recordReader(disk(readFileSync(process.argv[3])))), error => {
    pairRejected = error.message;
    return /below service floor/.test(error.message);
  });
}
console.log(JSON.stringify({ romSha256: sha(rom), ceiling, protectedEnd,
  floor: 0x7a00, results, syntheticLifo: [first.base, second.base, first.base, ceiling],
  suppliedPairRejection: pairRejected }, null, 2));
