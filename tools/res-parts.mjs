// The build must refuse a call from one part of BASE.COM into another
// that is not on the list, and a listed name that nothing uses.
// node tools/res-parts.mjs TAS TAS.COM
import assert from 'node:assert/strict'
import {appendFileSync,cpSync,mkdtempSync,rmSync} from 'node:fs'
import {spawnSync} from 'node:child_process'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import {crossings} from './token-parts.mjs'

const [tas,com]=process.argv.slice(2).map(p=>resolve(p))
const planted=[
  ['edit/keys.asm','  call runProg\n',/edit RUNPROG is in run/],
  ['run/bzcall.asm','  ld hl,(Widow)\nWidow: DW pScan\n  jp pDraw\n',/run PDRAW is in edit/],
  ['core/shared.asm','  call expr\n',/core EXPR is in run/],
  ['run/bzfn.asm','  ld de,mfFrac\n  call mfRun\n',/run MFRUN is in maths/]
]
for(const [file,text,want] of planted){
  const dir=mkdtempSync(join(tmpdir(),'parts-'))
  try{
    cpSync('src/token',dir,{recursive:true,dereference:true})
    appendFileSync(join(dir,file),'\n'+text)
    const r=spawnSync(process.execPath,[resolve('tools/res-link.mjs'),tas,com],{cwd:dir,encoding:'utf8'})
    assert.notEqual(r.status,0,file+' was accepted')
    assert.match(r.stderr,want)
  }finally{rmSync(dir,{recursive:true,force:true})}
}
console.log('Planted references refused '+planted.length+', '+crossings.length+' on the list')
