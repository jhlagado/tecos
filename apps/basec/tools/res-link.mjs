// Assemble the parts of BASE.COM and join them.
// node res-link.mjs TAS TAS.COM, run where src/token has been copied.
// Each part is assembled alone at its own address. A name that a part
// uses and does not define is bound to the part that does. The build
// fails if a part names anything in a part it does not share memory with,
// apart from the names in tools/token-parts.mjs, or if a listed name is
// no longer used.
import {cpSync,mkdirSync,readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {resolve,join} from 'node:path'
import {parts,place,crossings,jumps,jumpsAt,words} from './token-parts.mjs'
const {assemble}=await import(resolve(process.argv[2],'tools/tas.mjs'))
const {symbols}=await import(resolve(process.argv[2],'tools/dbg-sym.mjs'))

// The jumps after a part's stamp and its words, one for each name in
// token-parts.mjs in that order. The interpreter has no use for the last.
function jumpTable(p,text){
  const lines=text.split('\n'),first=lines.findIndex(l=>/^ +DS +4$/.test(l))+1+words.length
  const want=p.name==='run'?jumps.slice(0,-1):jumps,table=[]
  for(let i=first;/^  jp /.test(lines[i]);i++)table.push(lines[i].match(/^  jp (\w+) *; (\w+)$/)??[])
  assert.deepEqual(table.map(m=>m[2]),want,p.name+' table of jumps')
  return table.map(m=>m[1])
}
const code=text=>text.replace(/"[^"\n]*"/g,'""').replace(/'.'/g,"0").replace(/;.*/g,'')
for(const p of parts){
  p.at='part-'+p.name
  mkdirSync(p.at)
  cpSync(p.folder,p.at,{recursive:true})
  for(const f of ['layout.inc','default.inc','runwork.inc'])cpSync(f,join(p.at,f))
  const read=name=>readFileSync(join(p.at,name.toLowerCase()),'latin1')
  const expand=t=>t.replace(/^%include "([^"]+)"/gim,(_,n)=>n==='BIND.INC'?'':expand(read(n)))
  const text=code(expand(read(p.root)))
  p.labels=new Set(Array.from(text.matchAll(/^(\w+):/gm),m=>m[1].toUpperCase()))
  p.local=new Set([...p.labels,...Array.from(text.matchAll(/^(\w+) +EQU\b/gim),m=>m[1].toUpperCase())])
  if(p.name==='run'||p.name==='edit')p.table=jumpTable(p,read(p.root))
  p.names=[...new Set(text.toUpperCase().match(/\b[A-Z_]\w*/g))].filter(n=>!p.local.has(n))
}
// A label of a part would hide a word or a jump of the same name.
for(const p of parts)for(const n of [...words,...jumps])assert(!p.local.has(n.toUpperCase()),p.name+' has its own '+n)
// Bind each name to its owner and check that the two may meet.
const faults=[],used=new Set()
for(const p of parts){
  p.imports=[]
  for(const name of p.names){
    const listed=crossings.includes(p.name+' '+name)
    const owners=parts.filter(q=>q!==p&&(q.labels.has(name)||listed&&q.local.has(name)))
    if(!owners.length)continue
    const near=owners.filter(q=>p.sees.includes(q.name))
    if(near.length===1){p.imports.push([name,near[0]]);continue}
    const line=p.name+' '+name
    if(owners.length>1)faults.push(line+' is in '+owners.map(q=>q.name).join(' and '))
    else if(!crossings.includes(line))faults.push(line+' is in '+owners[0].name)
    used.add(line)
    p.imports.push([name,owners[0]])
  }
}
for(const c of crossings)if(!used.has(c))faults.push(c+' is listed and not used')
assert(!faults.length,'\n'+faults.join('\n'))

// Addresses settle once every size is known.
const equ=(name,value)=>name+' EQU '+value+'\n'
for(let pass=0;pass<8;pass++){
  let settled=true
  const origins=place(Object.fromEntries(parts.map(p=>[p.name,p.bytes?.length??0])))
  for(const p of parts){
    const bind=Object.entries(origins).filter(([k])=>!p.local.has(k.toUpperCase())).map(([k,v])=>equ(k,v)).join('')+
      p.imports.map(([n,q])=>equ(n,q.s?.[n]??0x4000)).join('')
    if(bind===p.bind)continue
    settled=false
    p.bind=bind
    writeFileSync(join(p.at,'bind.inc'),bind)
    const a=await assemble({dir:resolve(p.at),root:p.root,out:p.com?'TEST.COM':'TEST.BIN',com:process.argv[3]})
    if(a.code){
      console.error(p.name+': '+a.console.split('\b').at(-1).trim())
      process.exit(1)
    }
    p.bytes=Buffer.from(a.bytes)
    p.s=Object.fromEntries(symbols(a.dbg))
  }
  if(settled){
    // The assembled table is that many jumps, three bytes each.
    for(const p of parts.filter(p=>p.table))p.table.forEach((to,i)=>{
      const at=jumpsAt+3*i,target=/^\d+$/.test(to)?Number(to):p.s[to.toUpperCase()]
      assert(p.bytes[at]===0xC3&&p.bytes.readUInt16LE(at+1)===target,p.name+' jump '+jumps[i])
    })
    // Then the words: the control block, the extension in it and the record.
    for(const p of parts.filter(p=>p.table)){
      const block=p.s.FILEFCB
      assert.deepEqual(words.map((_,i)=>p.bytes.readUInt16LE(4+2*i)),[block,block+9,p.s.RECORD],p.name+' words')
    }
    writeFileSync('out',JSON.stringify(parts.map(p=>({name:p.name,labels:[...p.labels],s:p.s,bytes:p.bytes.toString('base64')}))))
    writeFileSync('origins',JSON.stringify(origins))
    process.exit(0)
  }
}
throw Error('Unstable addresses')
