// Assemble BASE.COM, the token program, from src/token.
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {cpSync,mkdtempSync,readFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import assert from 'node:assert/strict'
import {file} from './token-parts.mjs'

export function resident() {
  const dir=mkdtempSync(join(tmpdir(),'token-'))
  try {
    cpSync('src/token',dir,{recursive:true,dereference:true})
    execFileSync(process.execPath,[resolve('tools/res-link.mjs'),resolve(process.argv[3]),resolve(process.argv[4])],{cwd:dir,stdio:'inherit'})
    const parts=JSON.parse(readFileSync(join(dir,'out'))),origins=JSON.parse(readFileSync(join(dir,'origins')))
    for(const p of parts)p.bytes=Buffer.from(p.bytes,'base64')
    const sizes=Object.fromEntries(parts.map(p=>[p.name,p.bytes.length])),at=file(sizes)
    const bytes=Buffer.alloc(at.boot+sizes.boot)
    for(const p of parts)p.bytes.copy(bytes,at[p.name])
    // The labels of every part. A label in two parts would give the tests
    // the wrong address. $FILE has the place in the file, plus 256, of each label that
    // does not run where CP/M loads it.
    const s={},$FILE={}
    const org={core:256,run:origins.RunOrg,maths:origins.MathsOrg,edit:origins.EditOrg,boot:origins.EditWork}
    for(const p of parts)for(const k of p.labels){
      const other=parts.find(q=>q!==p&&q.labels.includes(k))
      assert(!other,'the label '+k+' is in '+p.name+' and '+other?.name)
    }
    for(const p of parts)for(const [k,v] of Object.entries(p.s)){
      if(k in s)continue
      s[k]=v
      if(p.name!=='core'&&p.labels.includes(k))$FILE[k]=256+at[p.name]+v-org[p.name]
    }
    for(const [k,v] of Object.entries(origins))s[k.toUpperCase()]=v
    // Each part starts with the same stamp of the whole file.
    const places=[s.STAMP-256,at.run,at.maths,at.edit]
    for(const p of places)assert(bytes.subarray(p,p+4).every(b=>!b))
    const stamp=createHash('sha256').update(bytes).digest().subarray(0,4)
    for(const p of places)stamp.copy(bytes,p)
    // The cold start must not reach the row state or the saved command tail.
    assert(s.FILEEND<=s.PKSTATE&&s.BCARGS+128<=s.EDSTKTOP)
    assert(s.PKCANON+704<=s.PKTOP&&s.PKLENS===s.PKTOP+2&&s.PKLENS+47<=s.EDVARS)
    assert(s.EDVARS+s.EDSIZE<=s.DECBUF&&s.DECBUF+9<=s.EDSTKTOP-512)
    assert.equal(s.BZSTKTOP,s.RUNFOOT)
    // The loader's stack lies above whole records of either part.
    assert(s.EDITORG+128*s.EDITCNT<=s.RUNFOOT-128&&s.RUNORG+128*s.RUNCNT<=s.RUNFOOT-128)
    assert.equal(bytes.length,at.edit+s.FILEEND-s.EDITORG)
    return {s:{...s,$FILE},bytes,sizes}
  } finally {rmSync(dir,{recursive:true,force:true})}
}
