// Host reference for the explicit editor command. Reconstruct positions
// from the document, never from the text that originally produced it.
import assert from 'node:assert/strict'
import { convert } from './token-lines.mjs'
import { destinations } from './token-audit.mjs'
import { unpack } from './token-pack.mjs'

function check(ok,row,reason) {
  if (!ok) throw new Error('Editor row '+(row+1)+' — '+reason)
}

export function renumber(bytes,start=10,step=10,capacity=24084) {
  const {source} = unpack(bytes,true)
  const {rows} = convert(source,true)
  const lines = source.split('\r')
  const labels = new Map()
  check(Number.isInteger(start) && start>=0 && start<64000 &&
    Number.isSafeInteger(step) && step>0,0,'invalid range')
  for (const [i,row] of rows.entries()) {
    if (row.raw !== undefined) {
      check(!row.raw.trim(),i,'unfinished line')
      continue
    }
    check(!labels.has(row.number),i,'duplicate label')
    const number = start+step*labels.size
    check(number<64000,i,'number overflow')
    labels.set(row.number,number)
  }
  const expected = []
  for (const [i,row] of rows.entries()) {
    if (row.raw !== undefined) continue
    const edits = [[0,String(row.number).length,labels.get(row.number)]]
    destinations(row.tokens,(j,n,_,trap)=>{
      const target = labels.get(n)
      check(target!==undefined,i,'missing label')
      check(!trap || target!==0,i,'would disable error handler')
      const at = row.tokens[j].pos
      const end = row.tokens[j+1]?.pos ?? lines[i].length
      const spelling = lines[i].slice(at,end).trimEnd()
      const digits = spelling.replace(/[ \t]/g,'')
      check(/^\d+$/.test(digits) && Number(digits)===n,i,'unsupported target spelling')
      edits.push([at,at+spelling.length,target])
      expected.push(target)
    })
    for (const [from,to,value] of edits.reverse()) {
      lines[i] = lines[i].slice(0,from)+value+lines[i].slice(to)
    }
    check(lines[i].length<=255,i,'line too long')
  }
  const result = convert(lines.join('\r'),true)
  check(result.bytes.length<=capacity,rows.length-1,'document full')
  // Recheck the complete dependency graph before committing the edit.
  assert.deepEqual(result.decoded.records.map(r=>r.number),rows.map(r=>labels.get(r.number)))
  assert.deepEqual(result.decoded.caches.map(p=>result.bytes.readUInt16LE(p-2)),expected)
  return result
}
