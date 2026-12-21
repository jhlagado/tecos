// Experimental in-memory layouts. Feed the real tokeniser's captured output
// into a byte writer, then recover text and operands from the bytes alone.
import assert from 'node:assert/strict'
import { fileURLToPath } from 'node:url'
import { createHash } from 'node:crypto'
import { destinations } from './token-audit.mjs'
import { measure, restore, sample } from './token-formats.mjs'

const word = n => {
  assert(Number.isInteger(n) && n >= 0 && n <= 65535)
  return [n & 255, n >> 8]
}
const layouts = ['full', 'short', 'branch', 'byte']
const small = 11, reference = 13, jump = 16, sub = 17
const raw = 65535

function frame(body, variant) {
  if (!variant) return [...word(body.length+2), ...body]
  if (body.length+1 <= 254) return [body.length+1, ...body]
  return [255, ...word(body.length+3), ...body]
}

// Both the counter and writer see exactly the same token emissions.
function emit(row,variant,numeric,put) {
  const {number, tokens} = row
  assert(number < 64000)
  put(...word(number))
  const refs = new Map(), fused = new Set()
  destinations(tokens, (j, n, i) => {
    refs.set(j,n)
    if (variant >= 2 && j === i+1 && [0x89,0x8d].includes(tokens[i].tag)) fused.add(i)
  })
  tokens.forEach(({tag,payload}, i) => {
    if (fused.has(i)) put(tag === 0x89 ? jump : sub)
    else if (refs.has(i)) {
      if (!fused.has(i-1)) put(reference)
      put(...word(refs.get(i)), 0, 0)
    } else if (tag === 8) {
      if (variant === 3 && payload <= 255) put(small, payload)
      else put(tag, ...word(payload))
    } else if (tag <= 7 || tag === 9) put(tag,payload)
    else if ([10,12,18,0x83,0x8f].includes(tag)) {
      assert(payload.length <= 255)
      put(tag)
      if (tag !== 0x8f) put(payload.length)
      put(...Buffer.from(payload,'ascii'))
      if (numeric && tag === 12) put(0,0,0,0)
    } else if (tag === 0x96) put(tag,...Array(18).fill(0))
    else {
      assert(tag >= 32)
      put(tag)
    }
  })
}

// Sparse variant with decimal caches. Count before requesting space,
// then emit directly to the reserved interval. Raw text has no token zero.
export function sparseRow(row, output) {
  const rawLine = row.raw !== undefined
  if (!output) {
    let n = rawLine ? 2+row.raw.length : 1
    if (!rawLine) emit(row,3,true,(...bytes) => { n += bytes.length })
    return n+(n+1 <= 254 ? 1 : 3)
  }
  const size = output.length
  const width = size <= 254 ? 1 : 3
  output[0] = width === 1 ? size : 255
  if (width === 3) output.writeUInt16LE(size,1)
  if (rawLine) {
    output.writeUInt16LE(raw,width)
    output.write(row.raw,width+2,'ascii')
  } else {
    let p = width
    emit(row,3,true,(...bytes) => {
      output.set(bytes,p)
      p += bytes.length
    })
    assert.equal(p,size-1)
    output[p] = 0
  }
  return size
}

function encodeRow(row, tail, variant, numeric, front) {
  if (row.raw !== undefined) {
    const data = [...word(raw), ...Buffer.from(row.raw,'ascii')]
    if (front && data.length+1 > 254) return [255,...word(data.length+5),0,0,...data]
    return frame(data,variant)
  }
  const body = []
  emit(row,variant,numeric,(...bytes) => body.push(...bytes))
  if (front && (tail.length || body.length+2 > 254)) {
    return [255,...word(6+tail.length+body.length),...word(tail.length),...tail,...body,0]
  }
  return frame([...body, 0, ...tail], variant)
}

