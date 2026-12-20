// Run with node base/build.mjs /path/to/tas [TAS.COM].
import assert from 'node:assert/strict'
import { mkdirSync, writeFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { createHash } from 'node:crypto'

const [tas, com] = process.argv.slice(2)
assert(tas, 'supply the TAS checkout')
const { assemble } = await import(resolve(tas, 'tools/tas.mjs'))
const { symbols } = await import(resolve(tas, 'tools/dbg-sym.mjs'))
const dir = fileURLToPath(new URL('src/', import.meta.url))
const output = fileURLToPath(new URL('build/', import.meta.url))
const build = async () => {
  const result = await assemble({ dir, root: 'baz.asm', out: 'BASE.COM', com })
  assert.equal(result.code, 0, result.console.slice(-240))
  assert(result.dbg, 'missing debug symbols')
  return result
}
const { bytes, dbg } = await build()
const s = Object.fromEntries(symbols(dbg))
assert.equal(s.IMAGEEND, bytes.length + 256)
assert.equal(s.LOADTOP - s.LDSTACK, 256)
assert.equal(s.VSTKEND - s.VSTK, 160)
// The bound console and arithmetic routines contain absolute calls.
const fixed = { RT_CTX:0x1c8, GORAIS:0x1e4, QHOOK:0x1e7, DHOOK:0x20d,
  OHOOK:0x233, F32LOAD:0x251, F32UNA:0x273, F32BIN:0x59a, FWORK:0x5e5 }
for (const [key,value] of Object.entries(fixed)) assert.equal(s[key],value,key)
assert.equal(s.INBUF+82,s.MQ)
assert.equal(s.MQSUM+1,s.BZSTACK)
assert.equal(s.BZSTACK-s.WORK,137)
assert.equal(s.FNROOM,2048)
for (const [index,letter] of Array.from('ABCDEFGHIJKLMNOPQRSTUVWXYZ').entries()) {
  const base = index < 13 ? s.KWNOLIST : s.KWL_N-1
  assert.equal(bytes[base-256],0)
  const offset = (s['KWL_'+letter] ?? base) - base
  assert.equal(bytes[s.KEYWORDS-256+index],offset,letter)
}
const stack = s.BZSTKTOP - s.BZSTACK
assert(stack >= 2092, 'execution stack too small')
for (const [i, name] of ['EXPR','NUMTOP','VARCELL','DROPSLOT','RSTEND'].entries()) {
  const offset = 184 + 3 * i
  assert.equal(bytes[offset], 0xc3)
  assert.equal(bytes[offset+1] + 256 * bytes[offset+2], s[name], name)
}
const file = Buffer.alloc(Math.ceil(bytes.length / 128) * 128)
console.log({ resident: bytes.length, file: file.length, stack, available: 0xb600-s.TEXTBASE,
  sha256: createHash('sha256').update(bytes).digest('hex') })
assert(file.length <= 20480, 'interpreter exceeds 20 KiB')
assert.deepEqual((await build()).bytes, bytes, 'assembly did not repeat')
file.set(bytes)
mkdirSync(output, { recursive: true })
writeFileSync(output+'BASE.COM', file)
writeFileSync(output+'BASE.TBG', dbg)
writeFileSync(output+'symbols.json', JSON.stringify(s))
