import { pressEnd } from './keys.mjs'
// Run BASIC programs from a fresh disk, with no library or TED files.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { resolve } from 'node:path'

const root = resolve(process.argv[2])
const { Machine, symbolsFromD8 } = await import(root+'/host/machine.mjs')
const { parseContainer, findVolume, volumePayload } = await import(root+'/tools/lib/container.mjs')
const { CpmVolume } = await import(root+'/tools/lib/cpmfs.mjs')
const rom = readFileSync(root+'/dist/tecos.rom')
const symbols = symbolsFromD8(JSON.parse(readFileSync(root+'/dist/tecos.d8.json')))
const disk = readFileSync(root+'/dist/starter.img')
const binary = readFileSync(new URL('../build/BASE.COM', import.meta.url))

function boot(source, primeSerial = false) {
  const image = new Uint8Array(disk)
  const volume = findVolume(parseContainer(image), 'A')
  const files = new CpmVolume(volumePayload(image,volume),volume.g,{ readOnly:false })
  for (const { name } of files.list())
    if (['BASE.COM','M.BAS','TED.SES','TED.ERR','BAZC.RTL','BASEC.RTL'].includes(name)) files.erase(name)
  files.write('BASE.COM',binary)
  files.write('M.BAS',Buffer.from(source+'\n'),{text:true})
  const m = new Machine({rom,symbols,sdImage:image,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')})
  m.runUntil(()=>m.ready(),100e6,'boot')
  // Exercise the serial console first so the UART has received its priming byte.
  if (primeSerial) {
    m.command('CON TTY')
    m.command('CON VDP 40')
  }
  return { m, files }
}

function run(source, input, port, measure) {
  const { m, files } = boot(source)
  const reads = [42, 0, 1, 128, 128, 128, 0]
  const writes = []
  if (port) {
    const io = m.tec1g.ioHandlers
    const read = io.read.bind(io), write = io.write.bind(io)
    io.read = p => (p & 255) === 85 ? reads.shift() : read(p)
    io.write = (p,v) => (p & 255) === 85 ? writes.push(v) : write(p,v)
  }
  m.type('BASE M\r')
  m.runUntil(()=>m.pc===s.EDWAIT,50e6,'editor')
  const start = m.output.length
  m.type('\x12')
  if (measure) measure(m)
  if (input) m.type(input+'\r')
  m.expect(/\[Edit\]$/, { from:start, maxCycles:80e6 })
  const output = m.text(start).split('\x1b[H').at(-1).replace(/\[Edit\]$/,'')
  assert(!files.list().some(e=>e.name==='TED.ERR'))
  if (port) {
    assert.deepEqual(writes,[37])
    assert.deepEqual(reads,[])
  }
  return output.trim().replace(/\s+/g,' ')
}

const cases = [
  ['disk','OPEN 1,"A:SCORE.DAT","W":PRINT#1,42:CLOSE 1\n20 OPEN 2,"A:SCORE.DAT","R":INPUT#2,X:CLOSE 2:PRINT X','42'],
  ['get file','OPEN 1,"D.DAT","W":PRINT#1,"Z7":CLOSE 1\n20 OPEN 1,"D.DAT","R":GET#1,A$,K%:CLOSE 1:PRINT A$;K%','Z 7'],
  ['disk records','OPEN 1,"S.DAT","W":FOR I%=1 TO 80:PRINT#1,I%:NEXT:CLOSE 1\n20 OPEN 1,"S.DAT","R":FOR I%=1 TO 80:INPUT#1,N%:NEXT:CLOSE 1:PRINT N%','80'],
  ['bad input','OPEN 1,"S.DAT","W":PRINT#1,"BAD":CLOSE 1\n20 OPEN 1,"S.DAT","R":INPUT#1,N%','?FILE I/O ERROR IN 20'],
  ['channel recovery','OPEN 1,"S.DAT","W":ON ERROR GOTO 30\n20 OPEN 1,"TTY:"\n30 PRINT#1,19:CLOSE 1:OPEN 1,"S.DAT","R":INPUT#1,N%:PRINT N%','19'],
  ['math','PRINT SQR(2),9^.5,(-2)^3,EXP(1)','1.414214 3 -8 2.718282'],
  ['angles','PRINT LOG(1),SIN(0),COS(0),TAN(0),ATN(1)','0 0 1 0 .7853981'],
  ['domain','PRINT SQR(-1)','?ILLEGAL QUANTITY ERROR IN 10'],
  ['nested','DEF FNA(X)=SQR(X^2+9)\n20 DEF FNB(Y)=FNA(Y)+1\n30 X=7:Y=8:PRINT FNB(4),X,Y','6 7 8'],
  ['input','INPUT A,B$:PRINT A*2;B$','? 12.5,HI 25 HI','12.5,HI'],
  ['get','GET A$:GET B:PRINT LEN(A$),B','0 0'],
  ['column','PRINT "HELLO";:PRINT POS(0)','HELLO 5'],
  ['space','A=FRE(0):DIM B(500):PRINT A>FRE(0)','-1'],
  ['memory','POKE 128,63:PRINT PEEK(128)','63'],
  ['ports','OUT 85,37:PRINT INP(85):WAIT 85,128:WAIT 85,128,128:PRINT 99','42 99',null,true],
  ['integer','K%=-1.5:X%=32767:PRINT K%,X%+1','-2 32768'],
  ['hex','PRINT HEX$(-1),HEX$(0),HEX$(255.9)','FFFF 0 FF'],
  ['address','DIM A%(3):K%=1:POKE VARPTR(K%),7:POKE VARPTR(A%(1)),9:PRINT K%,A%(1)','7 9'],
  ['handler','ON ERROR GOTO 40\n20 PRINT 1/0\n30 PRINT 42:END\n40 PRINT ERR,ERL:RESUME 30','11 20 42'],
  ['unwind','DEF FNA(X)=1/X\n20 DEF FNB(Y)=FNA(Y)\n30 X=7:Y=8:ON ERROR GOTO 50\n40 PRINT FNB(0)\n50 PRINT ERR,ERL,X,Y,FNB(2)','11 40 7 8 .5'],
  ['disarm','ON ERROR GOTO 30:ON ERROR GOTO 0\n20 PRINT 1/0\n30 PRINT 99','?DIVISION BY ZERO ERROR IN 20'],
  ['limits','PRINT 2^127,2^(-126),2^(-127)','1.701412E+38 1.175494E-38 0'],
  ['zero power','PRINT 0^(-128)','?DIVISION BY ZERO ERROR IN 10'],
  ['negative base','PRINT (-2)^7,(-2)^(-7),(-1)^129','-128 -7.8125E-03 -1'],
  ['overlap','DIM A(5):INPUT A(SQR(4)),B:PRINT A(2),B','? 3,6 3 6','3,6'],
  ['prompt','INPUT "TEST";A:PRINT A','TEST? 3 3','3'],
  ['disarmed on transfer','ON ERROR GOTO 30\n20 PRINT 1/0\n30 PRINT SQR(-1)','?ILLEGAL QUANTITY ERROR IN 30'],
  ['return','ON ERROR GOTO 50\n20 GOSUB 40\n30 PRINT 9:END\n40 PRINT 1/0\n50 PRINT ERR:RETURN','11 9'],
  ['line number','ON ERROR GOTO 61000\n60000 PRINT SQR(-1)\n61000 PRINT ERR,ERL','5 60000'],
  ['data line','ON ERROR GOTO 40\n20 DATA XYZ\n30 READ X\n40 PRINT ERR,ERL','2 20'],
  ['overflow','ON ERROR GOTO 30\n20 PRINT 2^128\n30 PRINT ERR,ERL','6 20'],
  ['undefined','ON ERROR GOTO 30\n20 PRINT FNA(1)\n30 PRINT ERR,ERL','18 20'],
  ['recursion','DEF FNA(X)=FNA(X)\n20 ON ERROR GOTO 40\n30 PRINT FNA(1)\n40 PRINT ERR,ERL','7 30'],
  ['bare resume','RESUME','?SYNTAX ERROR IN 10'],
  ['resume next','RESUME NEXT','?SYNTAX ERROR IN 10'],
  ['cached resume','K%=K%+1:IF K%=3 THEN 30\n20 RESUME 10\n30 PRINT K%','3'],
  ['short error','ON ERROR GOTO 30\n20 A$=1\n30 PRINT ERR,ERL','13 20'],
]
for (const n of ['1.23456789E+001','1.234567891','1E0001']) {
  const expected = n.includes('+') ? '12.34568' : '?OVERFLOW ERROR IN 10'
  cases.push(['literal '+n,'PRINT '+n,expected],
    ['VAL '+n,'PRINT VAL("'+n+'")',expected],
    ['READ '+n,'DATA '+n+':READ A:PRINT A',expected],
    ['INPUT '+n,'INPUT A:PRINT A','? '+n+' '+expected,n])
}
// Nested functions can grow the CPU stack before using any value slots.
const s = JSON.parse(readFileSync(new URL('../build/symbols.json',import.meta.url)))
function editorSession() {
  const { m, files } = boot('10 PRINT "ORIGINAL"', true)
  const wait = () => m.runUntil(()=>m.pc===s.EDKEY &&
    word(m.cpu.cpu.sp)===s.EDWAIT+3,80e6,'edit')
  const word = addr => m.read(addr) + 256*m.read(addr+1)
  const source = () => String.fromCharCode(...Array.from(
    { length:word(s.TEXTEND)-s.TEXTBASE }, (_,i)=>m.read(s.TEXTBASE+i)))
  const edit = keys => {
    m.type(keys)
    wait()
  }
  const execute = expected => {
    const start = m.output.length
    m.type('\x12')
    m.runUntil(()=>m.pc===s.EDDONE,80e6,'run')
    assert(m.text(start).includes(expected),m.text(start))
    m.runUntil(()=>m.pc===s.EDKEY,20e6,'pause')
    edit(' ')
  }
  edit('BASE\r')
  edit('10 PRINT 42\r20 PRINT 1/0')
  assert.deepEqual(m.screen().slice(1,3),['10 PRINT 42','20 PRINT 1/0'])
  execute('?DIVISION BY ZERO ERROR IN 20')
  assert.equal(word(s.CURSOR),s.TEXTBASE+15)
  pressEnd(m, s)
  edit('\x082')
  execute('.5')
  edit('\x13A:ABCDEFGH.BASX\r ')
  assert(!files.list().some(f=>f.name==='ABCDEFGH.BAS'))
  edit('\x13M.BAS\r')
  assert.equal(word(s.TEXTEND)-s.TEXTBASE,24)
  const saved = source()
  assert.equal(saved,'10 PRINT 42\r20 PRINT 1/2')
  edit('\x08'+'4')
  edit('\x0fYM.BAS\r')
  assert.equal(source(),saved)
  execute('.5')
  edit('\x04')
  pressEnd(m, s)
  edit('\r30 OPEN 1,"TTY:":PRINT#1,"SERIAL":CLOSE 1')
  execute('.5')
  assert(m.serialText().includes('SERIAL\r\n'))
  edit('\r40 OPEN 1,"M.BAS","W":PRINT#1,"PARTIAL":PRINT 1/0')
  execute('DIVISION BY ZERO ERROR IN 40')
  execute('DIVISION BY ZERO ERROR IN 40')
  edit('\x0fYM.BAS\r')
  assert.equal(source(),saved)
  edit('\x04')
  pressEnd(m, s)
  edit('\r30 OPEN 1,"TTY:":GET#1,A$,B$:PRINT LEN(A$);ASC(B$):INPUT#1,N%:PRINT N%:CLOSE 1')
  const mark = m.output.length
  m.type('\x12')
  for (const byte of [0,26,...Buffer.from('317\r')]) {
    m.runUntil(()=>m.pc===m.sym('BREADER'),30e6,'serial read')
    m.tec1g.queueSerial([byte])
    m.runUntil(()=>m.pc===m.sym('BRDRX'),20e6,'reader')
    assert.equal(m.cpu.cpu.a,byte)
  }
  m.runUntil(()=>m.pc===s.EDDONE,30e6,'serial return')
  assert.match(m.text(mark),/1 +26 +\r\n 317/)
  m.runUntil(()=>m.pc===s.EDKEY,20e6,'pause')
  edit(' ')
  m.type('\x11Y')
  m.runUntil(()=>m.ready(),80e6,'shell')
  assert(!files.list().some(f=>f.name.startsWith('M.~')))
  console.log('Editor round trip passed')
}
function quickEditor() {
  const lines = Array.from({length: 30}, (_, i) => (i+1)*10+' REM ROW '+(i+1))
  // Allocate more than the TPA while the cut block is live.
  lines[2] = '30 FOR I%=1 TO 160:A$=STRING$(200,65):NEXT:PRINT LEN(A$)'
  const { m } = boot(lines.join('\n'))
  const word = addr => m.read(addr) + 256*m.read(addr+1)
  const source = () => String.fromCharCode(...Array.from(
    { length:word(s.TEXTEND)-s.TEXTBASE }, (_,i)=>m.read(s.TEXTBASE+i)))
  function wait() {
    m.runUntil(()=>m.pc===s.EDKEY && word(m.cpu.cpu.sp)===s.EDWAIT+3,
      20e6,'quick editor')
  }
  function key(code, modifier) {
    // The ROM sends plain arrows while Ctrl is held. Like TC,
    // the editor samples the modifier row after reading the sequence.
    m.tec1g.applyMatrixKey(0,modifier,true)
    m.tec1g.applyMatrixKey(0,code,true)
    m.runUntil(()=>m.read(m.sym('KBLAST'))===code,20e6,'arrow')
    m.tec1g.applyMatrixKey(0,code,false)
    m.step()
    wait()
    m.tec1g.applyMatrixKey(0,modifier,false)
  }
  function type(text) {
    m.type(text)
    wait()
  }
  type('BASE M\r')
  const original = source()
  key(6,1) // Ctrl-Right
  assert.equal(word(s.CURSOR),s.TEXTBASE+lines[0].length)
  key(5,1) // Ctrl-Left
  assert.equal(word(s.CURSOR),s.TEXTBASE)
  key(4,0) // Shift-Down
  assert.equal(word(s.ANCHOR),s.TEXTBASE)
  assert.equal(word(s.SELHI)-s.TEXTBASE,lines.slice(0,2).join('\r').length+1)
  assert(m.cell(1,0) & 128, 'selected first row')
  assert(m.cell(2,1) & 128, 'selected second row')
  type('\x18') // cut
  assert.equal(source(),lines.slice(2).join('\r')+'\r')
  type('\x16') // paste
  assert.equal(source(),original)
  key(4,2) // Fn-Down
  assert.equal(word(s.CURSOR)-s.TEXTBASE,lines.slice(0,23).join('\r').length+1)
  key(3,2)
  assert.equal(word(s.CURSOR),s.TEXTBASE)
  key(4,0)
  type('5 REM FIRST')
  assert.equal(source(),'5 REM FIRST\r'+lines.slice(2).join('\r')+'\r')
  type('\x19')
  assert.equal(source(),lines.slice(2).join('\r')+'\r')
  m.type('\x12')
  m.runUntil(()=>m.pc===s.ST_GC,40e6,'collection below clipboard')
  assert.match(m.expect(/\[Edit\]$/),/ 200 /)
  type(' \x16')
  assert.equal(source(),original)
  key(4,1) // Ctrl-Down
  assert.equal(word(s.CURSOR)-s.TEXTBASE,lines.slice(0,23).join('\r').length+1)
  key(3,1)
  assert.equal(word(s.CURSOR),s.TEXTBASE)
  key(4,0)
  type('\x08')
  assert.equal(source(),lines.slice(2).join('\r')+'\r')
  type('\x16')
  assert.equal(source(),original)
  type('\x06')
  assert.equal(word(s.CURSOR),s.TEXTBASE+1)
  type('\x05')
  assert.equal(word(s.CURSOR),s.TEXTBASE)
  m.type('\x11Y')
  m.runUntil(()=>m.ready(),80e6,'shell')
  m.command('CON TTY')
  type('BASE M\r')
  type('\x1b[1;2B')
  assert.equal(word(s.ANCHOR),s.TEXTBASE)
  type('\x1b[23~\x1b[15~')
  assert.equal(source(),original)
  assert.equal(word(s.CURSOR),s.TEXTBASE+lines[0].length+1)
  type('\x03')
  assert.equal(word(s.CLIPLEN),lines.slice(0,2).join('\r').length+1)
  console.log('Quick editing passed')
  return word(6)
}

// A fresh editor reserves one byte for EOF. Exercise both sides of
// that boundary using complete numbered lines and a final newline.
function openLimit(ceiling) {
  const size = ceiling - s.TEXTBASE - 1
  let listing = ''
  for (let n = 1; listing.length < size; n++) {
    const left = size - listing.length
    const length = left <= 255 ? left : Math.min(255, left - 16)
    listing += (n + ' REM ').padEnd(length - 1, 'X') + '\n'
  }
  for (const extra of ['', 'X']) {
    const {m} = boot(listing.slice(0, -1) + extra)
    const word = a => m.read(a) + 256 * m.read(a + 1)
    assert.equal(word(6), ceiling)
    const from = m.output.length
    m.type('BASE M\r')
    if (extra) {
      m.expect(/FILE I\/O/, {from, maxCycles:200e6})
      assert.equal(word(s.TEXTEND), s.TEXTBASE)
    } else {
      m.runUntil(() => m.pc === s.EDKEY && word(m.cpu.cpu.sp) === s.EDWAIT + 3,
        200e6, 'open at capacity')
      assert.equal(word(s.TEXTEND), ceiling - 1)
      assert.equal(m.read(ceiling - 1), 26)
      assert.equal(Buffer.from(Array.from({length:size}, (_,i) => m.read(s.TEXTBASE+i)))
        .toString('ascii'), listing.replaceAll('\n', '\r'))
    }
  }
  console.log('Open limit passed', size)
}

// Fill the actual TPA with numbered lines through the normal disk loader.
// The first line fits the clipboard exactly. The second is one byte larger.
function clipboardLimit(ceiling) {
  const first = '10 REM\r'
  const second = '20 REMX\r'
  const size = ceiling - s.TEXTBASE - 1 - first.length
  let original = first + second
  for (let line = 30; original.length < size; line += 10) {
    const left = size - original.length
    const length = left <= 256 ? left : Math.min(256,left-16)
    original += (line+' REM ').padEnd(length-1,'X')+'\r'
  }
  const { m } = boot(original.slice(0,-1).replaceAll('\r','\n'))
  const word = addr => m.read(addr) + 256*m.read(addr+1)
  const bytes = (addr,count) => Buffer.from(Array.from({length:count},
    (_,i)=>m.read(addr+i))).toString('latin1')
  function check(text,clip) {
    assert.equal(word(s.TEXTEND),s.TEXTBASE+text.length)
    assert.equal(m.read(word(s.TEXTEND)),26)
    assert.equal(bytes(s.TEXTBASE,text.length),text)
    assert.equal(word(s.CLIP),ceiling-clip.length)
    assert.equal(word(s.CLIPLEN),clip.length)
    assert.equal(bytes(word(s.CLIP),clip.length),clip)
  }
  function edit(keys) {
    m.type(keys)
    m.runUntil(()=>m.pc===s.EDKEY && word(m.cpu.cpu.sp)===s.EDWAIT+3,
      200e6,'editor at capacity')
  }
  function reject(key) {
    const cursor = word(s.CURSOR)
    const start = m.output.length
    m.type(key)
    m.expect(/Out of memory/, {from:start})
    edit(' ')
    assert.equal(word(s.CURSOR),cursor)
    check(original,first)
  }
  edit('BASE M\r')
  assert.equal(word(6),ceiling)
  check(original,'')
  edit('\x18')
  check(original.slice(first.length),first)
  edit('\x16')
  check(original,first)
  assert.equal(word(s.TEXTEND)+1,word(s.CLIP))
  reject('\x16')
  reject('X')
  edit('\x04') // matrix Down
  assert.equal(word(s.CURSOR),s.TEXTBASE+first.length)
  reject('\x18')
  pressEnd(m, s)
  edit('\x08') // shorten the second line by one byte
  edit('\x18')
  check(first+original.slice(first.length+second.length),'20 REM\r')
  edit('\x16')
  const revised = original.replace('REMX','REM')
  check(revised,'20 REM\r')
  edit('\x13LIMIT.BAS\r')
  assert.equal(m.read(s.DIRTY),0)
  m.type('\x11')
  m.runUntil(()=>m.ready(),80e6,'leave full editor')
  edit('BASE LIMIT\r')
  check(revised,'')
  console.log('Clipboard boundary passed', {ceiling,size})
}

function session(source) {
  const {m, files} = boot(source)
  const word = a => m.read(a)+256*m.read(a+1)
  const waiting = () => m.pc===s.EDKEY && word(m.cpu.cpu.sp)===s.EDWAIT+3
  const edit = keys => {
    m.type(keys)
    m.runUntil(waiting,80e6,'editor ready')
  }
  edit(source ? 'BASE M\r' : 'BASE\r')
  return {m,files,word,edit,waiting}
}

function interrupt(m,edit,word) {
  const start = m.output.length
  const before = m.cycles
  for (const row of [0,4]) m.tec1g.applyMatrixKey(row,row?6:1,true)
  m.runUntil(()=>m.pc===s.BRSTOP,50e6,'break')
  const latency = m.cycles-before
  for (const row of [0,4]) m.tec1g.applyMatrixKey(row,row?6:1,false)
  const line = word(s.RT_CTX)
  m.expect(/\[Edit\]$/, {from:start,maxCycles:30e6})
  assert(m.text(start).includes('Break in '+line),m.text(start))
  edit(' ')
  assert.match(m.screen()[0],/M.BAS/)
  assert(m.videoConsole())
  assert.equal(m.read(m.sym('VCLAIM')) & 16,0)
  return {latency,returnCycles:m.cycles-before}
}

function exercise(name,target,extra=0,play=false) {
  const source = readFileSync(new URL('../examples/'+name+'.BAS',import.meta.url),'ascii')
    .trimEnd().replace(/\r\n?/g,'\n')
  const rows = Array.from({length:extra},(_,i)=>(1000+i)+' DATA '+'1,'.repeat(42)+'1')
  const {m,word,edit,waiting} = session([source,...rows].join('\n'))
  const from = m.output.length
  const before = m.cycles
  m.type('\x12')
  m.runUntil(()=>m.pc===s.RUNSTMT || m.pc===s.EDDONE || waiting(),100e6,'start')
  const launch = m.cycles-before
  m.runUntil(()=>m.pc===s.RUNSTMT && word(s.RT_CTX)===target ||
    m.pc===s.EDDONE || waiting(),200e6,'game')
  const size = word(s.TEXTEND)-s.TEXTBASE
  const tokens = word(s.PEND)-word(s.PROGBASE)+2
  if (m.pc!==s.RUNSTMT) {
    assert.match(m.text(from),/OUT OF MEMORY/i)
    console.log({name,extra,size,tokens,error:m.text(from).match(/OUT OF MEMORY[^\r]*/i)[0]})
    return false
  }
  const baseTokens = name==='LIFE' ? 2346 : 2698
  assert.equal(tokens,baseTokens+9*extra)
  const free = word(s.RT_CTX+12)-word(s.RT_CTX+10)
  const frame = m.cycles-before
  for (let i=0;i<2;i++) {
    m.step()
    m.runUntil(()=>m.pc===s.RUNSTMT && word(s.RT_CTX)===target ||
      m.pc===s.EDDONE,150e6,'next frame')
    assert.equal(m.pc,s.RUNSTMT,m.text(from).slice(-100))
  }
  const twoFrames = m.cycles-before-frame
  assert(m.read(m.sym('VCLAIM')) & 16)
  if (play) {
    m.type(name==='LIFE' ? 'r' : 'd')
    m.runUntil(()=>m.pc===s.RUNSTMT && word(s.RT_CTX)===target ||
      m.pc===s.EDDONE,100e6,'game input')
    assert.equal(m.pc,s.RUNSTMT)
    m.type('q')
    m.expect(/\[Edit\]$/, {from,maxCycles:40e6})
    assert.match(m.text(from),name==='LIFE' ? /GENERATIONS/ : /THANKS FOR PLAYING/)
    edit(' ')
    assert.match(m.screen()[0],/M\.BAS/)
    return true
  }
  const timing = interrupt(m,edit,word)
  const result = {name,extra,size,tokens,free,launch,frame,twoFrames,...timing}
  if (!extra) {
    // Two frames on e1b671d.
    assert(twoFrames <= (name==='LIFE' ? 11370879 : 219856))
    // Insert a faulty line before the loaded game, then correct it.
    edit('\x0fM.BAS\r')
    edit('1 PRINT 1/0\r')
    const mark = m.output.length
    const start = m.cycles
    m.type('\x12')
    m.expect(/\[Edit\]$/, {from:mark,maxCycles:40e6})
    assert.match(m.text(mark),/DIVISION BY ZERO ERROR IN 1/)
    edit(' ')
    assert.equal(word(s.CURSOR),s.TEXTBASE+2)
    result.errorReturn = m.cycles-start
    edit('\x19')
    assert.equal(word(s.TEXTEND)-s.TEXTBASE,size)
  }
  console.log(result)
  return true
}
function games() {
  for (const [name,target,previous,limit] of [['BOUNCE',640,78,146],['LIFE',360,70,129]]) {
    assert(exercise(name,target))
    assert(exercise(name,target,previous))
    assert(exercise(name,target,previous+1,true))
    assert(exercise(name,target,limit))
    assert(!exercise(name,target,limit+1))
  }
}
if (process.argv.includes('--games')) {
  games()
  process.exit(0)
}


function stageEditor() {
  {
    const {m,word,edit} = session('10 REM ABCD')
    m.type('\x11')
    m.runUntil(()=>m.ready(),20e6,'shell')
    m.command('CON TTY')
    edit('BASE M\r')
    const text = () => String.fromCharCode(...Array.from(
      {length:word(s.TEXTEND)-s.TEXTBASE}, (_,i)=>m.read(s.TEXTBASE+i)))
    edit('\x0b\x07\x04')
    assert.equal(word(s.CURSOR),s.TEXTBASE)
    assert.equal(m.read(s.DIRTY),0)
    edit('\x1b[F\x1b[D\x1b[D')
    assert.equal(word(s.CURSOR),s.TEXTBASE+9)
    edit('\x7f\x1b[3~')
    assert.equal(text(),'10 REM ABCD\r')
    assert.equal(word(s.CURSOR),s.TEXTBASE+9)
    assert.equal(m.read(s.DIRTY),0)
    edit('\x08')
    assert.equal(text(),'10 REM ACD\r')
    assert.equal(word(s.CURSOR),s.TEXTBASE+8)
  }
  {
    const {m,word,edit} = session('')
    edit('\x0e')
    assert.equal(word(s.TEXTEND),s.TEXTBASE)
    assert.equal(m.read(s.DIRTY),0)
    assert.doesNotMatch(m.screen()[0],/\+10/)
    edit('PRINT 1')
    assert.equal(m.screen()[1],'PRINT 1')
    assert.equal(word(s.TEXTEND)-s.TEXTBASE,7)
  }
  {
    const {m,word,edit} = session('')
    edit('15 PRINT 1\r80 PRINT 2\r')
    assert.deepEqual(m.screen().slice(1,3),['15 PRINT 1','80 PRINT 2'])
    assert.equal(word(s.TEXTEND)-s.TEXTBASE,22)
    edit('\x13M.BAS\r')
    assert.match(m.screen()[0],/^ M\.BAS/)
    edit('100 END')
    assert.equal(m.screen()[3],'100 END')
    assert.match(m.screen()[0],/^\*M\.BAS/)
  }
  {
    const {m,word,edit} = session('10 REM '+'A'.repeat(96)+'\n20 END\n30 REM '+'B'.repeat(96))
    pressEnd(m, s)
    assert(word(s.PAGEX)>s.TEXTBASE)
    edit('\x04')
    assert.equal(word(s.CURSOR)-word(s.LINEPTR),6)
    edit('\x04')
    assert.equal(word(s.CURSOR)-word(s.LINEPTR),103)
    assert(m.screen().some(row=>row.includes('BBBB')))
  }
  {
    const {m,word,edit} = session('10 GOTO 10')
    m.type('\x11')
    m.runUntil(()=>m.ready(),20e6,'shell')
    m.command('CON TTY')
    edit('BASE M\r')
    const from = m.output.length
    m.type('\x12')
    m.runUntil(()=>m.pc===s.RUNSTMT,20e6,'serial loop')
    m.type('\x03')
    m.expect(/\[Edit\]$/, {from,maxCycles:20e6})
    assert.match(m.text(from),/Break in 10/)
    edit(' ')
    assert.equal(word(s.CURSOR),s.TEXTBASE+3)
  }
  {
    const {m,edit} = session('10 FOR I%=1 TO 160:NEXT\n20 GET A$:B$=INKEY$:INPUT C$:PRINT A$;B$;C$')
    m.type('\x11')
    m.runUntil(()=>m.ready(),20e6,'shell')
    m.command('CON TTY')
    edit('BASE M\r')
    const from = m.output.length
    m.type('\x12')
    m.runUntil(()=>m.pc===s.RUNSTMT,20e6,'serial loop')
    m.type('AB\x1b[AC\r')
    m.expect(/\[Edit\]$/, {from,maxCycles:20e6})
    assert.match(m.text(from),/ABC/)
  }
  {
    const {m,edit} = session('10 GET A$')
    m.type('\x11')
    m.runUntil(()=>m.ready(),20e6,'shell')
    m.command('CON TTY')
    edit('BASE M\r')
    const from = m.output.length
    m.type('\x12')
    m.runUntil(()=>m.pc===s.GETPOLL,20e6,'GET')
    m.tec1g.queueSerial([3])
    m.expect(/\[Edit\]$/, {from,maxCycles:20e6})
    assert.match(m.text(from),/Break in 10/)
  }
  for (const body of ['GOTO 20','WAIT 85,0','FOR I=1 TO 2 STEP 0:NEXT']) {
    const {m,word,edit,files} = session('10 OPEN 1,"M.BAS","W":PRINT#1,1\n20 '+body)
    m.type('\x12')
    m.runUntil(()=>m.pc===s.RUNSTMT && word(s.RT_CTX)===20,20e6,'loop')
    interrupt(m,edit,word)
    assert.equal(word(s.CURSOR),s.TEXTBASE+35)
    assert.equal(files.list().filter(f=>f.name==='M.BAS').length,1)
    edit('\x0fM.BAS\r')
    assert.match(m.screen()[0],/^ M\.BAS/)
    assert.equal(m.screen()[2],'20 '+body)
  }
}
function sharing() {
  // The DATA line is exactly 255 bytes. Shift both payloads, run again
  // and reopen the saved source to detect stale or writable references.
  const lines = [
    '10 REM Mixed Case',
    '20 DATA "Ab:C",42:DATA ' + 'x'.repeat(232),
    '30 READ A$,N%,B$:RESTORE:READ C$',
    '40 D$="original":FOR I%=1 TO 150:T$=STRING$(200,65):NEXT',
    '50 PRINT A$;N%;LEN(B$);C$;D$',
    '60 DEF CALL change=128',
    '70 POKE 128,54:POKE 129,90:POKE 130,201',
    '80 CALL change,HL=A$:CALL change,HL=D$',
    '90 PRINT A$;D$'
  ]
  assert.equal(lines[1].length,255)
  const {m,word,edit} = session(lines.join('\n'))
  function check() {
    const mark = m.output.length
    m.type('\x12')
    m.runUntil(()=>m.pc===s.ST_GC,50e6,'collect with live references')
    m.expect(/\[Edit\]$/, {from:mark,maxCycles:80e6})
    const output = m.text(mark)
    assert.match(output,/Ab:C +42 +232 +Ab:Coriginal/)
    assert.match(output,/Zb:CZriginal/)
    edit(' ')
    const length = word(s.TEXTEND)-s.TEXTBASE
    const bytes = Uint8Array.from({length},(_,i)=>m.read(s.TEXTBASE+i))
    assert.equal(Buffer.from(bytes).toString('latin1'),lines.join('\r')+'\r')
  }
  check()
  pressEnd(m, s)
  edit(' added')
  lines[0] += ' added'
  check()
  edit('\x13COPY.BAS\r')
  edit('\x0fCOPY.BAS\r')
  check()
  assert.equal(run('10 IF 0 THEN DATA "a:b":PRINT "no" ELSE PRINT "YES"'),'YES')
  assert.equal(run('10 DATA "123":READ A$:P=VARPTR(A$):POKE PEEK(P+1)+256*PEEK(P+2),90:RESTORE:READ B$:PRINT A$;B$'),'Z23123')
  assert.equal(run('10 INPUT "AB";A$:PRINT A$','OK'),'AB? OK OK')
  assert.equal(run('10 PRINT LEN("'+'Y'.repeat(239)+'")'),'239')
  assert.equal(run('10 PRINT "ABC'), 'ABC')
  assert.equal(run('10 DATA:DATA 2:READ X,Y:PRINT X;Y'),'0 2')
  const long = session('10 REM '+'X'.repeat(249))
  long.m.type('\x12')
  long.m.expect(/Line too long/,{maxCycles:20e6})
  long.edit(' ')
  assert.equal(long.word(s.CURSOR),s.TEXTBASE)
  // A second pass must see the literal, not the native write.
  const code = '10 DEF CALL change=128:POKE 128,54:POKE 129,90:POKE 130,201'
  const loop = '\n20 FOR I%=1 TO 2:A$="AB":PRINT A$;:'
  assert.equal(run(code+loop+'CALL change,HL=A$:NEXT'),'ABAB')
  assert.equal(run(code+loop+'P=VARPTR(A$):POKE PEEK(P+1)+256*PEEK(P+2),90:NEXT'),'ABAB')
  // Leave 150 bytes free so the second copy forces collection.
  // Both writable addresses must be resolved after A$ moves.
  const multi = [
    code+':POKE 130,62:POKE 131,89:POKE 132,18:POKE 133,201',
    '20 A$="'+ 'a'.repeat(100)+'"',
    '30 B$="'+ 'b'.repeat(100)+'"',
    '40 IF FRE(0)>350 THEN T$=STRING$(200,65):GOTO 40',
    '50 T$=STRING$(FRE(0)-150,65)',
    '60 CALL change,HL=A$,DE=B$:PRINT LEFT$(A$,1);LEFT$(B$,1)'
  ]
  assert.equal(run(multi.join('\n'),null,false,m=>{
    m.runUntil(()=>m.pc===s.ST_GC,40e6,'second writable argument')
    assert.equal(m.read(s.CLNADR),1)
  }),'ZY')
  // At the old arithmetic limit the last line needs 104 token
  // bytes. Reserving two bytes per operator would reject it.
  const body = Array(10).fill('K%=K%+1').join(':')
  const rows = Array.from({length:126},(_,i)=>(1000+i)+' '+body)
  assert.equal(run([...rows,'60000 PRINT K%'].join('\n')),'1260')
  const messages = Array.from({length:241},(_,i)=>(1000+i)+' A$="'+'x'.repeat(75)+'"')
  assert.equal(run([...messages,'60000 PRINT LEN(A$)'].join('\n')),'75')
  // Leave 1,702 bytes before the first name is declared.
  const last = '60000 A=1:PRINT A'
  const available = 0xb600-s.TEXTBASE-1-last.length-1-1702
  const count = Math.ceil(available/261)
  const padding = Array.from({length:count},(_,i)=>{
    const length = Math.floor(available/count)+(i<available%count?1:0)
    return ((1000+i)+' REM ').padEnd(length-6,'X')
  })
  const gap = session([...padding,last].join('\n'))
  const mark = gap.m.output.length
  gap.m.enqueueInput("\x12","matrix")
  gap.m.runUntil(()=>(gap.m.pumpInput(),gap.m.pc===s.LRESERVE) && gap.word(s.LASTNO)===60000,40e6,'last line')
  assert.equal(gap.word(s.MEMTOP)-gap.word(s.PEND),1702)
  gap.m.runUntil(()=>gap.m.pc===s.EDKEY,20e6,'last name')
  assert.match(gap.m.text(mark),/ 1 +\r\n/)
  console.log('Shared source passed')
}
sharing()
if (process.argv.includes('--sharing')) process.exit(0)

stageEditor()
if (process.argv.includes('--keys')) process.exit(0)

const ceiling = quickEditor()
openLimit(ceiling)
clipboardLimit(ceiling)
editorSession()
if (process.argv.includes('--editor')) process.exit(0)
games()
function checkStack(machine) {
  machine.runUntil(()=>machine.pc===s.RUNSTMT,20e6,'first statement')
  machine.runUntil(()=>{
    const sp = machine.cpu.cpu.sp
    assert(sp >= s.BZSTACK, 'execution stack crossed into workspace')
    return machine.pc===s.RT_FAIL || machine.pc===s.RT_EXIT
  },20e6,'stack check')
}
for (const op of ['+', '-', '(']) {
  const wrap = x => op === '(' ? '('.repeat(112)+x+')'.repeat(112) : op.repeat(200)+x
  const source = 'DEF FNA(X)='+wrap('FNB(X)')+'\n20 DEF FNB(Y)='+wrap('Y')+'\n30 PRINT FNA(1)'
  cases.push(['stack '+op,source,'?OUT OF MEMORY ERROR IN 30',null,false,checkStack])
}
let failures = 0
for (const [name,body,expected,input,port,measure] of cases) {
  try {
    const out = run('10 '+body+':END',input,port,measure)
    assert.equal(out,expected,name)
  } catch (e) {
    console.error(name,e.message.slice(-280))
    failures++
  }
}
console.log({cases:cases.length,failures})
assert.equal(failures,0)

// Time 100 iterations minus the same loop with an empty body.
// The limits below were measured on the compact integer interpreter.
function time(statement, expected) {
  const program = `10 A$="":B$="X":T%=0:DIM X(10):X=0:K%=0
20 FOR I%=1 TO 100
30 ${statement}
40 NEXT
50 PRINT T%;X;K%:END`
  let cycles
  const result = run(program, null, false, machine => {
    const line = n => machine.runUntil(() => machine.pc === s.RUNSTMT &&
      machine.read(s.RT_CTX) === n && machine.read(s.RT_CTX+1) === 0, 100e6,'line '+n)
    line(20)
    const start = machine.cycles
    machine.step()
    line(50)
    cycles = machine.cycles - start
  })
  assert.equal(result, expected, statement)
  return cycles
}

const empty = time('REM','0 0 0')
const benchmarks = [
  ['IF A$="" THEN T%=T%+1', '100 0 0', 3920],
  ['IF B$="" THEN T%=T%+1', '0 0 0', 4031],
  ['K%=(A$="")', '0 0 -1', 3822],
  ['X=LEN(B$)', '0 1 0', 3034],
  ['X=ASC(B$)', '0 88 0', 2874],
  ['X(3)=X', '0 0 0', 3206],
  ['X=X', '0 0 0', 1507],
  ['X=LEN(A$)', '0 0 0', 2570],
  ['K%=LEN(B$)', '0 0 1', 2836],
  ['K%=ASC(B$)', '0 0 88', 2976],
  ['X=ASC(CHR$(1))', '0 1 0', 4496],
  ['IF X THEN T%=T%+1', '0 0 0', 2519],
  ['X(3)=LEN(B$)', '0 0 0', 4745],
  ['FOR J%=1 TO 1:NEXT', '0 0 0', 8551],
]
for (const [statement, expected, limit] of benchmarks) {
  const cycles = (time(statement, expected) - empty) / 100
  assert(cycles <= limit, statement+' took '+cycles+' cycles, limit '+limit)
}
console.log(benchmarks.length+' statement timings passed')