export function pack({records, dict, mode, modes, source, profile}, variant, numeric = false, style = 'tail') {
  const zero = style === 'zero'
  if (zero) {
    assert(variant === 3 && numeric)
    style = 'list'
  }
  assert(['tail','front','list'].includes(style))
  const front = style === 'front', list = style === 'list'
  assert(style === 'tail' || variant)
  const flags = (front ? 32 : 0) + (numeric ? 16 : 0) + variant*2 + mode + (source.endsWith('\r') ? 8 : 0)
  const bytes = [flags + (list ? 64 : 0) + (profile === undefined ? 0 : 128)]
  if (profile !== undefined) bytes.push(profile)
  bytes.push(...dict)
  const tails = modes[mode].tails
  if (list) {
    const count = n => n < 255 ? [n] : [255,...word(n)]
    let previous = -1
    for (const [i,tail] of tails.entries()) {
      if (!tail.length) continue
      bytes.push(...count(i-previous),...count(tail.length),...tail)
      previous = i
    }
    bytes.push(0)
  }
  for (const [i,row] of records.entries()) {
    if (zero) bytes.push(...packedRow(row))
    else bytes.push(...encodeRow(row, list ? [] : tails[i], variant, numeric, front))
  }
  return Buffer.from([...bytes, 0, 0])
}

export function packedRow(row) {
  const encoded = encodeRow(row, [], 3, true, false)
  if (encoded[0] !== 255) return encoded
  const distance = encoded.length-2
  if (distance === 255) return [255,...encoded.slice(3)]
  return [0,distance >> 8,distance & 255,...encoded.slice(3)]
}

export function unpack(buf, zero = false, single) {
  let p = 0, limit = buf.length
  function take(n) {
    assert(p+n <= limit, 'truncated record')
    p += n
    return buf.subarray(p-n,p)
  }
  const byte = () => take(1)[0]
  const u16 = () => take(2).readUInt16LE()
  const text = () => take(byte()).toString('ascii')
  const flags = single?.flags ?? byte(), variant = (flags >> 1) & 3
  assert((flags & 127) < 96)
  const profile = single?.profile ?? (flags & 128 ? byte() : undefined)
  const names = single?.names ?? [0,1].map(() => Array.from({length:byte()}, text))
  const exceptions = new Map()
  if (single) exceptions.set(0,single.tail)
  else if (flags & 64) {
    const count = () => {
      const n = byte()
      return n === 255 ? u16() : n
    }
    let row = -1
    for (let delta = count(); delta; delta = count()) {
      row += delta
      exceptions.set(row,take(count()))
    }
  }
  const first = p
  const caches = [], decimals = [], stubs = [], records = [], lines = [], sizes = []
  for (;;) {
    const start = p
    let length = variant ? byte() : u16()
    if (zero && !length && buf[p]) length = take(2).readUInt16BE()+2
    if (!length) {
      if (variant) assert.equal(byte(),0)
      assert.equal(p,buf.length)
      break
    }
    const extended = !zero && variant && length === 255
    if (extended) length = u16()
    sizes.push(length)
    limit = start + length
    assert(limit <= buf.length)
    const prefix = extended && (flags & 32) ? take(u16()) : exceptions.get(records.length)
    exceptions.delete(records.length)
    const number = u16()
    if (number === raw) {
      const line = take(limit-p).toString('ascii')
      records.push({raw:line})
      lines.push(line)
    } else {
      assert(number < 64000)
      const tokens = []
      for (;;) {
        let tag = byte(), payload
        if (!tag) break
        if (tag === jump || tag === sub || tag === reference) {
          if (tag !== reference) tokens.push({tag:tag === jump ? 0x89 : 0x8d})
          tag = 8
          payload = u16()
          assert(payload < 64000)
          caches.push(p)
          take(2)
        } else if (tag === small) {
          tag = 8
          payload = byte()
        } else if (tag === 8) payload = u16()
        else if (tag <= 7 || tag === 9) payload = byte()
        else if (tag === 12 || tag === 14) {
          assert(tag === 12 || (flags & 16))
          tag = 12
          const at = p-1
          payload = text()
          if (flags & 16) {
            decimals.push([at,p])
            take(4)
          }
        } else if (tag === 10 || tag === 18 || tag === 0x83) payload = text()
        else if (tag === 0x8f) {
          const end = buf.subarray(p,limit).indexOf(0)
          assert(end >= 0)
          payload = take(end).toString('ascii')
        } else if (tag === 0x96) {
          stubs.push(p)
          take(18)
        }
        else assert(tag >= 32)
        tokens.push({tag,payload})
      }
      const row = {number,tokens}
      records.push(row)
      lines.push(restore(row,names,prefix ?? take(limit-p),flags & 1,profile))
    }
    assert.equal(p,limit)
    if (single) break
    limit = buf.length
  }
  assert.equal(exceptions.size,0)
  return { first, source:lines.join('\r') + (flags & 8 ? '\r' : ''), records, caches, decimals, stubs, sizes }
}

