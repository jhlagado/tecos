// Share the reviewed physical-order build with both experiments.
import assert from 'node:assert/strict'
import {cpSync,mkdtempSync,readFileSync,writeFileSync,rmSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {join,resolve} from 'node:path'
import {execFileSync} from 'node:child_process'

export function orderCompiler(patch) {
  // Apply after receipt verification, just like the channel extension.
  patch('tools/compiler.mjs','    let text = shortCalls(checked(compilerSource(name), hash))',String.raw`    let text = shortCalls(checked(compilerSource(name), hash))
    if (name === 'lines.asm') {
      text = text.replace(/  jr c,lMissing[^\n]*\n/, '')
      assert(!text.includes('jr c,lMissing'))
    }
    if (name === 'scan.asm') {
      text = text.replace(/  ld a,\(LINSEEN\)[^]*?firstLin:/,
        '  ld a,(PASS)\n  cp 1\n  jr nz,firstLin\n  ld de,(NUMBER)\n  call lLookup\n  jp nc,orderErr\nfirstLin:')
      assert(text.includes('jp nc,orderErr'))
    }
    if (name === 'data.asm') {
      text = text.replace(/OrdMsg:[^]*?13,10,"\$"/,'OrdMsg:   DB    "Duplicate line",13,10,"$"')
    }`)
}

// The compiler, and the library it was built with.
let file
export let library
export function compiler() {
  if(file) return file
  const dir=mkdtempSync(join(tmpdir(),'packed-compiler-'))
  try {
    for(const folder of ['src','tools','dist','test']) cpSync(folder,join(dir,folder),{recursive:true})
    orderCompiler((name,from,to)=>{
      const path=join(dir,name)
      const text=readFileSync(path,'utf8')
      assert(text.includes(from))
      writeFileSync(path,text.replace(from,()=>to))
    })
    execFileSync(process.execPath,['tools/compiler.mjs',...process.argv.slice(3,5).map(p=>resolve(p))],{cwd:dir})
    file=readFileSync(join(dir,'build/BASEC.COM'))
    library=readFileSync(join(dir,'build/BASEC.RTL'))
    return file
  } finally {rmSync(dir,{recursive:true,force:true})}
}
