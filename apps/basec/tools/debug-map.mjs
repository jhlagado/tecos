// The original TAS harness emits a format 2 statement stream.
// BASE's current TBG uses the TAS checkout's own symbol reader.
import assert from 'node:assert/strict'

export function debugMap(dbg) {
  const stmts = [], parts = [], regions = []
  let i = 0, addr = 0, line = 0, part = 0
  const byte = () => dbg.readUInt8(i++)
  const word = () => { i += 2; return dbg.readUInt16LE(i - 2) }
  while (true) {
    const delta = byte()
    if (delta) {
      addr = delta >> 4 ? addr + (delta >> 4) : word()
      line = delta & 15 ? line + (delta & 15) : word()
    } else {
      const tag = byte()
      if (tag === 0xff) return { stmts, parts, regions }
      if ((tag & 0xf0) === 0x20) {
        regions.push({ addr: word(), kind: tag & 15 })
        continue
      }
      if (tag === 0x30) { const count = word(); i += count * 8; continue }
      if (tag === 0x60) { i += 4; continue }
      if (tag === 0x50) {
        for (let n = byte(); n; n--, i += 11) {
          const stem = dbg.toString('latin1', i, i + 8).trim()
          parts.push(stem + '.' + dbg.toString('latin1', i + 8, i + 11).trim())
        }
        continue
      }
      if (tag === 0x10) part = byte()
      else assert.equal(tag, 1, 'unknown statement tag ' + tag)
      addr = word()
      line = word()
    }
    stmts.push({ part, line, addr })
  }
}

// Each global has an eight-character name in three radix-40 words.
export function globals(dbg) {
  const header = dbg.subarray(-128)
  assert.equal(header.toString('latin1', 0, 4), 'TDBG')
  assert.equal(header[4], 2)
  const alphabet = ' ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_'
  const labels = []
  let pos = header.readUInt16LE(12) * 128
  for (let n = header.readUInt16LE(14); n; n--, pos += 8) {
    if (!(dbg[pos + 5] & 0x10)) continue
    let name = ''
    for (const offset of [0, 2, 4]) {
      const value = dbg.readUInt16LE(pos + offset) & (offset === 4 ? 0x7ff : 0xffff)
      if (offset !== 4) name += alphabet[Math.floor(value / 1600)]
      name += alphabet[Math.floor(value / 40) % 40] + alphabet[value % 40]
    }
    labels.push({ name: name.trim(), addr: dbg.readUInt16LE(pos + 6) })
  }
  return labels
}
