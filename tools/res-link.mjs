// TAS has a finite symbol pool. Assemble both halves at their final
// addresses, exporting only referenced symbols across the boundary.
import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'
import {resolve} from 'node:path'
const {assemble}=await import(resolve(process.argv[2],'tools/tas.mjs'))
const {symbols}=await import(resolve(process.argv[2],'tools/dbg-sym.mjs'))
const dir=process.cwd()
const read=name=>readFileSync(resolve(dir,name),'latin1')
const put=(name,data)=>writeFileSync(resolve(dir,name),data)
async function build(root) {
  const a=await assemble({dir,root,out:root==='base.asm'?'TEST.COM':'TEST.BIN',com:process.argv[3]})
  if(a.code) {const msg=a.console.split('\b').at(-1); throw Error(msg.trim()+' '+read(root).split('\n')[Number(msg.split(':')[1])-1])}
  return {bytes:Buffer.from(a.bytes),s:Object.fromEntries(symbols(a.dbg))}
}
function refs(text){
  return new Set(text.replace(/;.*/g,'').toUpperCase().match(/\b[A-Z]\w*/g))
}
const ext=['codec','spell','resolve','screen','edit','storage','actions','keys'].map(n=>read(n+'.asm')).join('\n')
const extern=refs(ext)
const defs=Array.from(ext.matchAll(/^(\w+):/gm),m=>m[1].toUpperCase())
const local=new Set(Array.from(ext.matchAll(/^(\w+)(?::| +EQU\b)/gm),m=>m[1].toUpperCase()))
const base=read('base.asm')
const expand=t=>t.replace(/%include "([^"]+)"/gi,(_,n)=>expand(read(n.toLowerCase())))
const imports=refs(expand(base.replace('%include "BIND.INC"','')))
function equ(names,s) {
  return names.map(k=>k+' EQU '+(s[k]??256)).join('\n')+'\n'
}
const exports=defs.filter(k=>imports.has(k)&&k.startsWith('P'))
let size=0, addresses={}
for(let i=0;i<3;i++){
  put('bind.inc',equ(exports,addresses)+'  DS '+size+'\n')
  const core=await build('base.asm')
  const names=Object.keys(core.s).filter(k=>extern.has(k)&&!local.has(k))
  put('addon.asm','  ORG '+core.s.PKORG+'\n'+equ(names,core.s)+ext)
  const add=await build('addon.asm')
  if(i && size===add.bytes.length && exports.every(k=>addresses[k]===add.s[k])) {
    assert.equal(core.s.IMAGEEND-core.s.PKORG,size)
    add.bytes.copy(core.bytes,core.s.PKORG-256)
    writeFileSync('out',core.bytes)
    writeFileSync('map',JSON.stringify({...add.s,...core.s}))
    process.exit(0)
  }
  size=add.bytes.length
  addresses=add.s
}
throw Error('Unstable editor addresses')
