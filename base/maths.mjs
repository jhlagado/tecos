// Exercise the actual Z80 entry points against the existing f32 oracle.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'
const { createZ80Runtime } = await import(resolve(process.argv[2],
  'node_modules/@jhlagado/debug80-runtime/dist/z80/runtime.js'))
const read = path => readFileSync(new URL(path, import.meta.url))
const { rows } = JSON.parse(read('../test/f32-math-targets.json'))

function runner(stock) {
  const s = JSON.parse(read('build/symbols.json'))
  const machine = createZ80Runtime({ memory: new Uint8Array(65536), startAddress: 0 }, 0)
  const mem = Buffer.from(machine.hardware.memory.buffer)
  if (stock) {
    for (const file of ['bazrt','bazmf']) {
      const source = read('../src/generated/'+file+'.inc').toString()
      for (const [,name,hex] of source.matchAll(/^(MF_FN|MF_POW|GORAIS) +EQU +\$([A-F0-9]+)/gm))
        s[name] = parseInt(hex,16)
    }
    s.BZSTKTOP = 0x7800
    s.BZSTACK = 0x7000
  }
  mem.set(read(stock ? '../oracle/BAZ.COM' : 'build/BASE.COM'), 256)
  const entries = ['sqrt', null, 'log', 'exp', 'cos', 'sin', 'tan', 'atan']
  const traps = new Map([[s.QHOOK,'ILLEGAL QUANTITY'],[s.OHOOK,'OVERFLOW'],[s.DHOOK,'DIVISION BY ZERO']])
  if (stock) traps.clear()
  return row => {
    const { function: fn, argumentBits, rightBits } = row
    const c = machine.cpu
    const power = fn === 'power'
    assert(power || entries.includes(fn))
    mem.writeUInt32LE(parseInt(argumentBits,16), 0x9000)
    mem.writeUInt32LE(parseInt(rightBits || '0',16), 0x9100)
    mem.writeUInt16LE(0x8000, s.BZSTKTOP-2)
    Object.assign(c, { pc: power ? s.MF_POW : s.MF_FN, sp: s.BZSTKTOP-2,
      h: 0x90, l: 0, d: 0x91, e: 0, a: power ? 0 : entries.indexOf(fn) })
    let cycles = 0
    while (c.pc !== 0x8000 && c.pc !== s.GORAIS && !traps.has(c.pc)) {
      cycles += machine.step().cycles
      assert(cycles < 3000000, JSON.stringify(row))
      assert(c.sp >= s.BZSTACK)
    }
    const address = 256*c.d + c.e
    const actual = c.pc === s.GORAIS
      ? mem.toString('ascii',address+1,address+c.b).split(' ERROR')[0]
      : traps.get(c.pc) ?? mem.readUInt32LE(0x9000).toString(16).padStart(8,'0')
    if (c.pc === 0x8000) assert.equal(c.sp, s.BZSTKTOP)
    return actual
  }
}

const reference = runner(true)
const candidate = runner(false)
const max = {}
const failures = []
const outsideRange = []
const changes = []
for (const row of rows) {
  const { function: fn, argumentBits, result } = row
  const original = reference(row)
  const actual = candidate(row)
  if (actual !== original) changes.push({ ...row, original, actual })
  // D7 specifies the trig accuracy range. Outside it, require
  // identical behaviour to the distributed interpreter.
  const input = Buffer.from(argumentBits,'hex').readFloatBE()
  if (['sin','cos','tan'].includes(fn) && Math.abs(input) > 6400) {
    assert.equal(actual, original, JSON.stringify(row))
    outsideRange.push({ ...row, actual })
    continue
  }
  if (/^[0-9a-f]{8}$/.test(result) && /^[0-9a-f]{8}$/.test(actual)) {
    const distance = Math.abs(parseInt(actual,16) - parseInt(result,16))
    max[fn] = Math.max(max[fn] || 0, distance)
    if (distance <= (fn === 'sqrt' ? 0 : 4)) continue
  }
  if (result !== actual) failures.push({ ...row, actual })
}
console.log(JSON.stringify({ cases: rows.length, max, outsideRange, changes, failures }, null, 2))
assert.equal(rows.length, 108)
assert.equal(failures.length, 0)
