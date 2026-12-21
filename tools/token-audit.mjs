// Run after tools/build.mjs. Supply the Tecos revision 51 build directory's parent.
// The one-line feed is a sizing probe only. Never execute its expired pointers.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { resolve } from 'node:path'
import { createHash } from 'node:crypto'

const root = resolve(process.argv[2])
const { Machine, symbolsFromD8 } = await import(root + '/host/machine.mjs')
const { parseContainer, findVolume, volumePayload } = await import(root + '/tools/lib/container.mjs')
const { CpmVolume } = await import(root + '/tools/lib/cpmfs.mjs')
const read = name => readFileSync(root + '/dist/' + name)
const sha = data => createHash('sha256').update(data).digest('hex')
const rom = read('tecos.rom'), card = read('starter.img')
assert.equal(sha(card), 'd6171e5b69ea83093fe95ae404786e742f4b82ca76aa17287ece63a57de5e8a3')
assert.equal(sha(rom), 'afeeecf75ddd8d8047d1d9442f7660d3e4b816b35b63bfbb8a6af348cdb0f10f')
const symbols = symbolsFromD8(JSON.parse(read('tecos.d8.json')))
const s = JSON.parse(readFileSync(new URL('../build/symbols.json', import.meta.url)))
const basic = findVolume(parseContainer(card), 'BASIC')
const disk = image => new CpmVolume(volumePayload(image, basic), basic.g)
assert.deepEqual(Buffer.from(disk(card).read('BASE.COM')),
  readFileSync(new URL('../build/BASE.COM', import.meta.url)))

// Walk only pre-execution records. Preserve payloads before reusing the feed.
export function decode(m, start, end, line, word, bytes, positions) {
  if (!line.trim()) {
    assert.equal(start, end)
    return null
  }
  assert.equal(word(start), end - start)
  const number = word(start + 2)
  assert.equal(number, parseInt(line, 10))
  const tokens = []
  let p = start + 4
  while (p < end - 1) {
    const at = p, tag = m.read(p++)
    let payload
    if (tag === 10 || tag === 0x83) {
      const length = m.read(p++)
      const inline = tag === 10 && length < 3
      const addr = inline ? p : word(p)
      if (!inline) assert(addr >= s.TEXTBASE && addr + length <= word(s.TEXTEND))
      payload = bytes(addr, length).toString('latin1')
      assert(line.includes(payload))
      p += inline ? length : 2
    } else if ((tag >= 1 && tag <= 7) || tag === 9) {
      payload = m.read(p++)
    } else if (tag === 8) {
      payload = word(p)
      p += 2
    } else if (tag === 12) {
      const length = m.read(p++)
      payload = bytes(p, length).toString('latin1')
      p += length
    } else if (tag === 0x96) {
      assert(bytes(p, 18).every(b => b === 0))
      p += 18
    } else assert(tag >= 32, 'unknown marker ' + tag)
    tokens.push({ tag, payload, size: p - at, pos: positions.get(at - start) })
  }
  assert.equal(p, end - 1)
  assert.equal(m.read(p), 0)
  return { number, size: end - start, tokens }
}

