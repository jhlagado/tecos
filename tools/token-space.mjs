// Hold payloads, names and numbers fixed while changing keyword case.
// Compare the same token stream with different spelling representations.
import assert from 'node:assert/strict'
import { capture, listing } from './token-audit.mjs'
import { format } from './token-formats.mjs'
import { pack, unpack } from './token-pack.mjs'

function keywords({lines,probe},scope) {
  const edits = lines.map(() => [])
  for (const {row,text} of probe.comments) edits[row].push(lines[row].length-text.length-3)
  for (const [i,{tokens}] of probe.records.entries()) {
    for (const {tag,pos} of tokens) {
      if (tag === 0x83 || (scope === 'all' && tag >= 128)) edits[i].push(pos)
    }
  }
  return lines.map((line,i) => {
    const chars = [...line]
    for (const pos of edits[i]) {
      const word = line.slice(pos).match(/^[A-Z]+/)?.[0]
      if (!word) continue
      const text = scope === 'mixed' ? word[0]+word.slice(1).toLowerCase() : word.toLowerCase()
      chars.splice(pos,word.length,...text)
    }
    return chars.join('')
  })
}

function compare(lines,probe) {
  const source = lines.join('\r')+'\r'
  const trial = compact => {
    const input = format({lines,source,probe:structuredClone(probe)},compact)
    const buf = pack(input,3,true,'list')
    const decoded = unpack(buf)
    assert.equal(decoded.source,source)
    return {input,decoded,bytes:buf.length}
  }
  const before = trial(false), after = trial(true)
  assert.deepEqual(before.decoded.records,after.decoded.records)
  const {dict,profile,mode,modes} = after.input
  const {sizes,records} = after.decoded
  const tails = modes[mode].tails
  // Exact byte counts for staging a replacement that reuses the same
  // slots and row deltas. Count the sparse entry as well as the record.
  const size = x => x < 255 ? 1 : 3
  let previous = -1, metadata = 1
  const staged = sizes.map((n,i) => {
    const length = tails[i].length
    if (!length) return n
    const extra = size(i-previous)+size(length)+length
    previous = i
    metadata += extra
    return n+extra
  })
  assert.equal(after.bytes,2+dict.length+metadata+sizes.reduce((a,b)=>a+b,0)+2)
  const largest = Math.max(...staged)
  return {before:before.bytes,after:after.bytes,profile,metadata,largest,
    row:staged.indexOf(largest)+1,withLineBuffer:largest+256,rows:records.length}
}

function measure(name) {
  const input = listing(name)
  const result = {}
  for (const scope of ['original','mixed','all','alternating']) {
    let lines = scope === 'original' ? input.lines : keywords(input,scope)
    if (scope === 'alternating') lines = lines.map((line,i) => i%2 ? line : input.lines[i])
    const probe = scope === 'original' ? input.probe : capture(name,lines,true)
    assert.deepEqual(probe.records,input.probe.records)
    assert.deepEqual(probe.comments,input.probe.comments)
    result[scope] = compare(lines,probe)
  }
  return result
}

// Force exceptions after the initial case has been chosen. Dollar
// sequences must survive reconstruction without JS substitution.
function stress(n) {
  const value = '$&$1'+'K'.repeat(n)
  const lines = ['10 DATA 1','20 REM hello','30 PRINT 0',
    '40   dAtA "' + value + '"   :PRINT 7','50   rEm '+value+'  ',
    '60 PRINT    "'+value+'"  ']
  assert(lines.every(line => line.length <= 255))
  const probe = capture('stress',lines,true)
  assert.equal(probe.rejected,undefined)
  return compare(lines,probe)
}
// Exercise every casing of DATA and REM, preserving their contents.
function cases() {
  const lines = []
  for (const key of ['DATA','REM']) {
    for (let mask=0;mask < (1<<key.length);mask++) {
      const word = [...key].map((c,i) => mask & (1<<i) ? c.toLowerCase() : c).join('')
      lines.push((lines.length+1)+' '+word+' "Upper:lower $1"  ')
    }
  }
  return compare(lines,capture('case',lines,true))
}
const casing = cases()
assert.equal(casing.metadata,1+22*6)
const short = stress(12), long = stress(220)
assert.equal(short.metadata,long.metadata)
assert.equal(long.after-short.after,3*(220-12))
// Expansion matters even for syntax the interpreter will later reject.
// The scanner alone can emit many DEF work areas or decimal caches.
const wide = ['1 '+ 'dEf'.repeat(84), '2 '+'.'.repeat(253),
  '3 PRINT '+ '0;'.repeat(123), '4 PRINT '+'.5;'.repeat(82)]
const probe = capture('expansion',wide,true)
assert.equal(probe.rejected,undefined)
const pressure = wide.map((line,i) => {
  const row = probe.records[i]
  const single = {records:[row],comments:[],directives:[],slots:0}
  return compare([line],single)
})
const examples = {}
for (const name of ['TIMES','LIFE','BOUNCE','CAVERNS']) {
  const item = examples[name] = measure(name)
  for (const key of ['mixed','all']) assert.equal(item[key].after,item.original.after)
}
console.log(JSON.stringify({short,long,casing,pressure,examples},null,2))
