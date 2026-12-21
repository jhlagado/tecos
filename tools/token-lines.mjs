// Host line-conversion experiment. Use the released scanner as the oracle.
// Replaying accepted lines after a rejection avoids committing partial slots
// or partial default-type changes. This is a test harness, not the edit loop.
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'
import { capture, destinations, readSource } from './token-audit.mjs'
import { format } from './token-formats.mjs'
import { pack, unpack } from './token-pack.mjs'

export function pending(line) {
  if (!line.trim()) return 'blank'
  const prefix = /^(\d+)([ \t]*)(.*)$/.exec(line)
  if (!prefix || String(Number(prefix[1])) !== prefix[1]) return 'label spelling'
  if (!prefix[3]) return 'empty body'
  if (/^\d/.test(prefix[3])) return 'label spelling'
}

export function incomplete(tokens, line) {
  for (let i = 0; i < tokens.length; i++) {
    const {tag,payload,pos} = tokens[i]
    if (tag === 10 && line[pos+payload.length+1] !== '"') return 'open quote'
    if (tag === 0x83 && payload.split('"').length % 2 === 0) return 'open DATA quote'
  }
  // The packed form always prints a label as an unsigned number. Compute
  // spelling exceptions against that form even for high targets scanned
  // as decimal text (leading zeros and whitespace must survive).
  let reason
  destinations(tokens, (j, n) => {
    tokens[j].tag = 8
    tokens[j].payload = n
  }, () => { reason = 'pending destination' })
  return reason
}

export function convert(source, physical = false) {
  assert(!/[^\t\r -~]/.test(source))
  const lines = source ? source.replace(/\r$/, '').split('\r') : []
  const reasons = lines.map(line => {
    assert(line.length <= 255, 'line exceeds editor limit')
    return pending(line)
  })
  let accepted, probe
  for (;;) {
    const rows = lines.map((_,i) => i).filter(i => !reasons[i])
    accepted = rows.map(i => lines[i])
    probe = capture('edit', accepted, true, physical)
    if (probe.rejected) {
      const {index,message} = probe.rejected
      assert(index >= 0 && index < rows.length)
      assert.match(message,/syntax|line number|tab in comment/i)
      reasons[rows[index]] = message
      continue
    }
    assert.equal(probe.records.length,rows.length)
    for (const [i,record] of probe.records.entries()) {
      reasons[rows[i]] = incomplete(record.tokens,accepted[i])
    }
    if (!rows.some(r => reasons[r])) break
  }
  const input = format({lines:accepted, source:accepted.join('\r')+'\r', probe},physical)
  input.source = source
  for (const [i,reason] of reasons.entries()) {
    if (!reason) continue
    input.records.splice(i,0,{raw:lines[i]})
    for (const mode of input.modes) mode.tails.splice(i,0,[])
  }
  const bytes = pack(input,3,true,physical ? 'zero' : 'tail')
  const decoded = unpack(bytes,physical)
  assert.equal(decoded.source,source)
  for (const style of physical ? [] : ['front','list']) {
    const alt = unpack(pack(input,3,true,style))
    assert.equal(alt.source,source)
    assert.deepEqual(alt.records,decoded.records)
  }
  const raw = []
  for (const [i,row] of decoded.records.entries()) {
    if (reasons[i]) {
      assert.equal(row.raw,lines[i])
      raw.push([i+1,reasons[i]])
    } else {
      const before = input.records[i]
      assert.equal(row.number,before.number)
      const operands = record => record.tokens.map(t => [t.tag,t.payload])
      assert.deepEqual(operands(row),operands(before))
    }
  }
  return { decoded, bytes, raw, slots:probe.slots, rows:input.records }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) check()

