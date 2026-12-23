// Packed editor experiment. Only the arena contains the program. Host
// code coordinates the scanner, sparse spelling entries and transactions.
import assert from 'node:assert/strict'
import { base } from './token-arena.mjs'
import { environment, scan } from './token-row.mjs'
import { unpack, packedRow } from './token-pack.mjs'

const count=n=>n<255?[n]:[255,n&255,n>>8]
const indexBytes=n=>2*Math.ceil(n/16)
const scratch=n=>Math.max(512,256+indexBytes(n))
const full=()=>{throw new RangeError('Document full')}
const namesBytes=env=>Buffer.from(env.names.flatMap(group=>[group.length,
  ...group.flatMap(name=>[name.length,...Buffer.from(name,'ascii')])]))

export function* ascii(chunks) {
  let row='',cr=false
  for (const data of chunks) for (const b of data) {
    if (b===26) { if (row) yield [row,false]; return }
    if (b===10 && cr) {cr=false;continue}
    cr=b===13
    if (cr || b===10) {
      yield [row,true]
      row=''
    } else {
      if (b!==9 && (b<32 || b>126)) throw new Error('Invalid ASCII')
      if (row.length===255) throw new RangeError('Line too long')
      row+=String.fromCharCode(b)
    }
  }
  if (row) yield [row,false]
}

export class Document {
  constructor(arena,lo=base,clip=arena.high) {
    this.arena=arena
    this.mem=arena.mem
    this.lo=lo
    this.clip=clip
    this.env=environment()
    this.count=0
    this.first=lo+5
    this.top=this.first+2
    this.meta=lo+4
    if (this.top>this.limit) full()
    this.mem.set([0xd6,0,0,0,0,0,0],lo)
    this.reindex()
  }
  get used(){return this.top-this.lo}
  get limit(){return this.clip-scratch(this.count)}
  get final(){return !!(this.mem[this.lo]&8)}
  get last(){return this.count-(this.final || !this.count?0:1)}
  get flags(){return this.mem[this.lo]}
  get buffer(){return this.mem.subarray(this.lo,this.top)}
  get ix(){return this.limit+256}

  reindex() {
    const r=this.arena.call('INDEX',this.first,this.ix)
    assert.equal(r.bc,this.count)
    assert.equal(r.hl,this.top-2)
  }
  seek(i) {
    assert(i>=0 && i<=this.count)
    const r=this.arena.call('SEEK',0,0,i)
    assert(!r.carry)
    return r.hl
  }
  // Find the exception interval and the next delta in one scan.
  span(i,end=i+1) {
    let p=this.meta,row=-1,prev=-1,start
    const read=()=>{
      const b=this.mem[p++]
      if (b!==255) return b
      p+=2
      return this.mem.readUInt16LE(p-2)
    }
    for (;;) {
      const at=p,delta=read()
      if (!delta) return {start:start??at,end:at,prev}
      row+=delta
      if (row>=i) start??=at
      if (row>=end) return {start,end:p,prev,next:row}
      if (row<i) prev=row
      const size=read()
      if (row===i && end===i+1) {
        const tail=this.mem.subarray(p,p+size)
        const stop=p+size
        p=stop
        const following=read()
        return {start,end:following?p:stop,prev,next:following?row+following:undefined,tail}
      }
      p+=size
    }
  }

  line(i,at=this.seek(i)) {
    if (i===this.count) return ''
    const size=this.mem[at] || this.mem.readUInt16BE(at+1)+2
    const {tail}=this.span(i)
    return unpack(this.mem.subarray(at,at+size),true,
      {names:this.env.names,flags:this.flags&~8,profile:this.mem[this.lo+1],tail:tail??[]}).source
  }

  // A staged Open writes only above the current document. Never depend
  // on successfully reading a file twice. On failure rebuild the old index.
  open(chunks) {
    const lo=this.top
    try {
      const incoming=new Document(this.arena,lo,this.clip)
      for (const [text,final] of ascii(chunks))
        incoming.change(incoming.count,0,[text],final,{loading:true})
      this.mem.copyWithin(base,lo,incoming.top)
      const offset=lo-base
      Object.assign(this,incoming)
      this.lo=base
      for (const key of ['top','meta','first']) this[key]-=offset
    } finally { this.reindex() }
  }

  // Stream the pending edit too, even if it cannot yet fit as tokens.
  *save(active,edit) {
    for (let i=0;i<this.count;i++) {
      const line=i===active?edit:this.line(i)
      yield Buffer.from(line+(i+1<this.count || this.final?'\r\n':''),'ascii')
    }
    if (active===this.count && edit) yield Buffer.from(edit,'ascii')
    yield Buffer.from([26])
  }

  // Reuse the line and index bytes as the linker's 256-word table.
  link() {
    const r=this.arena.call('LINK',this.first,this.limit)
    this.reindex()
    if (!r.a) return {cycles:r.cycles}
    let i=0
    while(i<this.count && this.seek(i)!==r.hl) i++
    assert(i<this.count)
    return {error:['','unfinished','duplicate','undefined'][r.a],row:i}
  }

