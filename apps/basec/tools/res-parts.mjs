// The build must refuse a call from one part of BASE.COM into another
// that is not on the list, a listed name that nothing uses, a table of
// jumps out of order, a wrong word before it, a label that hides one and an interpreter too long for its extent.
// node tools/res-parts.mjs TAS TAS.COM
import assert from 'node:assert/strict'
import {cpSync,mkdtempSync,readFileSync,rmSync,writeFileSync} from 'node:fs'
import {spawnSync} from 'node:child_process'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import {crossings,file as places} from './token-parts.mjs'

const [tas,com]=process.argv.slice(2).map(p=>resolve(p))
const planted=[
  ['edit/keys.asm','  call runProg\n',/edit RUNPROG is in run/],
  ['run/bzcall.asm','  jp pDraw\n',/run PDRAW is in edit/],
  ['run/bzcall.asm','Widow: DW pRun\n',/run PRUN is in edit/],
  ['core/shared.asm','  call expr\n',/core EXPR is in run/],
  ['run/part.asm',[/(  jp runCall.*\n)(  jp getMore.*\n)/,'$2$1'],/run table of jumps/],
  ['run/part.asm',[/  jp brStop.*\n/,''],/run table of jumps/],
  ['edit/part.asm',[/  jp edNoRun.*\n/,''],/edit table of jumps/],
  ['run/part.asm',[/(DW +)Record\n/,'$1FileFCB\n'],/run words/],
  ['core/records.asm','FcbAt:\n  ret\n',/core has its own FcbAt/]
]
for(const [file,text,want] of planted){
  const dir=mkdtempSync(join(tmpdir(),'parts-'))
  try{
    cpSync('src/token',dir,{recursive:true,dereference:true})
    const path=join(dir,file),old=readFileSync(path,'latin1')
    const now=typeof text==='string'?old+'\n'+text:old.replace(...text)
    assert.notEqual(now,old)
    writeFileSync(path,now,'latin1')
    const r=spawnSync(process.execPath,[resolve('tools/res-link.mjs'),tas,com],{cwd:dir,encoding:'utf8'})
    assert.notEqual(r.status,0,file+' was accepted')
    assert.match(r.stderr,want)
  }finally{rmSync(dir,{recursive:true,force:true})}
}
const size={core:1300,run:13300,edit:8600,boot:250}
places(size)
assert.throws(()=>places({...size,run:15100}),/first extent/)
console.log('Planted faults refused '+planted.length+', '+crossings.length+' on the list')
