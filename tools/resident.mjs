// Assemble BASE.COM, the token program, from src/token.
import {execFileSync} from 'node:child_process'
import {cpSync,mkdtempSync,readFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import assert from 'node:assert/strict'

export function resident() {
  const dir=mkdtempSync(join(tmpdir(),'token-'))
  try {
    cpSync('src/token',dir,{recursive:true,dereference:true})
    execFileSync(process.execPath,[resolve('tools/res-link.mjs'),resolve(process.argv[3]),resolve(process.argv[4])],{cwd:dir,stdio:'inherit'})
    const parts=JSON.parse(readFileSync(join(dir,'out'))),origins=JSON.parse(readFileSync(join(dir,'origins')))
    const bytes=Buffer.concat(parts.map(p=>Buffer.from(p.bytes,'base64')))
    // A label in two parts takes the first part's address.
    const s={}
    for(const p of parts)for(const [k,v] of Object.entries(p.s))s[k]??=v
    for(const [k,v] of Object.entries(origins))s[k.toUpperCase()]=v
    const sizes=Object.fromEntries(parts.map(p=>[p.name,Buffer.from(p.bytes,'base64').length]))
    // The cold start must not reach the command tail it has saved.
    assert(s.FILEEND<=s.BCARGS&&s.BCARGS+128<=s.PKSTATE)
    assert(s.PKCANON+768<=s.PKTOP&&s.PKLENS===s.PKTOP+2)
    assert(s.PKLENS+47<=s.BZSTKTOP-512)
    assert.equal(bytes.length,s.FILEEND-256)
    return {s,bytes,sizes}
  } finally {rmSync(dir,{recursive:true,force:true})}
}
