import assert from 'node:assert/strict';
import { sections } from '../dbg-sym.mjs';

export function verifyDirectory(file) {
  const s = sections(file);
  const stream = s.get(4), labels = s.get(2), index = s.get(5);
  const header = file.subarray(-128);
  let address = header.readUInt16LE(6), base = 0, count = 0, check = 0;
  const seen = new Set();
  let placed = false, statements = 0;
  for (let pos = 0; pos < stream.length;) {
    if (check < index.length) {
      const next = index.readUIntLE(check + 2, 3);
      assert(next >= pos);
      if (next === pos) {
        assert.equal(index.readUInt16LE(check + 10), count);
        check += 16;
      }
    }
    let at = pos;
    const length = stream[at++] || (at += 2, stream.readUInt16LE(at - 2));
    assert(length > 0 && pos + length <= stream.length);
    const kind = stream[at++];
    let size = stream[at++];
    if (size === 255) {
      size = stream.readUInt16LE(at);
      at += 2;
    }
    if ((kind & 31) < 12) statements++;
    if ((kind & 32) && (kind & 31) !== 10) {
      const ref = stream.readUInt16LE(at);
      at += 2 + ((ref >> 14) & 1);
      const local = ref & 32768;
      const id = (ref & 16383) + (local ? base : 0);
      if (!local) {
        base = stream.readUInt16LE(at);
        at += 2;
      }
      const names = s.get(local ? 3 : 1);
      assert(names[id * 16 + 10] & 1);
      const value = names.readUInt16LE(id * 16 + 8);
      if (placed || size) assert.equal(value, address & 65535);
      assert(!seen.has(local + id));
      seen.add(local + id);
      assert.equal(labels.readUInt16LE(count * 4), value);
      assert.equal(labels.readUInt16LE(count * 4 + 2), local + id);
      count++;
    }
    assert(at <= pos + length);
    placed ||= size !== 0;
    address += size;
    pos += length;
  }
  if (statements) assert(check > 0);
  assert.equal(index.length, check);
  assert.equal(labels.length, count * 4);
  assert.equal(address & 65535, header.readUInt16LE(8));
  return count;
}