  // Replace a consecutive interval. Retain the document's display
  // conventions and stable name slots. Count every region before any
  // move, then shrink before growing. A change of default type can
  // affect later rows. Rebind those rows before publishing the edit.
  change(i,remove,lines,final=this.final,options={}) {
    const {loading=false,draft=false,clip=this.clip,publish}=options
    assert(i>=0 && i+remove<=this.count)
    // Arrays contain at most the split pair in the editor. Clipboard
    // input is a repeatable view over the reserved high bytes.
    if (!final && i+remove===this.count && Array.isArray(lines) && lines.at(-1)==='') {
      lines=lines.slice(0,-1)
      final=true
    }
    let typed=this.typed
    for (const text of lines) {
      if (text.length>255) throw new RangeError('Line too long')
      if (!/^[\t -~]*$/.test(text)) throw new Error('Invalid ASCII')
      typed ||= /def/i.test(text)
    }
    const span=this.span(i,i+remove)
    const from=this.seek(i), to=this.seek(i+remove)
    const seed={...this.env}
    if (typed && !loading) {
      seed.defaults=Buffer.alloc(26)
      for (let r=0;r<i;r++) {
        const line=this.line(r)
        if (/def/i.test(line)) scan(line,seed)
      }
    }
    let mode=this.mode
    const encode=(text,env)=>{
      if (draft) return {bytes:packedRow({raw:text}),tail:[]}
      const row=scan(text,env)
      if (!row.raw) {
        env.profile??=row.profile
        if (mode===undefined && !row.tails[0].equals(row.tails[1]))
          mode=Number(row.tails[1].length<row.tails[0].length)
      }
      return {bytes:row.bytes,tail:row.tails[mode??0]}
    }
    // Count first. Replay large pastes from the same immutable clipboard
    // into each final gap. A single row only needs one scanner invocation.
    let added=0,size=0,meta=0,one
    const env={...seed}
    function* entries(context) {
      let prev=span.prev,j=0
      for (const text of lines) {
        const row=encode(text,context)
        const tail=row.tail.length?[...count(i+j-prev),...count(row.tail.length),...row.tail]:[]
        if (tail.length) prev=i+j
        yield {bytes:row.bytes,tail}
        j++
      }
      if (span.next!==undefined) yield {tail:count(span.next+j-remove-prev)}
    }
    for(const row of entries(env)) {
      if (row.bytes) {
        size+=row.bytes.length
        added++
        one=added===1?row:undefined
      }
      meta+=row.tail.length
    }
    function* chunks(key) {
      if (one && span.next===undefined) {yield one[key];return}
      for(const row of entries({...seed})) if (row[key]?.length) yield row[key]
    }
    const rebind=(context,write)=>{
      for (let r=i+remove;r<this.count;r++) {
        const text=this.line(r),row=encode(text,context)
        const a=this.seek(r),b=this.seek(r+1)
        if (b-a!==row.bytes.length) throw new Error('Binding changes record size')
        // A redundant explicit spelling can survive a slot change.
        // Accept it only if the resulting row still reads identically.
        const tail=this.span(r).tail??Buffer.alloc(0)
        if (!Buffer.from(row.tail).equals(tail)) {
          const restored=unpack(Buffer.from(row.bytes),true,{names:context.names,
            flags:0xd6+(mode??0),profile:context.profile,tail}).source
          if (restored!==text) throw new Error('Binding changes spelling')
        }
        if (write) this.mem.set(row.bytes,a)
      }
    }
    const after={...env}
    if (typed && !loading) rebind(env,false)
    const names=namesBytes(env)
    const n=this.count-remove+added
    const room=clip-scratch(n)
    const growth=size-(to-from)+meta-(span.end-span.start)+names.length-(this.meta-this.lo-2)
    if (this.top+growth>room) {
      if (!typed && added===1 && !loading && !draft)
        return this.change(i,remove,lines,final,{...options,draft:true})
      full()
    }
    if (typed && !loading) rebind(after,true)
    publish?.()
    const parts=[
      {a:this.lo+2,b:this.meta,data:[names],size:names.length},
      {a:span.start,b:span.end,data:chunks('tail'),size:meta},
      {a:from,b:to,data:chunks('bytes'),size}
    ]
    let shift=0
    for(const part of parts) part.delta=part.size-(part.b-part.a)
    for(const part of parts.toSorted((a,b)=>a.delta-b.delta)) {
      const {a,b,size,data,delta}=part
      this.top=this.arena.splice(a,b,size,this.top,Math.max(this.limit,room))
      let cursor=a
      for (const chunk of data) {this.mem.set(chunk,cursor);cursor+=chunk.length}
      assert.equal(cursor,a+size)
      for (const next of parts) if(next.a>=b && next!==part) {
        next.a+=delta
        next.b+=delta
      }
      shift+=delta
    }
    assert.equal(shift,growth)
    this.env=env
    this.typed=typed
    this.mode=mode
    this.mem[this.lo]=0xd6+(mode??0)+(final&&n?8:0)
    this.mem[this.lo+1]=env.profile??0
    this.meta=this.lo+2+names.length
    this.first+=parts[0].delta+parts[1].delta
    this.count=n
    this.reindex()
  }
}
