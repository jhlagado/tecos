// Host experiment on the packed document only. A replacement has already
// been scanned against the document's existing slots and spelling settings.
import assert from 'node:assert/strict'
import { capture, listing } from './token-audit.mjs'
import { format } from './token-formats.mjs'
import { pack, sparseRow, unpack } from './token-pack.mjs'

const count = n => n < 255 ? [n] : [255,n & 255,n >> 8]

// Find the current exception and the delta of the next exception. A
// replacement can change that delta's width even when it has no tail.
function locate(buf,index) {
  assert.equal(buf[0] & 0xf6,0xd6)
  let p = 2
  for (let group=0;group<2;group++) {
    let names = buf[p++]
    while (names--) p += 1+buf[p]
  }
  function read() {
    const n = buf[p++]
    if (n !== 255) return n
    p += 2
    return buf.readUInt16LE(p-2)
  }
  let prev = -1, line = -1, start, end, next
  for (;;) {
    const at = p, delta = read()
    if (!delta) {
      start ??= at
      end ??= at
      break
    }
    line += delta
    if (line < index) prev = line
    else {
      start ??= at
      if (line > index && next === undefined) {
        next = line
        end = p
      }
    }
    const size = read()
    p += size
  }
  for (let i=0;i<index;i++) p += buf[p] === 255 ? buf.readUInt16LE(p+1) : buf[p]
  const length = buf[p] === 255 ? buf.readUInt16LE(p+1) : buf[p]
  assert(length && p+length <= buf.length-2)
  return {start,end,prev,next,p,length}
}

function replace(doc,index,draft,token,tail=[]) {
  const {mem,used} = doc
  assert(draft.length <= 255 && /^[\t -~]*$/.test(draft))
  const {start,end,prev,next,p,length} = locate(mem.subarray(0,used),index)
  function plan(row,formatting) {
    const prefix = formatting.length ? [...count(index-prev),...count(formatting.length)] : []
    const suffix = next === undefined ? [] : count(next-(formatting.length ? index : prev))
    const meta = prefix.length+formatting.length+suffix.length
    const record = sparseRow(row)
    const delta = meta-(end-start)
    const final = used+record-length+delta
    return {row,formatting,prefix,suffix,meta,record,delta,final}
  }
  let change = token && plan(token,tail)
  if (!change || change.final > mem.length) change = plan({raw:draft},[])
  if (change.final > mem.length) return 'full'

  // Shrink first so no intermediate size exceeds max(old,new).
  const {row,formatting,prefix,suffix,meta,record,delta,final} = change
  function move(from,to,n) {
    const shift = n-(to-from)
    assert(doc.used+shift <= mem.length)
    if (shift) mem.copyWithin(to+shift,to,doc.used)
    doc.used += shift
  }
  function writeMeta() {
    move(start,end,meta)
    mem.set(prefix,start)
    mem.set(formatting,start+prefix.length)
    mem.set(suffix,start+prefix.length+formatting.length)
  }
  if (delta < 0) writeMeta()
  const pos = p+Math.min(0,delta)
  move(pos,pos+length,record)
  sparseRow(row,mem.subarray(pos,pos+record))
  if (delta >= 0) writeMeta()
  assert.equal(doc.used,final)
  return row.raw === undefined ? 'token' : 'raw'
}

// Full comparison copies below are test oracles outside the arena.
const packed = input => pack(input,3,true,'list')
const bytes = doc => doc.mem.subarray(0,doc.used)
function arena(initial,capacity) {
  const mem = Buffer.alloc(capacity,0xa5)
  mem.set(initial)
  return {mem,used:initial.length}
}

function exercise(input) {
  const initial = packed(input)
  const doc = arena(initial,initial.length)
  const tails = input.modes[input.mode].tails
  for (const [i,row] of input.records.entries()) {
    assert.equal(replace(doc,i,''),'raw')
    const blank = unpack(bytes(doc))
    assert.equal(blank.records[i].raw,'')
    const lines = input.lines.slice()
    lines[i] = ''
    assert.equal(blank.source,lines.join('\r')+(input.source.endsWith('\r') ? '\r' : ''))
    assert.equal(replace(doc,i,input.lines[i],row,tails[i]),'token')
    assert.deepEqual(bytes(doc),initial)
  }
  return {rows:input.records.length,bytes:initial.length,exceptions:tails.filter(t => t.length).length}
}

function scan(lines) {
  const probe = capture('reserve',lines,true)
  assert.equal(probe.rejected,undefined)
  return format({lines,probe,source:lines.join('\r')+'\r'},true)
}

function limits(line) {
  const lines = ['1 END',line,'3 END']
  const input = scan(lines)
  const full = packed(input)
  const tail = input.modes[input.mode].tails[1]
  const token = input.records[1]
  const blank = arena(full,full.length)
  assert.equal(replace(blank,1,''),'raw')
  const initial = Buffer.from(bytes(blank))
  const rawSize = initial.length-3+sparseRow({raw:line})
  assert(rawSize < full.length)
  for (const [capacity,want] of [[rawSize-1,'full'],[rawSize,'raw'],[full.length-1,'raw'],[full.length,'token']]) {
    const doc = arena(initial,capacity)
    const original = Buffer.from(doc.mem)
    const status = replace(doc,1,line,token,tail)
    assert.equal(status,want)
    if (status === 'full') {
      assert.deepEqual(doc.mem,original)
      assert.equal(doc.used,initial.length)
    } else {
      assert.equal(unpack(bytes(doc)).source,input.source)
      if (status === 'token') assert.deepEqual(bytes(doc),full)
      else assert.equal(doc.used,rawSize)
    }
  }
  return {input:line.length,rawSize,tokenSize:full.length}
}

// At equal total size, growing either component first would overflow.
const compact = scan(['1 END','2 end','3 END'])
const expanded = scan(['1 END','2 PRINT 1;2;3;','3 END'])
const a = packed(compact), b = packed(expanded)
assert.equal(a.length,b.length)
const swap = arena(a,a.length)
for (const input of [expanded,compact]) {
  assert.equal(replace(swap,1,input.lines[1],input.records[1],input.modes[input.mode].tails[1]),'token')
  assert.deepEqual(bytes(swap),packed(input))
}
const examples = {}
for (const name of ['TIMES','LIFE','BOUNCE','CAVERNS']) examples[name] = exercise(format(listing(name),true))
const limitsByLine = ['2 '+'.'.repeat(253),'2 PRINT '+'.5;'.repeat(82),'2 PRINT '+'0;'.repeat(123)].map(limits)
const deltas = Array.from({length:260},(_,i) => i+' '+([100,254,259].includes(i) ? 'end' : 'END'))
const boundary = exercise(scan(deltas))
console.log(JSON.stringify({examples,limitsByLine,boundary,swapBytes:swap.used},null,2))
