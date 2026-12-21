// Physical-order experiment. Build both tools in a temporary tree.
// Keep the pinned compiler receipt and the normal build untouched.
import assert from 'node:assert/strict'
import { cpSync, mkdtempSync, readFileSync, writeFileSync, rmSync } from 'node:fs'
import { execFileSync } from 'node:child_process'
import { resolve, join } from 'node:path'
import { tmpdir } from 'node:os'
import { createHash } from 'node:crypto'
const [root,tas,com] = process.argv.slice(2).map(p=>resolve(p))
const { Machine, symbolsFromD8 } = await import(root+'/host/machine.mjs')
const { parseContainer, findVolume, volumePayload } = await import(root+'/tools/lib/container.mjs')
const { CpmVolume } = await import(root+'/tools/lib/cpmfs.mjs')
const tmp = mkdtempSync(join(tmpdir(),'base-order-'))
const read = p => readFileSync(join(tmp,p))
const sha = b => createHash('sha256').update(b).digest('hex')
function patch(file,from,to) {
  const before = read(file).toString('latin1')
  const after = before.replace(from,to)
  assert.notEqual(before,after,String(from))
  writeFileSync(join(tmp,file),after,'latin1')
}
function build() {
  for (const folder of ['src','tools','dist']) cpSync(folder,join(tmp,folder),{recursive:true})
  // PEnd is not yet terminated at the next line. Check the existing
  // headers only and leave DE holding the incoming label.
  patch('src/base/bztoken.asm',/; Above the last number[^]*?blFirst:/,`  ld hl,(ProgBase)
blCheck:
  ld bc,(PEnd)
  or a
  sbc hl,bc
  add hl,bc
  jr z,blFirst
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  ld a,(hl)
  inc hl
  cp e
  jr nz,blSkip
  ld a,(hl)
  cp d
  jp z,order
blSkip:
  dec hl
  dec hl
  dec hl
  add hl,bc
  jr blCheck
blFirst:`)
  patch('src/base/bztoken.asm',/MsgOrd:[^]*?13,10,"\$"/,'MsgOrd:   DB    "Duplicate line",13,10,"$"')
  patch('src/base/bzrst.asm',/lrtLoop:[^]*?  call findLine/, `lrtLoop:
  inc hl
  ld a,(hl)
  cp 32
  jr z,lrtNext
  sub '0'
  cp 10
  jp nc,unDefErr
  ld c,a
  ld a,d
  cp 25
  jp nc,unDefErr
  ld a,c
  call mulDigit
lrtNext:
  djnz lrtLoop
  call findLine`)
  // Apply after receipt verification, just like the channel extension.
  patch('tools/compiler.mjs','    let text = checked(compilerSource(name), hash)',String.raw`    let text = checked(compilerSource(name), hash)
    if (name === 'lines.asm') {
      text = text.replace(/  jr c,lMissing[^\n]*\n/, '')
      assert(!text.includes('jr c,lMissing'))
    }
    if (name === 'scan.asm') {
      text = text.replace(/  ld a,\(LINSEEN\)[^]*?firstLin:/,
        '  ld a,(PASS)\n  cp 1\n  jr nz,firstLin\n  ld de,(NUMBER)\n  call lLookup\n  jp nc,orderErr\nfirstLin:')
      assert(text.includes('jp nc,orderErr'))
    }
    if (name === 'data.asm') {
      text = text.replace(/OrdMsg:[^]*?13,10,"\$"/,'OrdMsg:   DB    "Duplicate line",13,10,"$"')
    }`)
  for (const tool of ['build','compiler']) execFileSync(process.execPath,['tools/'+tool+'.mjs',tas,com],{cwd:tmp})
}
const data = name => readFileSync(root+'/dist/'+name)
const rom = data('tecos.rom'), card = data('starter.img')
assert.equal(sha(card),'d6171e5b69ea83093fe95ae404786e742f4b82ca76aa17287ece63a57de5e8a3')
const symbols = symbolsFromD8(JSON.parse(data('tecos.d8.json')))
function trial(src,expected,duplicate=false) {
  const image = Uint8Array.from(card)
  const v = findVolume(parseContainer(image),'BASIC')
  const disk = new CpmVolume(volumePayload(image,v),v.g)
  for (const name of ['BASE.COM','BASEC.COM']) {
    disk.erase(name)
    disk.write(name,read('build/'+name))
  }
  disk.write('ORDER.BAS',Buffer.from(src+'\n'),{text:true})
  const m = new Machine({rom,symbols,sdImage:image,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')})
  m.runUntil(()=>m.ready(),100e6,'boot')
  m.command('CD A:BASIC')
  const compiled = m.command('BASEC ORDER',{maxCycles:500e6})
  const ok = disk.list().some(f=>f.name==='ORDER.COM')
  assert.equal(ok,!duplicate,compiled)
  const native = ok ? m.command('ORDER') : compiled
  const s = JSON.parse(read('build/symbols.json'))
  m.type('BASE ORDER\r')
  m.runUntil(()=>m.pc===s.EDKEY,100e6,'open')
  const from = m.output.length
  m.type('\x12')
  m.runUntil(()=>m.pc===s.EDKEY,100e6,'run')
  const base = m.text(from)
  for (const out of [native,base]) {
    assert.match(out,expected)
    assert.doesNotMatch(out,/BAD/)
  }
  return {source:src,base:base.match(expected)[0],compiler:native.match(expected)[0]}
}
try {
  build()
  const probes = [
    trial('100 PRINT "A";:GOTO 32768 :END\n0 PRINT "C":END\n32768 PRINT "B";:GOTO 0',/ABC/),
    trial('90 GOSUB 63999 :PRINT "K":END\n63999 PRINT "O";:RETURN',/OK/),
    trial('60 ON 2 GOTO 10,32767\n10 PRINT "BAD":END\n32767 IF 1 THEN 20 ELSE 10\n50 PRINT "BAD":END\n20 PRINT "GOOD"',/GOOD/),
    trial('60 ON ERROR GOTO 30\n50 PRINT 1/0\n20 PRINT "DONE":END\n30 PRINT "TRAP";:RESUME 20',/TRAPDONE/),
    trial('90 PRINT "P";\n10 PRINT "H";\n0 PRINT "Y":END',/PHY/),
    trial('30 ON ERROR GOTO 0:GOTO 0\n20 PRINT "BAD":END\n0 PRINT "ZERO":END',/ZERO/),
    trial('3 END\n2 END\n3 END',/duplicate line/i,true)
  ]
  console.log(JSON.stringify({images:['BASE.COM','BASEC.COM'].map(name=>sha(read('build/'+name))),probes},null,2))
} finally {
  rmSync(tmp,{recursive:true,force:true})
}