function check(name) {
  const input = sample(name)
  const projected = measure(name,input).layouts
  const tokens = records => records.map(({number,tokens}) =>
    [number, tokens.map(({tag,payload}) => [tag,payload])])
  const expected = tokens(input.records)
  const refs = input.records.flatMap(row => destinations(row.tokens))
  const results = {}
  for (const key of [...layouts,'cached']) {
    const numeric = key === 'cached'
    const variant = numeric ? 3 : layouts.indexOf(key)
    const buf = pack(input,variant,numeric)
    const result = unpack(buf)
    if (!numeric) {
      assert.equal(buf.length,projected[key].bytes)
      assert.equal(Math.max(...result.sizes),projected[key].maxRow)
    } else {
      const count = input.records.flatMap(r => r.tokens).filter(t => t.tag === 12).length
      assert.equal(result.decimals.length,count)
      assert.equal(buf.length,projected.byte.bytes + 4*count)
    }
    assert.deepEqual(tokens(result.records),expected)
    assert.equal(result.source,input.source)
    assert.deepEqual(result.caches.map(p => buf.readUInt16LE(p-2)),refs)
    results[key] = { bytes:buf.length, sha256:createHash('sha256').update(buf).digest('hex') }
    for (const p of result.caches) buf.writeUInt16LE(0xffff,p)
    for (const p of result.stubs) buf.fill(0xa5,p,p+18)
    for (const [at,p] of result.decimals) {
      buf[at] = 14
      buf.writeUInt32LE(0x123400ff,p)
    }
    assert.deepEqual(unpack(buf),result)
    assert.throws(() => unpack(buf.subarray(0,-1)), /truncated record/)
  }
  return { name, rows:expected.length, references:refs.length, results }
}

// Constructed operands exercise the record boundary independently of the
// released scanner, which cannot import unnumbered and out-of-order rows.
function edges() {
  const unfinished = ['','  ', '42 PRINT "still typing', '   10\tgo', 'X'.repeat(255)]
  const labels = [32767,32768,63999,0]
  const records = [
    ...unfinished.map(raw => ({raw})),
    ...labels.map((n,i) => ({number:labels[(i+1)%labels.length],
      tokens:[{tag:0x89},{tag:n > 32767 ? 12 : 8,payload:n > 32767 ? String(n) : n}]})),
    {number:20,tokens:[{tag:0x8f,payload:' GOTO 100:REM'}]},
    {number:30,tokens:[{tag:0x83,payload:' "GOTO 90:END",2'}]},
    {number:40,tokens:[{tag:0x99},{tag:10,payload:'GoTo 50'}]},
    {number:50,tokens:[{tag:0x99},{tag:12,payload:'1.25'}]},
    {number:60,tokens:[{tag:0x99},{tag:8,payload:255},{tag:44},{tag:8,payload:256}]}
  ]
  const lines = [...unfinished, '32768 GOTO 32767','63999 GOTO 32768','0 GOTO 63999',
    '32767 GOTO 0','20 REM GOTO 100:REM','30 DATA "GOTO 90:END",2',
    '40 PRINT "GoTo 50"','50 PRINT 1.25','60 PRINT 255, 256']
  const modes = [null,{tails:records.map(() => [])}]
  for (const variant of layouts.keys()) {
    for (const ending of ['', '\r']) {
      const source = lines.join('\r') + ending
      const buf = pack({records,dict:[0,0],mode:1,modes,source},variant,true)
      const result = unpack(buf)
      assert.equal(result.source,source)
      assert.deepEqual(result.caches.map(p => buf.readUInt16LE(p-2)), labels)
      assert.equal(result.decimals.length,1)
      assert.equal(result.sizes[4],variant ? 260 : 259)
      for (const p of result.caches) buf.writeUInt16LE(0x6000,p)
      assert.equal(unpack(buf).source,source)
    }
  }
  for (const n of [251,252]) {
    const bytes = encodeRow({raw:'x'.repeat(n)},[],1,true)
    assert.equal(bytes.length,n === 251 ? 254 : 257)
    assert.equal(bytes[0],n === 251 ? 254 : 255)
  }
  assert.throws(() => encodeRow({number:64000,tokens:[]},[],1,true),assert.AssertionError)
  return { labels, rawRows:unfinished.length, rows:records.length, cases:layouts.length*2 }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const examples = ['TIMES','LIFE','BOUNCE','CAVERNS'].map(check)
  console.log(JSON.stringify({ examples, edges:edges() },null,2))
}
