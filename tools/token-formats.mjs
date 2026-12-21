// Host sizing experiment on the four released listings. The Z80 supplies
// the tokens. Only the extra spelling and layout data is encoded here.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { destinations, listing } from './token-audit.mjs'

const table = name => JSON.parse(readFileSync(new URL('../test/token-' + name + '.json', import.meta.url)))
const words = { ...table('spellings'), ...table('extensions') }
const regs = { 0:'a', 1:'c', 2:'b', 129:'bc', 131:'de', 133:'hl' }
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

// One-based positions toggle a space. Zero introduces a literal replacement
// for the complete span including its preceding whitespace.
function exceptions(parts, spans, spaced) {
  const out = []
  parts.forEach((part, i) => {
    const space = gap(parts, i, spaced)
    if (spans[i] === space + part) return
    assert(i < 255)
    if (spans[i] === (space ? '' : ' ') + part) out.push(i+1)
    else out.push(0, i+1, spans[i].length, ...ascii(spans[i]))
  })
  return Buffer.from(out)
}

export function restore(row, names, tail, spaced) {
  const parts = row.tokens.map(t => spelling(t, names))
  const spans = parts.map((part, i) => gap(parts, i, spaced) + part)
  for (let p = 0; p < tail.length;) {
    const i = tail[p++] - 1
    if (i >= 0) spans[i] = (gap(parts, i, spaced) ? '' : ' ') + parts[i]
    else {
      const index = tail[p++] - 1, length = tail[p++]
      spans[index] = tail.toString('ascii', p, p + length)
      p += length
    }
  }
  return row.number + spans.join('')
}

export function sample(name) {
  return format(listing(name))
}

export function format({ source, lines, probe }) {
  const { records, comments, slots, stream } = probe
  const names = [[], []]
  for (const {row, text} of comments) {
    records[row].tokens.push({tag:0x8f, payload:text, size:1+text.length,
      pos:lines[row].length - text.length - 3})
  }
  for (const {row, pos, text} of probe.directives) {
    const tokens = records[row].tokens
    const next = tokens.findIndex(t => t.pos > pos)
    tokens.splice(next < 0 ? tokens.length : next, 0, {tag:18, payload:text, pos})
  }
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
      exceptions(tokens.map(t => spelling(t, decoded)), spans[r], spaced))
    const recovered = records.map((row,r) => restore(row, decoded, tails[r], spaced))
    assert.deepEqual(recovered, lines)
    assert.equal(recovered.join('\r') + '\r', source)
    return { tails, bytes:tails.reduce((n,t) => n+t.length, 0) }
  })
  const mode = Number(modes[1].bytes < modes[0].bytes)
  return { source, records, mode, dict, modes, inlineNames, stream, lines }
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