function check() {
const mixed = [
  '10 dEfInT a-c: a=1',
  '20 PRINT a;A;Alpha;alpha;Alpine',
  '30 defstr d',
  '40 d="Ab:c":?d',
  '50 DEFSNG a',
  '60 a = .2500e+1:PRINT a',
  '70\tPRINT\t&HFF;&HFFFF;0007  ',
  '80 DaTa "red:blue", 2: PrInT "":REM GOTO 88',
  '90 REM "Unmatched quotes and GOTO 120 are text',
  '100 DEF FN x(y)=y+1',
  '110 PRINT FN x(3)',
  '120 ON a GOTO 32767,32768,0063999',
  '130 ON ERROR GOTO 0',
  '140 GOTO 0',
  '150 PRINT "a""b";"  Hi  "',
  '160 a%=255:b$="two":a%=256',
  '170 REM '+ 'x'.repeat(247),
  '180 ON ERROR GOTO 63999:ON ERROR GOTO 0',
  '190 IF a THEN 32768 ELSE 32767',
  '200 RESUME 63999'
]
const test = convert(mixed.join('\r'))
assert.deepEqual(test.raw,[])
const tags = test.decoded.records.map(row => row.tokens.map(t => t.tag))
assert.deepEqual(tags[0],[18,58,2,0xb2,8])
assert.equal(tags[3][0],3)
assert.equal(tags[5][0],1)
assert.deepEqual(test.decoded.caches.map(p => test.bytes.readUInt16LE(p-2)),
  [32767,32768,63999,0,63999,32768,32767,63999])
const reopened = convert(test.decoded.source)
assert.deepEqual(reopened.bytes,test.bytes)

const calls = convert(['A','c','B','e','D','l','H','bC','De','hL']
  .map((reg,i) => (i+1)+' CALL X,'+reg+'=1').join('\r'))
assert.deepEqual(calls.raw,[])
assert.deepEqual(calls.decoded.records.map(row => row.tokens.find(t => t.tag === 9).payload),
  [0,1,2,3,4,5,6,129,131,133])
const comments = convert('10 DEFINT A:PRINT "REM"\t:END\r20 PRINT A\r30 REM x\ty')
assert.deepEqual(comments.raw,[[3,'tab in comment']])
assert.equal(comments.decoded.records[1].tokens[1].tag,2)
const zero = convert('10 ON ERROR GOTO 0\r20 GOTO 0')
assert.equal(zero.decoded.caches.length,1)
assert(zero.bytes.includes(Buffer.from([0x89,11,0])))
const high = convert('10 GOTO 32768 :END')
assert.equal(high.decoded.caches.length,1)
assert.equal(high.bytes.readUInt16LE(high.decoded.caches[0]-2),32768)

const editing = [
  '10 DEFINT a', '20 a=1', '', '  ', '30 PRINT "still typing', '40 GOTO',
  '50 DEFSTR a,', '60 PRINT a', '70 DATA "a:b', '80', 'PRINT "later"',
  '0090 PRINT 1', '100 GOSUB 64000', '110 ON a GOTO 20,', '120 END'
]
const draft = convert(editing.join('\r')+'\r')
assert.deepEqual(draft.raw.map(([n]) => n),[3,4,5,6,7,9,10,11,12,13,14])
assert.equal(draft.decoded.records[7].tokens[1].tag,2)
// Apply the edits to the recovered draft. Leave PRINT a untouched.
const corrected = draft.decoded.source.split('\r')
corrected[0] = '10 DEFSTR a'
corrected[1] = '20 a="ok"'
corrected[4] += '"'
corrected[5] += ' 60'
corrected[6] += 'b'
corrected[8] += '"'
corrected[9] += ' PRINT 8'
corrected[10] = '85 ' + corrected[10]
corrected[11] = corrected[11].slice(2)
corrected[12] = '100 GOSUB 120'
corrected[13] += '120'
const after = convert(corrected.join('\r'))
assert.deepEqual(after.raw,[[3,'blank'],[4,'blank']])
assert.equal(after.decoded.records[1].tokens[0].tag,3)
assert.equal(after.decoded.records[7].tokens[1].tag,3)
assert.deepEqual(convert(after.decoded.source).bytes,after.bytes)
assert.deepEqual(convert(draft.decoded.source).bytes,draft.bytes)
assert.deepEqual(convert('\r  \r\t').raw,[[1,'blank'],[2,'blank'],[3,'blank']])
assert.equal(convert('').decoded.records.length,0)
assert.throws(() => convert('X'.repeat(256)),/exceeds editor limit/)
const report = result => ({rows:result.decoded.records.length,bytes:result.bytes.length,
  raw:result.raw, slots:result.slots, references:result.decoded.caches.length})
const examples = {}
for (const name of ['TIMES','LIFE','BOUNCE','CAVERNS']) {
  const result = convert(readSource(name))
  assert.deepEqual(result.raw,[])
  examples[name] = report(result)
}
console.log(JSON.stringify({mixed:report(test),draft:report(draft),corrected:report(after),examples},null,2))
}
