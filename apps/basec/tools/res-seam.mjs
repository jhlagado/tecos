// Play examples/SEAM.BAS and test/seam-classic.bas, the same game without
// ON CHANGE, with the same keys. Every pass must show the same picture, save
// for the message: ON CHANGE does not see the same message sent again.
// node tools/res-seam.mjs TECOS [PASSES]
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at} from './res-boot.mjs'
const base=read('build/packed.com'),s=JSON.parse(read('build/packed.json')),on=at('build/packed.com','build/packed.json')
const passes=Number(process.argv[3]??900)
const NAMES=6144,MESSAGE=NAMES+23*32,SPRITES=6912,SPACE=13,Q=52
const WALL=136,ROCK=144,GEM=152,AIR=160,SHUT=176,OPEN=184,BAR=200,LIT=216,DOOR=670
const all=Array.from({length:2000},(_,i)=>i)

function open(file){
  // The mine is the same each time without RANDOM.
  const text=read(file,'latin1').replace('400 RANDOM\n','400 REM\n').replaceAll('\n','\r\n')
  const {m}=boot({'BASE.COM':base,'TEST.BAS':Buffer.from(text+'\x1a','latin1')})
  const word=p=>m.read(p)+256*m.read(p+1)
  m.type('BASE TEST\r')
  m.runUntil(()=>on(m,'EDKEY'),900e6,'open')
  const size=word(s.TEXTEND)-word(s.WIN)
  m.enqueueInput('\x12','matrix')
  let row=-1,held=null
  // Run to the start of one of the lines, or to the end of the program: 0.
  const line=want=>{
    let hit
    m.runUntil(()=>{
      if(m.pending?.length)m.pumpInput()
      if(on(m,'GOEDIT')){hit=0;return true}
      if(!on(m,'RUNSTMT'))return false
      const no=word(s.RT_CTX)
      if(no===row)return false
      row=no
      if(!want.includes(no))return false
      hit=no
      return true
    },4000e6,'line '+want)
    return hit
  }
  // The emulator takes key changes in some time later. Give it them now, so
  // that both programs see a key on the same pass.
  const set=(key,down)=>{
    m.tec1g.applyMatrixKey(key>>3,key&7,down)
    const {input}=m.tec1g.state
    input.matrixKeyStates.set(input.matrixPendingKeyStates)
    input.matrixPendingDirty=false
  }
  const hold=key=>{
    if(key===held)return
    if(held!==null)set(held,false)
    held=key
    if(held!==null)set(held,true)
  }
  return {m,size,line,hold,vram:()=>m.tec1g.state.display.tms9918.stateSnapshot().vram}
}

// The key for a pass, from the picture: away from a lit stick, else to air
// when it is low, a gem, or the door once it is open. Space if it is stuck.
function player(v){
  const cell=k=>v[NAMES+k],spot=i=>v[SPRITES+4*i]>=192?-1:((v[SPRITES+4*i]+1)>>3)*32+(v[SPRITES+4*i+1]>>3)
  const me=spot(0),foes=[1,2,3,4].map(spot).filter(k=>k>0)
  const by=(a,b)=>Math.abs((a&31)-(b&31))<=1&&Math.abs((a>>5)-(b>>5))<=1
  let bomb=-1
  for(let k=64;k<704;k++)if(cell(k)===LIT)bomb=k
  const way=(goal,careful)=>{
    const from=new Map([[me,null]])
    for(const k of from.keys()){
      if(k!==me&&goal(k)){
        let c=k
        while(from.get(c)!==me)c=from.get(c)
        return {1:6,'-1':5,32:4,'-32':3}[c-me]
      }
      for(const n of [k+1,k-1,k+32,k-32]){
        if(from.has(n)||[WALL,ROCK,SHUT,LIT].includes(cell(n)))continue
        if(careful&&(foes.some(f=>by(f,n))||bomb>=0&&by(bomb,n)&&!by(bomb,me)))continue
        from.set(n,k)
      }
    }
  }
  if(bomb>=0&&by(bomb,me))return way(k=>!by(bomb,k))??5
  const goal=k=>cell(DOOR)===OPEN?k===DOOR:cell(k)===GEM
  return (cell(752-32-8)!==BAR&&way(k=>cell(k)===AIR,true))||way(goal,true)||way(goal)||SPACE
}

// Play FILE for COUNT passes with the keys of KEY, a function of the picture
// and the pass, then to the end if it is to END.
function play(file,count,key,end){
  const g=open(file),shown=[],keys=[],from={}
  assert.equal(g.line([390]),390,'the title')
  g.hold(SPACE)
  assert.equal(g.line([500]),500,'the start')
  g.hold(null)
  g.line([695])
  let over=false
  const start=g.m.cycles
  for(let i=0;i<count&&!over;i++){
    const v=Buffer.from(g.vram())
    shown.push(v)
    g.hold(keys[i]=key(v,i))
    g.line([980,1800])
    over=g.line([695,1800])===1800
  }
  const out={size:g.size,shown,keys,time:Math.round((g.m.cycles-start)/shown.length)}
  if(!end)return out
  while(!over){g.hold(null);over=g.line([695,1800])===1800}
  shown.push(Buffer.from(g.vram()))
  g.hold(SPACE)
  assert.equal(g.line([500]),500,'another game')
  g.hold(null)
  g.line([695])
  shown.push(Buffer.from(g.vram()))
  g.hold(Q)
  assert.equal(g.line([990]),990,'Q')
  assert.equal(g.line([]),0,'the end')
  assert.equal(g.m.read(s.ERRCODE),s.RANOFF,'ended by END')
  return out
}
const text=(v,r,c,n)=>v.toString('latin1',NAMES+32*r+c,NAMES+32*r+c+n)
const same=(a,b,what)=>{
  assert.equal(a.shown.length,b.shown.length,what+' passes')
  a.shown.forEach((v,i)=>{
    const w=b.shown[i]
    for(let k=0;k<v.length;k++)if(v[k]!==w[k]&&(k<MESSAGE||k>=MESSAGE+32))
      assert.fail(`${what}: pass ${i}, VRAM ${k} is ${v[k]} and ${w[k]}`)
  })
}
const files=['examples/SEAM.BAS','test/seam-classic.bas']
{
  const a=play(files[0],passes,player),b=play(files[1],passes,(_,i)=>a.keys[i])
  same(a,b,'played')
  const last=a.shown.at(-1)
  assert(passes<900||Number(text(last,0,30,2))>1&&Number(text(last,0,6,5))>100,'the player got through a level')
  for(const [what,r] of [['ON CHANGE',a],['classic',b]])console.log(what,r.size,'bytes packed,',r.time,'T-states a pass')
  console.log('played',passes,'passes to level',text(last,0,30,2).trim()+', score',text(last,0,6,5))
}
{
  const [a,b]=files.map(f=>play(f,20,()=>null,true))
  same(a,b,'left alone')
  assert.match(text(a.shown.at(-2),23,0,32),/GAME OVER\. SPACE PLAYS AGAIN/)
  assert.equal(text(a.shown.at(-1),0,6,5),'00000')
  console.log('Game over, another game and Q passed')
}