export function capture(name, lines, feed, physical = false) {
  const image = Uint8Array.from(card)
  if (feed) disk(image).write('ROW.BAS', Buffer.from(' '.repeat(255) + '\n'), { text: true })
  const m = new Machine({ rom, symbols, sdImage: image, tms: true, matrix: true,
    clock: new Date('2026-01-01T12:00:00Z') })
  const word = a => m.read(a) + 256 * m.read(a + 1)
  const bytes = (a, n) => Buffer.from(Array.from({length:n}, (_, i) => m.read(a + i)))
  m.runUntil(() => m.ready(), 100e6, 'boot')
  assert.match(m.command('CD A:BASIC'), /A:BASIC>$/)
  m.type('BASE ' + (feed ? 'ROW' : name) + '\r')
  m.runUntil(() => m.pc === s.EDKEY && word(m.cpu.cpu.sp) === s.EDWAIT + 3, 200e6, 'editor')
  assert.equal(word(s.CLIP), 0xb600)
  // In a feed only, defer the ascending-order check to the linker.
  // Keep the scanner's real label, spelling positions and slot bindings.
  if (physical) {
    assert(feed && m.read(s.BLFIRST-3) === 0xd2 && word(s.BLFIRST-2) === s.ORDER)
    for (let p=s.BLFIRST-3;p<s.BLFIRST;p++) m.write(p,0)
  }
  m.enqueueInput('\x12', 'matrix')
  const records = [], comments = [], directives = []
  let rejected
  let i = 0, start, lineStart, positions, seen = false, first
  m.runUntil(() => {
    m.pumpInput()
    const c = m.cpu.cpu
    if (m.pc === s.FAIL && start !== undefined) {
      const message = bytes(c.d*256+c.e,64).toString('latin1').split('$')[0].trim()
      rejected = { index:i-1, message }
      return true
    }
    if (m.pc === s.EDSCAN) {
      const end = word(s.PEND)
      if (start !== undefined) {
        const row = decode(m, start, end, lines[i-1], word, bytes, positions)
        if (row) records.push(row)
      } else first = m.cycles
      seen = false
      start = end
      const line = lines[i++]
      if (feed) {
        const buf = Buffer.from(line === undefined ? '\x1a' : line + '\r\x1a', 'latin1')
        assert(buf.length <= 257)
        buf.forEach((v, j) => m.write(s.TEXTBASE + j, v))
        c.h = s.TEXTBASE >> 8
        c.l = s.TEXTBASE & 255
      }
      lineStart = c.h * 256 + c.l
      positions = new Map()
    }
    // A skipped space re-enters tkLoop at the same output offset.
    if (m.pc === s.TKLOOP || m.pc === s.TKFNUP) {
      positions.set(c.d * 256 + c.e - start, c.h * 256 + c.l - lineStart)
    }
    // A default type declaration changes DefTab without emitting a token.
    if (m.pc === s.TDDONE) {
      const pos = positions.get(word(c.sp) - start)
      const end = c.h * 256 + c.l - lineStart
      assert(pos >= 0 && pos < end)
      directives.push({row:i-1, pos, text:lines[i-1].slice(pos,end)})
    }
    if (m.pc === s.TKREM && !seen) {
      seen = true
      const p = c.h * 256 + c.l
      const text = lines[i-1].slice(p-lineStart)
      if (text.includes('\t')) {
        rejected = {index:i-1,message:'tab in comment'}
        return true
      }
      assert.equal(bytes(p,text.length).toString('latin1'),text)
      comments.push({row:i-1, text})
    }
    return m.pc === s.EDREADY
  }, 500e6, name + ' tokenisation')
  if (rejected) return { rejected }
  assert.equal(i, lines.length + 1)
  const slots = m.read(s.NSLOTS)
  assert.equal(word(s.CLIP) - word(s.MEMTOP), 4 * slots)
  const stream = word(s.PEND) - word(s.PROGBASE) + 2
  assert.equal(stream, 2 + records.reduce((n,r) => n + r.size, 0))
  const cells = 4*m.read(s.NNUM) + 3*m.read(s.NSTR)
  assert.equal(m.read(s.NNUM) + m.read(s.NSTR), slots)
  return { records, comments, directives, slots, cells, stream, cycles: m.cycles - first }
}

// Recognise line operands only. Leave expression syntax to the evaluator.
export function destinations(tokens, visit, pending) {
  const refs = []
  for (let i = 0; i < tokens.length; i++) {
    const tag = tokens[i].tag
    if (pending && tag === 0xcb && tokens[i+1]?.tag !== 0xa4) return pending()
    if (pending && tag === 0x91) {
      let k = i+1
      if (tokens[k]?.tag === 0xd3) {
        if (tokens[k+1]?.tag !== 0xb0 || tokens[k+2]?.tag !== 0x89) return pending()
      } else {
        while (k < tokens.length && ![58,0xcc,0x89,0x8d].includes(tokens[k].tag)) k++
        if (k === i+1 || ![0x89,0x8d].includes(tokens[k]?.tag)) return pending()
      }
    }
    const branch = tag === 0x89 || tag === 0x8d || tag === 0xd5 ||
      (tag === 0xa4 && tokens[i-1]?.tag === 0xcb)
    if (!branch && tag !== 0xa7 && tag !== 0xcc) continue
    let j = i + 1
    if (!branch && ![8,12].includes(tokens[j]?.tag)) continue
    for (;;) {
      const t = tokens[j]
      const digits = String(t?.payload).replace(/[ \t]/g,'')
      const n = Number(digits)
      if (![8,12].includes(t?.tag) || !/^\d+$/.test(digits) || n >= 64000) {
        if (pending) return pending()
        assert.fail('expected an unsigned BASIC label')
      }
      // xOnErr consumes ON, ERR, OR, GOTO and a word zero to disarm.
      const disarm = !n && t.tag === 8 && tag === 0x89 && j === i+1 &&
        tokens[i-1]?.tag === 0xb0 && tokens[i-2]?.tag === 0xd3 && tokens[i-3]?.tag === 0x91
      if (!disarm) {
        refs.push(n)
        visit?.(j, n, i, tag === 0x89 && tokens[i-1]?.tag === 0xb0 &&
          tokens[i-2]?.tag === 0xd3 && tokens[i-3]?.tag === 0x91)
      }
      const next = tokens[j+1]?.tag
      if (next !== 44) {
        if (pending && next !== undefined && next !== 58 && next !== 0xcc) return pending()
        break
      }
      let k = i-1
      while (k >= 0 && ![58,0xcc,0xa7,0x91].includes(tokens[k].tag)) k--
      if (pending && (![0x89,0x8d].includes(tag) || tokens[k]?.tag !== 0x91 ||
          tokens[k+1]?.tag === 0xd3 && tokens[k+2]?.tag === 0xb0)) return pending()
      j += 2
    }
  }
  return refs
}

