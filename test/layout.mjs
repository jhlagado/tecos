// Verify both include trees and all three deliverables from a fresh build.
import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync, readdirSync } from 'node:fs'
import { compilerInputs, includePath } from '../tools/sources.mjs'

const files = new Set(readdirSync('src/base').filter(n => /\.(asm|inc)$/.test(n)))
function visit(name) {
  assert(files.delete(name), 'missing or repeated BASE input ' + name)
  const text = readFileSync('src/base/' + name, 'latin1')
  for (const [, child] of text.matchAll(/^%include\s+"([^"]+)"/gim)) visit(child.toLowerCase())
}
visit('base.asm')
assert.equal(files.size, 0, 'unused BASE inputs ' + [...files])

const receipt = JSON.parse(readFileSync('src/compiler/compiler-build.json'))
const hash = text => createHash('sha256').update(text).digest('hex')
const {source, includes} = compilerInputs()
assert.equal(hash(source), receipt.sourceSha256)
assert.deepEqual(Object.fromEntries(Object.entries(includes).map(([name, text]) =>
  [includePath(name), hash(text)])), receipt.includeSourceHashes)
assert.deepEqual(readFileSync('build/rtl.inc'), readFileSync('src/generated/rtl.inc'))
for (const name of ['BASE.COM', 'BASEC.COM', 'BASEC.RTL']) {
  const file = readFileSync('build/' + name)
  assert.equal(hash(file), hash(readFileSync('dist/' + name)), name)
  console.log(name, file.length, hash(file))
}
