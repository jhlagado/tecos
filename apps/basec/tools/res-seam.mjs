// Play examples/SEAM.BAS and test/seam-classic.bas, the same game without
// ON CHANGE, with the same keys. Every pass must show the same picture, save
// for the message: ON CHANGE does not see the same message sent again.
// Then the same again with SEAM.BAS compiled by build/BASEC.COM.
// node tools/res-seam.mjs TECOS [PASSES] [played|alone]
// played and alone are the two halves, which can run at once.
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at} from './res-boot.mjs'
const base=read('build/packed.com'),s=JSON.parse(read('build/packed.json')),on=at('build/packed.com','build/packed.json')
const passes=Number(process.argv[3]??900)
const NAMES=6144,MESSAGE=NAMES+23*32,SPRITES=6912,SPACE=13,Q=52
const WALL=136,ROCK=144,GEM=152,AIR=160,SHUT=176,OPEN=184,BAR=200,LIT=216,DOOR=670
const all=Array.from({length:2000},(_,i)=>i)

function keyboard(m){
  let held=null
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
  return {hold,vram:()=>m.tec1g.state.display.tms9918.stateSnapshot().vram}
}

// SEAM as a compiled program, with the same functions as open gives.
function openNative(text){
  const {m,disk}=boot({'BASEC.COM':read('build/BASEC.COM'),'BASEC.RTL':read('build/BASEC.RTL'),'TEST.BAS':Buffer.from(text+'\x1a','latin1')})
  const word=p=>m.read(p)+256*m.read(p+1)
  assert.match(m.command('BASEC TEST',{maxCycles:6000e6}),/COM written/)
  m.enqueueInput('TEST\r','matrix')
  m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return m.pc===0x103&&m.read(0x103)===0x21},900e6,'the program')
  // Each line starts with LD HL,line and RST 1, whose routine starts with
  // LD (context),HL.
  assert.equal(m.read(0x106),0xcf)
  assert.equal(m.read(word(9)),0x22)
  const context=word(word(9)+1)
  // A line that is only a REM has no code. The next line stands for it.
  const real={510:500,982:980}
  const line=want=>{
    let hit
    // Off the line that the last call stopped at.
    if(m.read(m.pc)===0x22)m.step()
    m.runUntil(()=>{
      if(m.pending?.length)m.pumpInput()
      if(m.read(m.pc)===0x22&&word(m.pc+1)===context&&want.includes(hit=real[m.cpu.cpu.h*256+m.cpu.cpu.l]??m.cpu.cpu.h*256+m.cpu.cpu.l))return true
      if(m.ready()){hit=0;return true}
      return false
    },4000e6,'line '+want)
    return hit
  }
  return {m,size:disk.read('TEST.COM').length,line}
}
function open(file,native){
  // The mine is the same each time without RANDOM.
  const text=read(file,'latin1').replace('400 RANDOM\n','400 REM\n').replaceAll('\n','\r\n')
  if(native){
    const g=openNative(text)
    return {...g,...keyboard(g.m)}
  }
  const {m}=boot({'BASE.COM':base,'TEST.BAS':Buffer.from(text+'\x1a','latin1')})
  const word=p=>m.read(p)+256*m.read(p+1)
  m.type('BASE TEST\r')
  m.runUntil(()=>on(m,'EDKEY'),900e6,'open')
  const size=word(s.TEXTEND)-word(s.WIN)
  m.enqueueInput('\x12','matrix')
  let row=-1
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
  return {m,size,line,...keyboard(m)}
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
function play(file,count,key,end,native){
  const g=open(file,native),shown=[],keys=[],from={}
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
  if(!native)assert.equal(g.m.read(s.ERRCODE),s.RANOFF,'ended by END')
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
const half=process.argv[4]
const files=['examples/SEAM.BAS','test/seam-classic.bas']
if(half!=='alone'){
  const a=play(files[0],passes,player),b=play(files[1],passes,(_,i)=>a.keys[i])
  same(a,b,'played')
  const c=play(files[0],passes,(_,i)=>a.keys[i],false,true)
  same(a,c,'compiled')
  console.log('compiled',c.size,'bytes,',c.time,'T-states a pass')
  const last=a.shown.at(-1)
  assert(passes<900||Number(text(last,0,30,2))>1&&Number(text(last,0,6,5))>100,'the player got through a level')
  for(const [what,r] of [['ON CHANGE',a],['classic',b]])console.log(what,r.size,'bytes packed,',r.time,'T-states a pass')
  console.log('played',passes,'passes to level',text(last,0,30,2).trim()+', score',text(last,0,6,5))
}
if(half!=='played'){
  const [a,b]=files.map(f=>play(f,20,()=>null,true))
  same(a,b,'left alone')
  same(a,play(files[0],20,()=>null,true,true),'compiled and left alone')
  assert.match(text(a.shown.at(-2),23,0,32),/GAME OVER\. SPACE PLAYS AGAIN/)
  assert.equal(text(a.shown.at(-1),0,6,5),'00000')
  console.log('Game over, another game and Q passed')
}
