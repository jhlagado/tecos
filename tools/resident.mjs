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
    const bytes=readFileSync(join(dir,'out')),s=JSON.parse(readFileSync(join(dir,'map')))
    assert(s.FILEEND<=s.DRAFT)
    assert(s.PKCANON+768<=s.PKTOP&&s.PKLENS===s.PKTOP+2)
    assert(s.PKLENS+47<=s.BZSTKTOP-512)
    assert.equal(bytes.length,s.FILEEND-256)
    return {s,bytes}
  } finally {rmSync(dir,{recursive:true,force:true})}
}
