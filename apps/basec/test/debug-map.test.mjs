import assert from 'node:assert/strict'
import {debugMap, globals} from '../tools/debug-map.mjs'

const dbg = Buffer.alloc(384)
dbg.set([
  0, 0x50, 1, ...Buffer.from('BAZC    ASM'),
  0, 0x10, 0, 0, 1, 1, 0,
  0x32, 0x01, 10, 1, 0x20, 10, 0,
  0, 0x21, 12, 1,
  0, 0x30, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0,
  0, 0x60, 1, 0, 0, 0,
  0, 1, 16, 1, 12, 0,
  0, 0xff,
])
assert.deepEqual(debugMap(dbg), {
  parts: ['BAZC.ASM'],
  regions: [{addr: 268, kind: 1}],
  stmts: [[256,1], [259,3], [266,4], [268,10], [272,12]].map(
    ([addr,line]) => ({part: 0, addr, line})),
})
dbg.write('TDBG', 256)
dbg[260] = 2
dbg[268] = 1
dbg[270] = 2
// ABC DEF GH, exported at 0100h. The second record is local.
dbg.writeUInt16LE(1600 + 80 + 3, 128)
dbg.writeUInt16LE(6400 + 200 + 6, 130)
dbg.writeUInt16LE(0x1000 + 280 + 8, 132)
dbg.writeUInt16LE(0x100, 134)
assert.deepEqual(globals(dbg), [{name: 'ABCDEFGH', addr: 256}])