export function readSource(name) {
  const file = Buffer.from(disk(card).read(name + '.BAS'))
  assert(file.includes(26))
  return file.subarray(0,file.indexOf(26)).toString('latin1').replaceAll('\r\n','\r')
}

export function listing(name) {
  const source = readSource(name)
  const lines = source.replace(/\r$/, '').split('\r')
  const probe = capture(name, lines, true)
  assert.equal(probe.rejected,undefined)
  if (name !== 'CAVERNS') assert.deepEqual(capture(name, lines, false), probe)
  return { lines, source, probe }
}

function measure(name) {
  const { lines, source, probe } = listing(name)
  const { records, comments, slots, cells, stream, cycles } = probe
  const refs = records.flatMap(r => destinations(r.tokens))
  const labels = new Set(records.map(r => r.number))
  assert(refs.every(n => labels.has(n)))
  // Independent source count for these listings, excluding literal payloads.
  const fromText = lines.flatMap(line => {
    const code = line.replace(/"[^"]*"/g, '""').replace(/\bREM\b.*/i, '').replace(/\bDATA\b[^:]*/gi, '')
    const matches = code.matchAll(/\b(?:GOTO|GO\s+TO|GOSUB|THEN|ELSE|RESUME)\s*(\d+(?:\s*,\s*\d+)*)/gi)
    return Array.from(matches).flatMap(match => match[1].split(',').map(Number))
  })
  assert.deepEqual(refs, fromText)
  const histogram = {}
  let strings = 0, data = 0, longStrings = 0, dataCount = 0
  for (const {tokens} of records) for (const {tag,size,payload} of tokens) {
    const key = tag.toString(16).padStart(2,'0')
    const entry = histogram[key] ??= { count: 0, bytes: 0 }
    entry.count++
    entry.bytes += size
    if (tag === 10 && payload.length > 2) { strings += payload.length; longStrings++ }
    if (tag === 0x83) { data += payload.length; dataCount++ }
  }
  const rem = comments.reduce((sum, {text}) => sum + 1 + text.length, 0)
  const inline = stream + strings + data - 2*(longStrings + dataCount) + rem
  // These fixtures have numbered lines only, no blank records or high targets.
  assert.equal(records.length, lines.length)
  assert(refs.every(n => n <= 32767))
  const lengths = records.map(({size,tokens}) => {
    let total = size + 2 * destinations(tokens).length
    for (const {tag,payload} of tokens) {
      if (tag === 0x83 || (tag === 10 && payload.length > 2)) total += payload.length - 2
    }
    return total
  })
  for (const {row,text} of comments) lengths[row] += 1 + text.length
  assert.equal(lengths.reduce((a,b) => a+b,2), inline + 2*refs.length)
  return { name, source:source.length, lines:lines.length, records:records.length,
    framing:5*records.length+2, stream, slots, names:4*slots, cells, cycles,
    normalRunCompared:name !== 'CAVERNS', references:refs.length, targets:new Set(refs).size,
    longStrings, strings, dataCount, data, commentCount:comments.length, rem,
    projectedMaxRecord:Math.max(...lengths), over255:lengths.filter(n => n > 255).length,
    maxRecord: Math.max(...records.map(r=>r.size)), projectedInline:inline,
    projectedWithCaches:inline+2*refs.length, histogram }
}
if (process.argv[1] === fileURLToPath(import.meta.url))
  console.log(JSON.stringify(['TIMES','LIFE','BOUNCE','CAVERNS'].map(measure),null,2))
