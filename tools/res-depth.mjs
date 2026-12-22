// Recursion in a running program. Every loop of calls in the interpreter,
// the maths functions and the core must pass a check of the stack, so that
// no row can use it up. A check is a call of nested or a jump to outMem on
// the stack pointer. This reads the source and builds nothing.
// node tools/res-depth.mjs [LABEL...]
// A LABEL has its checks ignored, to see that the test finds the loop.
import assert from 'node:assert/strict'
import {readFileSync as read,readdirSync} from 'node:fs'
import {parts} from './token-parts.mjs'
const ignored=process.argv.slice(2).map(n=>n.toUpperCase())
// The restarts of bzrst.asm. The last is a jump to the next statement.
const restart={'$08':'EXPR','$10':'NUMTOP','$18':'VARCELL','$20':'DROPSLOT','$28':'STMTEND'}
// These never return to their caller. An error and the end of a run start a
// new stack, and a statement ends with nothing left on it.
const leaves=['RTMSG','RT_EXIT','RUNLEAVE','STMTEND','NEXTLINE']
// These loops end by themselves. The right of an operator takes only
// tighter operators, and what follows a negative constant's mark is a
// constant.
const bounded=['ADVANCE calls EXPRP, EXLOOP, ADVANCE','PRNEGC calls PRIMARY, PRNEGC']
const blocks=[],byName=new Map()
let checks=0
function add(name){const b={name,edges:[]};blocks.push(b);byName.set(name,b);return b}
const expand=(folder,file)=>read(`src/token/${folder}/${file}`,'latin1').split('\n').flatMap(l=>{
  const m=l.match(/^%include "([^"]+)"/i),name=m?.[1].toLowerCase()
  if(!m)return [l]
  return readdirSync('src/token/'+folder).includes(name)?expand(folder,name):[]
})
for(const p of parts.filter(p=>['core','run','maths'].includes(p.name))){
  let block=add('('+p.name+')'),open=false,stack=false,runsOn=true
  for(let line of expand(p.folder,p.root)){
    line=line.replace(/"[^"]*"/g,'""').replace(/;.*/,'').toUpperCase()
    const label=line.match(/^(\w+):\s*(.*)/)
    if(label){
      const next=add(label[1])
      if(open&&runsOn)block.edges.push([label[1],false])
      block=next;open=runsOn=true;stack=false
      line='  '+label[2]
    }
    const op=line.trim();if(!op||/^\w+ +EQU\b|^ORG\b/.test(op))continue
    if(!open)continue
    // Past a check, the loops that go on from here are safe. So are those
    // that start with a new stack.
    if(/^ADD HL,SP$/.test(op))stack=true
    if((/^CALL (NESTED|OPENP)$/.test(op)||stack&&/^(JP N?C,OUTMEM|RET C)$/.test(op))&&!ignored.includes(block.name)||/^LD SP,/.test(op)){
      if(!/^LD SP,/.test(op))checks++
      open=false;continue
    }
    const rst=op.match(/^RST (\$\w+)/)
    if(rst){
      assert(restart[rst[1]],op)
      block.edges.push([restart[rst[1]],rst[1]!=='$28'])
    }else{
      // A name in a load or a table may be jumped to later.
      const call=/^CALL\b/.test(op)
      for(const n of op.replace(/^\w+/,'').match(/[A-Z_]\w*/g)??[])block.edges.push([n,call])
    }
    // Nothing runs on from a jump, from data or from the byte of an error.
    if(/^(JP|JR) [^,]+$|^RET$|^RST \$28|^HALT$|^CALL RTMSG$/.test(op))open=false
    runsOn=!/^D[BSW]\b/.test(op)||/\$CD/.test(op)
  }
}
for(const b of blocks)b.edges=b.edges.filter(([n])=>byName.has(n)&&!leaves.includes(n)).map(([n,c])=>[byName.get(n),c])
// Strongly connected blocks, by Tarjan's method.
let count=0;const path=[],loops=[]
function visit(b){
  b.at=b.low=++count;path.push(b);b.on=true
  for(const [t] of b.edges){
    if(!t.at){visit(t);b.low=Math.min(b.low,t.low)}
    else if(t.on)b.low=Math.min(b.low,t.at)
  }
  if(b.low===b.at){
    const group=new Set();let t
    do{t=path.pop();t.on=false;group.add(t)}while(t!==b)
    // The shortest way round for each call in it.
    for(const g of group)for(const [to,call] of g.edges)if(call&&group.has(to)){
      const from=new Map([[to,null]]),queue=[to]
      while(!from.has(g)){const x=queue.shift();for(const [y] of x.edges)if(group.has(y)&&!from.has(y)){from.set(y,x);queue.push(y)}}
      const way=[];for(let x=g;x;x=from.get(x))way.unshift(x.name)
      loops.push(g.name+' calls '+way.join(', '))
    }
  }
}
for(const b of blocks)if(!b.at)visit(b)
const faults=loops.filter(l=>!bounded.includes(l))
for(const l of faults)console.log(l)
console.log(blocks.length+' labels, '+checks+' checks')
for(const l of bounded)assert(loops.includes(l),l+' is no longer there')
assert.equal(faults.length,0,'a loop of calls has no check of the stack')
