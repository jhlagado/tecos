// Assemble BASE.COM, the token program, from src/token.
import {execFileSync} from 'node:child_process'
import {createHash} from 'node:crypto'
import {cpSync,mkdtempSync,readdirSync,readFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import assert from 'node:assert/strict'
import {file,twice} from './token-parts.mjs'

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
    // the wrong address, so those of the file code take the name of the part,
    // as EDIT.IOFILE and RUN.IOFILE. $FILE has the place in the file, plus 256, of each label that
    // does not run where CP/M loads it.
    const s={},$FILE={}
    const org={core:256,run:origins.RunOrg,maths:origins.MathsOrg,edit:origins.EditOrg,boot:origins.EditWork}
    const both=new Set(twice.map(k=>k.toUpperCase()))
    for(const f of readdirSync(join(dir,'files')))
      for(const [,k] of readFileSync(join(dir,'files',f),'latin1').matchAll(/^(\w+):/gm))both.add(k.toUpperCase())
    for(const p of parts)for(const k of p.labels){
      if(both.has(k)){assert(p.name==='run'||p.name==='edit',k+' is in '+p.name);continue}
      const other=parts.find(q=>q!==p&&q.labels.includes(k))
      assert(!other,'the label '+k+' is in '+p.name+' and '+other?.name)
    }
    for(const p of parts)for(const [name,v] of Object.entries(p.s)){
      if(both.has(name)&&!p.labels.includes(name))continue
      const k=both.has(name)?p.name.toUpperCase()+'.'+name:name
      if(k in s)continue
      s[k]=v
      if(p.name!=='core'&&p.labels.includes(name))$FILE[k]=256+at[p.name]+v-org[p.name]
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
    assert(s.RT_CTX===s.RUNVARS&&s.CLROFF+1===s.RUNIDLE&&s.VSTKEND===s.DWORK&&s.DWORK+73===s.WORK-36,'the work area')
    // The card fills whole records. Those of the interpreter end before the
    // variables that the editor has set, and the loader's stack is in the core.
    assert(s.RUNORG+128*s.RUNCNT<=s.RUNVARS&&s.FOOT<=s.RUNVARS&&s.LDSTACK<=s.RUNORG)
    // The cold start moves the parts in turn. No move may write over what a
    // later one reads, and all must fit below Tecos.
    assert(s.RUNMEM+s.RUNLEN<=s.KEEPAT&&s.EDITMEM+s.EDITLEN<=s.KEEPTOP&&s.MATHMEM+s.MATHLEN<=s.KEEPAT&&s.KEEPTOP+s.EDITLEN<=0xb600)
    // The largest cells fit in what the editor leaves of the interpreter's
    // place, so a program that keeps the editor in memory always starts.
    assert(s.RESTLEN>=4*255+3*255+2)
    assert(s.KEEPTOP>>8!==s.FOOT>>8)
    assert.equal(bytes.length,at.edit+s.FILEEND-s.EDITORG)
    return {s:{...s,$FILE},bytes,sizes}
  } finally {rmSync(dir,{recursive:true,force:true})}
}
