// Build the token program twice and compare. It is dist/BASE.COM.
// node tools/token-build.mjs TECOS TAS TAS.COM
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {mkdirSync,writeFileSync} from 'node:fs'
import {resident} from './resident.mjs'

const {bytes,s}=resident()
assert.deepEqual(resident().bytes,bytes,'assembly did not repeat')
mkdirSync('build',{recursive:true})
writeFileSync('build/packed.com',bytes)
writeFileSync('build/packed.json',JSON.stringify(s))
console.log({file:bytes.length,available:0xb600-s.TEXTBASE,sha256:createHash('sha256').update(bytes).digest('hex')})
