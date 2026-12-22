// The document in memory as BASE.COM keeps it. The program ends at the top
// of memory, the names lie under it and all that is free lies below them,
// down to the clipboard at FOOT.
// Put the image of BASE.COM in memory M with the editor at its address, as
// the cold start leaves it. A build without parts stays as it is.
export function place(s,m,com){
  m.set(com,256)
  if(!s.EDITMEM)return
  m.set(com.subarray(s.EDITMEM-256,s.EDITMEM-256+s.EDITWORK-s.EDITORG),s.EDITORG)
  m.fill(0,s.EDITWORK,256+com.length)
}
export function doc(s,m){
  const load=com=>place(s,m,com)
  const word=p=>m.readUInt16LE(p),put=(p,v)=>m.writeUInt16LE(v,p)
  const size=at=>m[at]||2+m[at+1]*256+m[at+2]
  return {
    load,
    // No rows and no clipboard under CEILING. pkInit clears the names.
    empty(ceiling=0xb600){
      put(ceiling-2,0)
      put(s.TEXTEND,ceiling-2);put(s.WIN,ceiling-2);put(s.MEMTOP,ceiling-2)
      put(s.CLIP,s.FOOT)
      if(s.BASE)put(s.BASE,s.FOOT)
    },
    // Add RECORD as the last row. Everything before it moves down.
    append(record){
      const from=word(s.MEMTOP),end=word(s.TEXTEND),n=record.length
      if(from-n<word(s.CLIP))throw Error('no room')
      const copy=Buffer.from(record)
      m.copyWithin(from-n,from,end)
      copy.copy(m,end-n)
      put(s.MEMTOP,from-n);put(s.WIN,word(s.WIN)-n)
    },
    rows(){
      const all=[]
      for(let at=word(s.WIN);at<word(s.TEXTEND);at+=size(at))all.push(at)
      return all
    },
    next:at=>at+size(at),
    free:()=>word(s.MEMTOP)-word(s.CLIP),
    // Leave GAP bytes below the names by raising the foot of the gap.
    squeeze(gap){put(s.CLIP,word(s.MEMTOP)-gap)}
  }
}
