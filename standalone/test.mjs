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
const binary = readFileSync(new URL('build/BAZ.COM', import.meta.url))

function run(source, input, port, measure) {
  const image = new Uint8Array(disk)
  const volume = findVolume(parseContainer(image), 'A')
  const files = new CpmVolume(volumePayload(image,volume),volume.g,{ readOnly:false })
  for (const { name } of files.list())
    if (['BAZ.COM','M.BAS','TED.SES','TED.ERR','BAZC.RTL'].includes(name)) files.erase(name)
  files.write('BAZ.COM',binary)
  files.write('M.BAS',Buffer.from(source+'\n'),{text:true})
  const m = new Machine({rom,symbols,sdImage:image,tms:true,matrix:true,clock:new Date('2026-01-01T12:00:00Z')})
  m.runUntil(()=>m.ready(),100e6,'boot')
  const reads = [42, 0, 1, 128, 128, 128, 0]
  const writes = []
  if (port) {
    const io = m.tec1g.ioHandlers
    const read = io.read.bind(io), write = io.write.bind(io)
    io.read = p => (p & 255) === 85 ? reads.shift() : read(p)
    io.write = (p,v) => (p & 255) === 85 ? writes.push(v) : write(p,v)
  }
  m.type('BAZ M\r')
  m.runUntil(()=>m.text().includes('BAZ M'),30e6,'command')
  if (measure) measure(m)
  if (input) m.type(input+'\r')
  const output = m.expect(/A:SYSTEM>$/,{maxCycles:50e6}).split('BAZ M').at(-1)
  assert(!files.list().some(e=>e.name==='TED.ERR'))
  if (port) {
    assert.deepEqual(writes,[37])
    assert.deepEqual(reads,[])
  }
  return output.replace(/A:SYSTEM>$/,'').trim().replace(/\s+/g,' ')
}

const cases = [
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
const s = JSON.parse(readFileSync(new URL('build/symbols.json',import.meta.url)))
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
