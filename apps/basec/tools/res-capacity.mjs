// Same DATA extensions and graphics checkpoints as test/base.mjs.
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at} from './res-boot.mjs'

const report={}
function probe(name,packed,count){
  const s=JSON.parse(read(packed?'build/packed.json':'build/symbols.json'))
  const source=read('examples/'+name+'.BAS','ascii').trimEnd().replace(/\r\n?/g,'\n')
  const data=Array.from({length:count},(_,i)=>(1000+i)+' DATA '+'1,'.repeat(42)+'1')
  const text=[source,...data].join('\n')+'\n'
  const {m}=boot({'BASE.COM':read(packed?'build/packed.com':'build/BASE.COM'),
    'TRY.BAS':Buffer.from(text.replaceAll('\n','\r\n')+'\x1a')})
  const on=packed?at('build/packed.com','build/packed.json'):(m,n)=>m.pc===s[n]
  const word=p=>m.read(p)+256*m.read(p+1)
  const result={count,bytes:text.length}
  const from=m.output.length
  m.type('BASE TRY\r')
  m.runUntil(()=>on(m,'EDKEY'),250e6,'open')
  if(/Out of memory|FILE I\/O/i.test(m.text(from)))return {...result,failed:'open'}
  const target=name==='LIFE'?360:640
  m.enqueueInput('\x12','matrix')
  const start=m.cycles
  let hits=0
  while(m.cycles-start<300e6){
    if(m.pending?.length)m.pumpInput()
    m.step()
    if(on(m,'RUNSTMT')&&word(s.RT_CTX)===target){
      assert(m.read(m.sym('VCLAIM'))&16)
      if(++hits===3)return {...result,free:word(s.RT_CTX+12)-word(s.RT_CTX+10)}
    }
    if(on(m,'EDPAUSE')||on(m,'EDKEY')&&!m.pending?.length&&/OUT OF MEMORY/i.test(m.text(from))){
      assert.match(m.text(from),/OUT OF MEMORY/i)
      return {...result,failed:'run'}
    }
  }
  throw Error(name+' '+count+' '+m.text(from).slice(-100))
}
for(const [name,limit] of [['BOUNCE',146],['LIFE',129]]){
  report[name]=[false,true].map(packed=>{
    let lo=0,hi=400
    const tests=new Map()
    const check=n=>{
      if(!tests.has(n)){
        const result=probe(name,packed,n)
        console.error(name,packed,result)
        tests.set(n,result)
      }
      return tests.get(n)
    }
    if(!packed){lo=limit;hi=limit+1}
    while(hi-lo>1){
      const mid=(lo+hi)>>1
      if(check(mid).failed)hi=mid
      else lo=mid
    }
    assert(!check(lo).failed&&check(hi).failed)
    return {last:check(lo),next:check(hi)}
  })
}
console.log(JSON.stringify(report,null,2))
