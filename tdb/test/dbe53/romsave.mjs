// Retain both historical assemblies before
// regeneration replaces their inputs.
import assert from 'node:assert/strict';
import {closeSync, fsyncSync, lstatSync, mkdirSync, openSync, readFileSync, writeFileSync} from 'node:fs';
import {join, resolve} from 'node:path';

const ROOT = '/workspace/scratch/p5-dbe53-rom81403/history';
const LIMIT = 16 * 1024 * 1024;
const TOTAL = 128 * 1024 * 1024;
const generated = ['config.asm', 'format.asm', 'font.asm', 'geom.asm'];
let calls = 0;
let written = 0;

function regular(path) {
  const value = lstatSync(path);
  assert.ok(value.isFile() && !value.isSymbolicLink());
  assert.equal(value.mode & 0o777, 0o600);
  assert.ok(value.size <= LIMIT);
  return readFileSync(path);
}

// Preserve typed bytes without turning a
// missing optional field into a value.
function serial(value) {
  let nodes = 0;
  const active = new Set();
  function convert(item, depth) {
    assert.ok(++nodes <= 1000000 && depth <= 128, 'finite capture value');
    if (item === null || typeof item === 'string' || typeof item === 'boolean') return item;
    if (typeof item === 'number') {
      assert.ok(Number.isSafeInteger(item), 'exact finite integer');
      return item;
    }
    assert.ok(typeof item === 'object' && !active.has(item), 'acyclic capture record');
    if (item instanceof Uint8Array) return {$type: 'Uint8Array', encoding: 'base64',
      byteLength: item.byteLength, data: Buffer.from(item).toString('base64')};
    assert.ok(Array.isArray(item) || Object.getPrototypeOf(item) === Object.prototype ||
      Object.getPrototypeOf(item) === null, 'plain record or array');
    active.add(item);
    let output;
    if (Array.isArray(item)) {
      assert.equal(Object.keys(item).length, item.length, 'dense ordinary array');
      output = item.map(child => convert(child, depth + 1));
    } else {
      output = Object.create(null);
      for (const [key, child] of Object.entries(item)) {
        if (child === undefined) {
          assert.equal(key, 'source', 'only the optional source may be absent');
        } else output[key] = convert(child, depth + 1);
      }
    }
    active.delete(item);
    return output;
  }
  return Buffer.from(JSON.stringify(convert(value, 0), null, 2) + '\n');
}

function put(directory, name, bytes) {
  if (typeof bytes === 'string') bytes = Buffer.from(bytes);
  assert.ok(Buffer.isBuffer(bytes) && bytes.length <= LIMIT && written + bytes.length <= TOTAL,
    'complete encoded capture size');
  const fd = openSync(join(directory, name), 'wx', 0o600);
  try { writeFileSync(fd, bytes); fsyncSync(fd); } finally { closeSync(fd); }
  written += bytes.length;
}

export function captureAssembly({root, source, result, d8, writeAtomListing}) {
  assert.equal(root, ROOT);
  assert.equal(source, join(ROOT, 'src'));
  assert.ok(/^[1-9][0-9]*$/.test(process.env.ORIGO_GUARD ?? ''));
  assert.equal(Number(process.env.ORIGO_GUARD), process.ppid);
  assert.equal(process.env.NODE_OPTIONS, '--max-old-space-size=64');
  assert.ok(calls < 2, 'probe and final only');
  const phase = ['probe', 'final'][calls++];
  assert.deepEqual(Object.keys(result).sort(), ['core', 'execution', 'generation', 'memoryLayout', 'native', 'project']);
  assert.equal(result.native.status, 0);
  assert.equal(result.native.carry, 0);
  assert.deepEqual(result.generation.target, {start: 0, capacity: 65535});
  assert.ok(Array.isArray(result.generation.symbols) && Array.isArray(d8.symbols));
  assert.equal(typeof writeAtomListing, 'function');
  const capture = resolve(ROOT, '../capture');
  if (phase === 'probe') mkdirSync(capture, {mode: 0o700});
  const directory = join(capture, phase);
  mkdirSync(directory, {mode: 0o700});
  put(directory, 'project.dat', serial(result.project));
  put(directory, 'generat.dat', serial(result.generation));
  put(directory, 'native.dat', serial({native: result.native, execution: result.execution,
    core: result.core, memoryLayout: result.memoryLayout}));
  put(directory, 'map.dat', serial(d8));
  put(directory, 'symbols.dat', serial(result.generation.symbols));
  put(directory, 'source.lst', writeAtomListing(result.project, result.generation));
  for (const name of generated) put(directory, name, regular(join(source, 'gen', name)));
  const fd = openSync(directory, 'r');
  try { fsyncSync(fd); } finally { closeSync(fd); }
  console.log(JSON.stringify({kind: 'ROM814_CAPTURE', phase, calls, pid: process.pid,
    ppid: process.ppid, guard: process.env.ORIGO_GUARD, nativeStatus: result.native.status,
    nativeCarry: result.native.carry, nativeIntegration: false}));
}
