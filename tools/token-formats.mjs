// Host sizing experiment on the four released listings. The Z80 supplies
// the tokens. Only the extra spelling and layout data is encoded here.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { destinations, listing } from './token-audit.mjs'

const table = name => JSON.parse(readFileSync(new URL('../test/token-' + name + '.json', import.meta.url)))
const words = { ...table('spellings'), ...table('extensions') }
const regs = { 0:'a', 1:'c', 2:'b', 3:'e', 4:'d', 5:'l', 6:'h', 129:'bc', 131:'de', 133:'hl' }
const isName = t => t.tag >= 1 && t.tag <= 7
const domain = t => Number(t.tag === 3)
const ascii = text => [...Buffer.from(text, 'ascii')]

function spelling(t, names) {
  const { tag, payload } = t
  if (isName(t)) return names[domain(t)][payload]
  if (tag === 8) return String(payload)
  if (tag === 9) return regs[payload]
  if (tag === 10) return '"' + payload + '"'
  if (tag === 18) return payload
  if (tag === 0xd0) return '-'
  if (tag === 12) return payload.trimEnd()
  if (tag === 0x83) return 'DATA' + payload
  if (tag === 0x8f) return 'REM' + payload
  if (tag < 128) return String.fromCharCode(tag)
  return words[tag.toString(16).toUpperCase()]
}

// Default spaces for tight and spaced listings. Store exceptions per row.
function gap(parts, i, spaced) {
  if (!i) return ' '
  const a = parts[i-1], b = parts[i]
  if (/^[,;:)]/.test(b) || a.endsWith('(')) return ''
  if (b === '(') return /^(IF|THEN|AND|OR|PRINT|TO|ELSE)$/.test(a) ? ' ' : ''
  if (spaced) return ' '
  return /[A-Z]$/.test(a) || /^[A-Z]/.test(b) && !/[:,;=+*/<>-]/.test(a) ? ' ' : ''
}

// One preference byte. Learn each class from its first occurrence.
// Keep spacing independent of the original and displayed keyword case.
const caseBits = word => [...word].reduce((mask,c,i) =>
  mask | (/[a-z]/.test(c) ? 1 << i : 0),0)

function caseDefaults(records,lines) {
  let rem, data, lower
  for (const [r,row] of records.entries()) for (const {tag,pos} of row.tokens) {
    const at = lines[r].slice(pos)
    if (tag === 0x8f) rem ??= caseBits(at.slice(0,3))
    else if (tag === 0x83) data ??= caseBits(at.slice(0,4))
    else if (tag >= 128 && /^[a-z]/i.test(at)) lower ??= /^[a-z]/.test(at)
  }
  return (rem ?? 0) | ((data ?? 0) << 3) | (lower ? 128 : 0)
}

function display(part,tag,profile) {
  if (!profile || tag < 128) return part
  if (tag !== 0x83 && tag !== 0x8f) return profile & 128 ? part.toLowerCase() : part
  const n = tag === 0x83 ? 4 : 3
  const mask = n === 4 ? profile >> 3 : profile
  let keyword = ''
  for (let i=0;i<n;i++) keyword += mask & (1 << i) ? part[i].toLowerCase() : part[i]
  return keyword + part.slice(n)
}

const literal = t => [10,0x83,0x8f].includes(t.tag) && t.payload.length

// Positions toggle a space. Zero introduces a span replacement.
// In profiled documents 80h inserts the token's existing payload.
function exceptions(tokens, parts, spans, spaced, profile) {
  const out = []
  parts.forEach((part, i) => {
    const space = gap(parts, i, spaced)
    const t = tokens[i]
    const shown = display(part,t.tag,profile)
    if (spans[i] === space + shown) return
    assert(i < 255)
    if (spans[i] === (space ? '' : ' ') + shown) out.push(i+1)
    else {
      // Zero is never a token index. Use it for case alone and keep
      // both the keyword and its payload out of the replacement text.
      if (profile !== undefined && (t.tag === 0x83 || t.tag === 0x8f)) {
        const n = t.tag === 0x83 ? 4 : 3
        const mask = caseBits(spans[i].slice(space.length,space.length+n)) << (n === 4 ? 3 : 0)
        if (spans[i] === space + display(part,t.tag,mask)) {
          out.push(0,0,i+1,mask)
          return
        }
      }
      const bytes = ascii(spans[i])
      if (profile !== undefined && literal(t)) {
        const at = spans[i].lastIndexOf(t.payload)
        assert(at >= 0)
        bytes.splice(at,t.payload.length,128)
      }
      out.push(0,i+1,bytes.length,...bytes)
    }
  })
  return Buffer.from(out)
}

export function restore(row, names, tail, spaced, profile) {
  const parts = row.tokens.map(t => spelling(t, names))
  const shown = parts.map((part,i) => display(part,row.tokens[i].tag,profile))
  const spans = shown.map((part, i) => gap(parts, i, spaced) + part)
  for (let p = 0; p < tail.length;) {
    const i = tail[p++] - 1
    if (i >= 0) spans[i] = (gap(parts, i, spaced) ? '' : ' ') + shown[i]
    else {
      if (!tail[p]) {
        assert(profile !== undefined)
        p++
        const j = tail[p++] - 1
        spans[j] = gap(parts,j,spaced) + display(parts[j],row.tokens[j].tag,tail[p++])
        continue
      }
      const index = tail[p++] - 1, length = tail[p++]
      const text = tail.toString('latin1',p,p+length)
      spans[index] = text.replace('\x80',() => {
        assert(profile !== undefined && literal(row.tokens[index]))
        return row.tokens[index].payload
      })
      p += length
    }
  }
  return row.number + spans.join('')
}

