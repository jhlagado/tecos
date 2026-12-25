import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {boot,at,cursorRow} from './res-boot.mjs'

const packed = 'build/packed.com'
const map = 'build/packed.json'
const symbols = JSON.parse(readFileSync(map))
const on = at(packed, map)
const {m,disk} = boot({
  'BASE.COM': readFileSync(packed),
  'QUIT.BAS': Buffer.from('10 REM ORIGINAL\r\n\x1a'),
  'OTHER.BAS': Buffer.from('10 REM KEEP\r\n\x1a'),
  'SAFE.BAS': Buffer.from('10 REM ORIGINAL\r\n\x1a'),
  'SAFE.~B2': Buffer.from('10 REM RECOVERY\r\n\x1a'),
})
const file = name => Buffer.from(disk.read(name)).toString().split('\x1a')[0]
const wait = () => m.runUntil(() => on(m,'EDKEY'),100e6,'editor input')
function keys(input) {
  m.type(input)
  if (on(m,'EDKEY')) m.runUntil(() => !on(m,'EDKEY'),1e5,'key received')
  wait()
}
function quit(answer) {
  keys('\x11')
  m.type(answer)
  m.runUntil(() => m.ready(),100e6,'shell after quit')
}

keys('BASE QUIT\r')
keys('20 REM ADDED\r')
const row = cursorRow(m,symbols)
keys('\x11')
keys('\x1b')
assert.equal(file('QUIT.BAS'),'10 REM ORIGINAL\r\n')
assert.equal(cursorRow(m,symbols),row)
keys('\x0bOTHER.BAS\r')
keys('n')
assert.equal(file('OTHER.BAS'),'10 REM KEEP\r\n')
quit('y')
assert.match(file('QUIT.BAS'),/20 REM ADDED/)
keys('BASE QUIT\r')
keys('30 REM DISCARD')
quit('N')
assert.doesNotMatch(file('QUIT.BAS'),/30 REM DISCARD/)

keys('BASE SAFE\r')
keys('20 REM ADDED\r')
const step = m.step.bind(m)
let failedLookup = false
m.step = () => {
  const cpu = m.cpu.cpu
  if (!failedLookup && m.pc === symbols.IOFILE && cpu.c === 15) {
    const fcb = m.read(symbols.FCBAT) + 256*m.read(symbols.FCBAT+1)
    const ext = String.fromCharCode(...[9,10,11].map(i=>m.read(fcb+i)))
    if (ext === '~B2') {
      failedLookup = true
      cpu.a = 255
      cpu.h = 1
      cpu.pc = m.read(cpu.sp) + 256*m.read(cpu.sp+1)
      cpu.sp += 2
    }
  }
  return step()
}
keys('\x13')
assert(failedLookup)
assert.equal(file('SAFE.~B2'),'10 REM RECOVERY\r\n')
assert.equal(file('SAFE.BAS'),'10 REM ORIGINAL\r\n')
assert(m.read(symbols.DIRTY))
