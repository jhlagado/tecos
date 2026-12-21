// Full-screen controller for the packed editor experiment. The cursor
// and anchor are physical coordinates. Only the active text is retained.
import { ascii, Document } from './token-document.mjs'
import { scan } from './token-row.mjs'
import { Arena } from './token-arena.mjs'

export class Editor {
  constructor(arena=new Arena()) {
    this.doc=new Document(arena)
    this.dirty=false
    this.arrive(0,0)
  }
  get text(){
    const d=this.doc
    return d.mem.toString('ascii',d.limit,d.limit+this.length)
  }
  set text(value){
    if (value.length>255) throw new RangeError('Line too long')
    const d=this.doc
    d.mem.write(value,d.limit,'ascii')
    this.length=value.length
    d.mem[d.limit+this.length]=13
  }
  arrive(row,col,anchor=null,goal=col) {
    this.row=row
    this.text=this.doc.line(row)
    this.col=Math.min(col,this.length)
    this.goal=goal
    this.anchor=anchor
    this.pending=false
  }
  flush() {
    if (!this.pending) return
    const d=this.doc, row=this.row, text=this.text
    const virtual=row===d.count
    if (!virtual || text) d.change(row,virtual?0:1,[text],virtual?false:d.final)
    this.text=d.line(row)
    this.goal=this.col=Math.min(this.col,this.length)
    this.pending=false
  }
  open(chunks,name) {
    const text=this.text
    try {this.doc.open(chunks)}
    catch(e) {this.text=text;throw e}
    this.name=name
    this.dirty=false
    this.arrive(0,0)
  }
  save(write,name=this.name) {
    // Save must also work when there is no room to commit the draft.
    const text=this.text
    const saved=this.pending ? scan(text,{...this.doc.env}).text??text : text
    write(name,this.doc.save(this.row,saved))
    if (saved!==text) {
      this.text=saved
      this.goal=this.col=Math.min(this.col,this.length)
    }
    this.name=name
    this.dirty=false
  }
  link() {
    this.flush()
    const result=this.doc.link()
    this.arrive(result.row??this.row,result.error?0:this.col)
    return result
  }
  range() {
    const a=this.anchor??this.row
    return [Math.min(a,this.row),Math.min(this.doc.count,Math.max(a,this.row)+1)]
  }
  travel(delta,select=false) {
    this.flush()
    const dest=Math.max(0,Math.min(this.doc.last,this.row+delta))
    const anchor=select?(this.anchor??this.row):null
    this.arrive(dest,this.goal,anchor,this.goal)
  }
  across(delta) {
    if (this.col+delta<0 && this.row) {
      this.travel(-1)
      this.col=this.length
    } else if (this.col+delta>this.length && this.row<this.doc.last) {
      this.travel(1)
      this.col=0
    } else this.col=Math.max(0,Math.min(this.length,this.col+delta))
    this.anchor=null
    this.goal=this.col
  }
  edge(right,ctrl=false) {
    if (ctrl && this.col===(right?this.length:0)) this.travel(right?this.doc.last:-this.doc.last)
    this.goal=this.col=right?this.length:0
    this.anchor=null
  }
  edit(text,at) {
    this.text=text
    this.pending=this.dirty=true
    this.col=this.goal=at
  }
  insert(ch) {
    if (!/^[\t -~]$/.test(ch)) throw new Error('Invalid key')
    if(this.anchor!==null) return this.remove(ch)
    this.edit(this.text.slice(0,this.col)+ch+this.text.slice(this.col),this.col+1)
  }
  split() {
    if (this.anchor!==null) return this.remove()
    const d=this.doc, i=this.row
    const left=this.text.slice(0,this.col),right=this.text.slice(this.col)
    const end=i===d.last && !right
    d.change(i,i<d.count?1:0,end?[left]:[left,right],end || (i<d.count && d.final))
    this.dirty=true
    this.arrive(i+1,0)
  }
  backspace() {
    if (this.anchor!==null) return this.remove()
    if (this.col) return this.edit(this.text.slice(0,this.col-1)+this.text.slice(this.col),this.col-1)
    if (!this.row) return
    const d=this.doc, i=this.row, left=d.line(i-1)
    const joined=left+this.text
    const trailing=i===d.count
    // Joining two trailing empty rows restores the preceding line ending.
    const empty=!joined && (trailing || (i===d.last && !d.final))
    d.change(i-1,trailing?1:2,empty?[]:[joined],empty?i>1:!trailing && d.final)
    this.dirty=true
    this.arrive(i-1,left.length)
  }
  remove(replacement='',options) {
    const d=this.doc,[start,end]=this.range()
    if (start===end && !replacement) {
      if (this.text) this.dirty=true
      options?.publish()
      d.reindex()
      this.arrive(start,0)
      return
    }
    d.change(start,end-start,replacement?[replacement]:[],
      replacement?end<=d.count && start<d.count && d.final:end===d.count || d.final,options)
    this.dirty=true
    this.arrive(start,replacement.length)
  }
  copy(cut=false) {
    const d=this.doc
    const [start,end]=this.range()
    const last=this.text?Math.max(end,this.row+1):end
    if (start===end && !this.text) return
    const at=i=>i===this.row?this.text:d.line(i)
    let length=0
    for(let i=start;i<last;i++) length+=at(i).length+1
    const clip=d.arena.high-length
    if (clip<d.top+(d.clip-d.limit)) throw new RangeError('Clipboard full')
    // The new clipboard may cover the old index. Walk forward from
    // the first selected record after both size checks have passed.
    const current=this.text, first=d.seek(start)
    const publish=()=>{
      let p=clip, addr=first
      for(let i=start;i<last;i++) {
        const line=i===this.row?current:d.line(i,addr)
        p+=d.mem.write(line+'\r',p,'ascii')
        addr=d.arena.call('ADVANCE',addr).hl
      }
      d.clip=clip
    }
    if (cut) this.remove('',{clip,publish})
    else {
      publish()
      d.reindex()
      this.text=current
    }
  }
  paste() {
    const d=this.doc
    if (d.clip===d.arena.high) return
    const i=this.row, pending=this.pending?this.text:undefined
    const emptyLast=pending==='' && i===d.last
    const lines={
      *[Symbol.iterator]() {
        for (const [text] of ascii([d.mem.subarray(d.clip,d.arena.high)])) yield text
        if (pending!==undefined && !emptyLast) yield pending
      }
    }
    d.change(i,Number(this.pending && i<d.count),lines,i===d.count?!pending:emptyLast || d.final)
    this.dirty=true
    this.arrive(i,0)
  }
  find(term,replacement) {
    if (!term || /[^\t -~]/.test(term)) throw new Error('Invalid search')
    this.flush()
    const d=this.doc
    for(let step=0;step<=d.count+1;step++){
      const i=(this.row+step)%(d.count+1)
      if (i===d.count) continue
      const text=d.line(i), at=text.indexOf(term,step?0:this.col)
      if (at<0) continue
      if (replacement!==undefined) {
        d.change(i,1,[text.slice(0,at)+replacement+text.slice(at+term.length)])
        this.dirty=true
      }
      this.arrive(i,at+(replacement??term).length)
      return true
    }
    return false
  }
  // Yield one clipped row at a time. The caller consumes the stream.
  *screen(width,height) {
    const top=Math.max(0,this.row-Math.floor((height-1)/2))
    const [lo,hi]=this.range(), step=Math.max(1,width>>1)
    for(let y=0;y<height-1 && top+y<=this.doc.last;y++) {
      const i=top+y,active=i===this.row
      const text=active?this.text:this.doc.line(i)
      const shift=active && this.col>=width?step*(1+Math.floor((this.col-width)/step)):0
      yield {y:y+2,row:i,text:text.slice(shift,shift+width).replaceAll('\t',' '),
        selected:this.anchor!==null && i>=lo && i<hi,x:active?this.col-shift+1:0}
    }
  }
}