export function sample(name) {
  return format(listing(name))
}

export function format({ source, lines, probe }, compact = false, context) {
  const { records, comments, slots, stream } = probe
  const names = context?.names ?? [[], []]
  for (const {row, text} of comments) {
    records[row].tokens.push({tag:0x8f, payload:text, size:1+text.length,
      pos:lines[row].length - text.length - 3})
  }
  for (const {row, pos, text} of probe.directives) {
    const tokens = records[row].tokens
    const next = tokens.findIndex(t => t.pos > pos)
    tokens.splice(next < 0 ? tokens.length : next, 0, {tag:18, payload:text, pos})
  }
  const profile = context?.profile ?? (compact ? caseDefaults(records,lines) : undefined)
  let inlineNames = 0
  const spans = records.map(({number,tokens}, r) => {
    let cursor = String(number).length
    assert(lines[r].startsWith(String(number)))
    // A negative hex literal emits both a D0 prefix and its magnitude.
    for (let i = 1; i < tokens.length; i++) {
      if (tokens[i-1].tag === 0xd0) tokens[i].pos = tokens[i-1].pos
    }
    return tokens.map((t, i) => {
      assert(t.pos >= cursor && t.pos < lines[r].length)
      const end = tokens[i+1]?.pos ?? lines[r].length
      const text = lines[r].slice(t.pos, end).trimEnd()
      if (isName(t)) {
        names[domain(t)][t.payload] ??= text
        // Keep the slot and add a length-prefixed spelling at every use.
        inlineNames += text.length + 1
      }
      const part = spelling(t, names)
      assert(part, 'missing spelling for ' + t.tag)
      const start = cursor
      cursor = i+1 === tokens.length ? end : t.pos + text.length
      // DATA owns trailing spaces before the colon, including all padding.
      if (compact && t.tag === 0x83) cursor = Math.max(cursor,t.pos+4+t.payload.length)
      return lines[r].slice(start, cursor)
    })
  })
  const dict = Buffer.from(names.flatMap(list => [list.length,
    ...Array.from(list, text => [text.length, ...ascii(text)]).flat()]))
  assert.equal(names[0].length + names[1].length, slots)
  let p = 0
  const decoded = [0,1].map(() => Array.from({length:dict[p++]}, () => {
    const n = dict[p++]
    p += n
    return dict.toString('ascii', p-n, p)
  }))
  assert.deepEqual(decoded, names)
  const modes = [false,true].map(spaced => {
    const tails = records.map(({tokens}, r) =>
      exceptions(tokens,tokens.map(t => spelling(t, decoded)),spans[r],spaced,profile))
    const recovered = records.map((row,r) => restore(row,decoded,tails[r],spaced,profile))
    assert.deepEqual(recovered, lines)
    assert.equal(recovered.join('\r') + '\r', source)
    return { tails, bytes:tails.reduce((n,t) => n+t.length, 0) }
  })
  const mode = Number(modes[1].bytes < modes[0].bytes)
  return { source, records, profile, mode, dict, modes, inlineNames, stream, lines }
}

export function measure(name, input = sample(name)) {
  const { source, records, mode, dict, modes, inlineNames, stream, lines } = input
  const fixed = dict.length + 1 + 2 // dictionary, spacing mode, EOF word
  const rows = records.map(({tokens}, r) => {
    const refs = new Set()
    let fused = 0, small = 0, length = 5 + modes[mode].tails[r].length
    destinations(tokens, (j,n,i) => {
      refs.add(j)
      assert.equal(tokens[j].tag, 8)
      if (j === i+1 && [0x89,0x8d].includes(tokens[i].tag)) fused++
    })
    tokens.forEach(({tag,payload,size}, i) => {
      if (tag === 8 && payload < 256 && !refs.has(i)) small++
      length += tag === 10 || tag === 0x83 ? payload.length + 2 : size
    })
    const full = length + 2*refs.size
    // Short length 1..254 includes itself. FF adds a 16-bit length.
    const short = n => n-1 <= 254 ? n-1 : n+1
    return { full, short:short(full), branch:short(full-fused), byte:short(full-fused-small) }
  })
  const layouts = {}
  for (const key of Object.keys(rows[0])) {
    const sizes = rows.map(r => r[key])
    const bytes = fixed + sizes.reduce((a,b) => a+b, 0)
    layouts[key] = { bytes, maxRow:Math.max(...sizes), spareAtOldCeiling:24084-bytes }
  }
  return { name, source:source.length, oldTextAndStream:source.length+1+stream,
    dictionary:dict.length, inlineNames, tight:modes[0].bytes, spaced:modes[1].bytes,
    recoveredRows:lines.length, layouts }
}
if (process.argv[1] === fileURLToPath(import.meta.url))
  console.log(JSON.stringify(['TIMES','LIFE','BOUNCE','CAVERNS'].map(name => measure(name)),null,2))
