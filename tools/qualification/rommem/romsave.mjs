// Retain both historical assemblies before
// regeneration replaces their inputs.
import assert from 'node:assert/strict';
import {closeSync, fsyncSync, lstatSync, mkdirSync, openSync, readFileSync, writeFileSync} from 'node:fs';
import {join, resolve} from 'node:path';

const ROOT = '/workspace/scratch/p5-dbe53-rom81404/history';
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
  const chunks = [];
  let staged = '';
  let encoded = 0;
  function flush() {
    assert.ok(staged.length <= 16384, 'bounded capture staging');
    if (!staged.length) return;
    const bytes = Buffer.from(staged);
    assert.ok(bytes.length <= 65536, 'bounded capture chunk');
    assert.ok(encoded + bytes.length <= LIMIT, 'complete encoded capture size');
    chunks.push(bytes);
    encoded += bytes.length;
    staged = '';
  }
  function token(text) {
    let offset = 0;
    while (offset < text.length) {
      if (staged.length === 16384) flush();
      let end = Math.min(text.length, offset + 16384 - staged.length);
      // Keep a UTF-16 pair in one conversion.
      if (end < text.length && end > offset &&
          text.charCodeAt(end - 1) >= 0xd800 && text.charCodeAt(end - 1) <= 0xdbff &&
          text.charCodeAt(end) >= 0xdc00 && text.charCodeAt(end) <= 0xdfff) end--;
      if (end === offset) { flush(); continue; }
      staged += text.slice(offset, end);
      offset = end;
      assert.ok(staged.length <= 16384, 'bounded capture staging');
    }
  }
  function indent(depth) { token('  '.repeat(depth)); }
  function tag(item, depth) {
    const byteLength = item.byteLength;
    const data = Buffer.from(item).toString('base64');
    const fields = [['$type', 'Uint8Array'], ['encoding', 'base64'],
      ['byteLength', byteLength], ['data', data]];
    token('{\n');
    for (let index = 0; index < fields.length; index++) {
      indent(depth + 1);
      token(JSON.stringify(fields[index][0]) + ': ');
      token(JSON.stringify(fields[index][1]));
      token(index + 1 === fields.length ? '\n' : ',\n');
    }
    indent(depth); token('}');
  }
  function convert(item, depth) {
    assert.ok(++nodes <= 1000000 && depth <= 128, 'finite capture value');
    if (item === null || typeof item === 'string' || typeof item === 'boolean') {
      token(JSON.stringify(item)); return;
    }
    if (typeof item === 'number') {
      assert.ok(Number.isSafeInteger(item), 'exact finite integer');
      token(JSON.stringify(item)); return;
    }
    assert.ok(typeof item === 'object' && !active.has(item), 'acyclic capture record');
    if (item instanceof Uint8Array) { tag(item, depth); return; }
    assert.ok(Array.isArray(item) || Object.getPrototypeOf(item) === Object.prototype ||
      Object.getPrototypeOf(item) === null, 'plain record or array');
    active.add(item);
    if (Array.isArray(item)) {
      assert.equal(Object.keys(item).length, item.length, 'dense ordinary array');
      const length = item.length;
      token(length ? '[\n' : '[]');
      for (let index = 0; index < length; index++) {
        indent(depth + 1);
        // Match map's captured length and
        // per-index presence checks.
        if (index in item) convert(item[index], depth + 1);
        else token('null');
        token(index + 1 === length ? '\n' : ',\n');
      }
      if (length) { indent(depth); token(']'); }
    } else {
      // Capture entry values once, before
      // visiting their child records.
      const entries = Object.entries(item);
      let count = 0;
      token('{');
      for (const [key, child] of entries) {
        if (child === undefined) {
          assert.equal(key, 'source', 'only the optional source may be absent');
        } else {
          token(count++ ? ',\n' : '\n');
          indent(depth + 1); token(JSON.stringify(key) + ': ');
          convert(child, depth + 1);
        }
      }
      if (count) { token('\n'); indent(depth); }
      token('}');
    }
    active.delete(item);
  }
  convert(value, 0);
  token('\n'); flush();
  const bytes = Buffer.concat(chunks, encoded);
  chunks.length = 0;
  return bytes;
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
