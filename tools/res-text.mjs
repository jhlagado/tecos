// CAVERND, the adventure with its descriptions in files, against CAVERNS.
// node tools/res-text.mjs TECOS OUT [play] [rooms] [compiled] [faults] [native]
// play compares the whole of both plays from one random seed, rooms times
// each description, compiled does the plays with BASEC, faults takes the
// file or the card away and native does so from the compiled program. Each part adds its figures to OUT/text.json.
import assert from 'node:assert/strict'
import {spawnSync} from 'node:child_process'
import {existsSync,readFileSync as read,writeFileSync as write} from 'node:fs'
import {boot,at,listing,watchKept} from './res-boot.mjs'
const [,,tecos,out,...only]=process.argv,part=n=>!only.length||only.includes(n)
const base=read('build/packed.com'),s=JSON.parse(read('build/packed.json')),on=at('build/packed.com','build/packed.json')
const path=out+'/text.json',names=['CAVERNS','CAVERND']
const save=(name,value)=>{
  const all=existsSync(path)?JSON.parse(read(path)):{}
  all[name]=value;write(path,JSON.stringify(all,null,2)+'\n');console.log(name+' passed '+JSON.stringify(value))
}
const crlf=t=>Buffer.from(t.replace(/\r?\n/g,'\r\n')+'\x1a','latin1')
const texts=Object.fromEntries([1,2,3].map(n=>['CAVERND'+n+'.TXT',crlf(read('examples/CAVERND'+n+'.TXT','latin1'))]))
const source={CAVERNS:listing('CAVERNS').join('\n')+'\n',CAVERND:read('examples/CAVERND.BAS','latin1')}
const seeded=name=>crlf(source[name].replace('\n880 RANDOMIZE\n','\n880 RANDOMIZE 7\n'))
const seconds=c=>Number((c/4e6).toFixed(3))
const log=name=>JSON.parse(read(out+'/'+name+'.json'))
const show=e=>({room:e.room,seconds:seconds(e.shown.cycles),reads:e.shown.reads})
const spread=all=>{
  const by=all.toSorted((a,b)=>a.seconds-b.seconds)
  return {count:by.length,typical:by[by.length>>1],worst:by.at(-1)}
}

if(part('play')){
  for(const name of names){
    const {status}=spawnSync(process.execPath,['--max-old-space-size=200','tools/res-play.mjs',tecos,name,out+'/'+name+'.json'],{stdio:'inherit'})
    assert.equal(status,0,name)
  }
  const [a,b]=names.map(log),report={}
  assert.equal(a.events.length,b.events.length)
  a.events.forEach((e,i)=>{for(const k of ['command','room','text'])assert.equal(b.events[i][k],e[k],i+' '+e.command)})
  for(const {name,report:r,events} of [a,b]){
    const seen=new Set(),first=[],later=[]
    for(const e of events)if(e.shown){(seen.has(e.room)?later:first).push(show(e));seen.add(e.room)}
    report[name]={...r,first:spread(first),later:spread(later)}
  }
  save('play',{commands:a.events.length-1,characters:a.events.reduce((n,e)=>n+e.text.length,0),...report})
}

// A game in BASE. SHOW puts the player in a room with the crystal in hand and
// looks, and returns the cost of the lines from 1050 up to 1070.
function game(name,{files={},drive,command='BASE '+name}={}){
  const {m,disk}=boot({'BASE.COM':base,[name+'.BAS']:seeded(name),...files},drive)
  const runs=watchKept(m,s,on),word=p=>m.read(p)+256*m.read(p+1)
  const cell=(n,kind)=>{
    for(let p=word(s.MEMTOP);p<word(s.WIN);p+=4)
      if(String.fromCharCode(m.read(p),m.read(p+1)).toUpperCase()===n&&(m.read(p+2)&7)===kind)return word(s.VARBASE)+4*m.read(p+3)
    throw Error('no variable '+n)
  }
  const put=(p,v)=>{m.write(p,v&255);m.write(p+1,v>>8&255)}
  const step=m.step.bind(m),sdread=m.sym('SDREAD')
  const g={m,disk,runs,reads:0,cost:null}
  let from=null
  m.step=()=>{
    if(m.pc===sdread)g.reads++
    else if(m.pc===s.RUNSTMT&&on(m,'RUNSTMT')){
      const line=word(s.RT_CTX)
      if(line===1050&&!from)from=[m.cycles,g.reads]
      if(line===1070&&from){g.cost={seconds:seconds(m.cycles-from[0]),reads:g.reads-from[1]};from=null}
    }
    return step()
  }
  g.until=(what,done)=>{
    const mark=m.output.length
    for(const end=m.cycles+600e6;m.pending?.length||!done();m.step()){
      if(m.cycles>end)throw Error(name+' no '+what+': '+m.text(mark).slice(-600))
      if(m.pending?.length)m.pumpInput()
    }
    return m.text(mark)
  }
  const asks=()=>on(m,'GETMORE')&&m.text().endsWith('? ')
  g.waits=()=>on(m,'EDKEY')
  g.send=(keys,done=asks)=>{m.enqueueInput(keys,'matrix');return g.until(JSON.stringify(keys),done)}
  g.show=room=>{
    put(cell('RM',1),room);put(cell('CL',1),1);put(cell('TU',1),0);put(word(cell('OB',4))+4+42,-1)
    g.cost=null
    const text=g.send('look\r')
    return {room,...g.cost,text}
  }
  m.type(command+'\r');g.until('editor',g.waits)
  return g
}

if(part('rooms')){
  const report={}
  const shown={}
  for(const name of names){
    const files=name==='CAVERND'?texts:{}
    const g=game(name,{files}),start=g.m.cycles
    g.send('\x12');const run=seconds(g.m.cycles-start)
    for(const room of [18,36,54])g.show(room)
    const later=[];shown[name]=[]
    for(let room=1;room<=54;room++){const {text,...cost}=g.show(room);later.push(cost);shown[name].push(text)}
    // Leave, and run once more with everything still in memory or not.
    g.send('quit\r');g.send('n\r',g.waits);g.send(' ',g.waits)
    const again=g.m.cycles;g.send('\x12')
    // A room for the first time, with nothing before it read but room 1.
    const first=[]
    for(const room of [9,27,36,54]){
      const h=game(name,{files});h.send('\x12')
      const {text,...cost}=h.show(room);first.push(cost)
    }
    report[name]={run,runAgain:seconds(g.m.cycles-again),runs:{fromMemory:g.runs.kept,withALoad:g.runs.loaded},first,later:spread(later),laterByRoom:later.map(c=>c.seconds)}
  }
  assert.deepEqual(shown.CAVERND,shown.CAVERNS)
  save('rooms',report)
}

if(part('compiled')){
  const report={},plays=[],{events}=log('CAVERNS')
  for(const name of names){
    const {m,disk}=boot({'BASE.COM':base,'BASEC.COM':read('dist/BASEC.COM'),'BASEC.RTL':read('dist/BASEC.RTL'),[name+'.BAS']:seeded(name),...texts})
    const has=()=>disk.list().some(f=>f.name===name+'.COM')
    if(has())disk.erase(name+'.COM')
    let from=m.cycles
    const said=m.command('BASEC '+name,{maxCycles:3000e6})
    assert.match(said,/COM written/i,said)
    const r=report[name]={compile:seconds(m.cycles-from),bytes:disk.read(name+'.COM').length}
    const asks=()=>m.waitingForInput()&&(m.text().endsWith('? ')||m.ready())
    const send=(keys,limit=600e6)=>{
      const mark=m.output.length,end=m.cycles+limit
      m.enqueueInput(keys,'matrix')
      while(m.pending?.length||!asks()){
        if(m.cycles>end)throw Error(name+' '+keys+': '+m.text(mark).slice(-600))
        if(m.pending?.length)m.pumpInput()
        m.step()
      }
      return m.text(mark)
    }
    from=m.cycles
    const play=[send(name+'\r').replace(name,'NAME')]
    r.firstQuestion=seconds(m.cycles-from)
    for(const e of events.slice(1))play.push(send(e.command+'\r'))
    assert.match(play.join(''),/quest is complete[\s\S]*126/)
    plays.push(play)
  }
  plays[0].forEach((t,i)=>assert.equal(plays[1][i],t,'compiled '+events[i].command))
  save('compiled',report)
}

if(part('faults')){
  const report={},note=/Cannot read CAVERND[123]\.TXT/
  const tail=t=>t.replaceAll('\x1b[2J\x1b[H','').trim().split(/\r?\n/).slice(-6)
  {
    const g=game('CAVERND'),said=g.send('\x12')
    assert.match(said,note);assert.match(g.send('north\r'),note)
    assert.match(g.send('inventory\r'),/carrying/)
    report.missing=tail(said)
  }
  {
    // The second file ends in room 24 or so. The rooms before that can be read.
    const g=game('CAVERND',{files:{...texts,'CAVERND2.TXT':Buffer.concat([texts['CAVERND2.TXT'].subarray(0,1000),Buffer.from([26])])}})
    assert.doesNotMatch(g.send('\x12'),note)
    const said=g.show(30).text
    assert.match(said,note);assert.doesNotMatch(g.show(19).text,note)
    report.short=tail(said)
  }
  {
    // Started from another drive than the one that holds the game.
    const g=game('CAVERND',{files:texts,drive:'A',command:'B:\rBASE A:CAVERND'}),said=g.send('\x12')
    assert.match(said,note);report.otherDrive=tail(said)
  }
  for(const [name,cold] of [['card out, text in the cache',false],['card out, text not read yet',true]]){
    const g=game('CAVERND',{files:texts})
    g.send('\x12');if(!cold)g.show(54)
    const image=g.m.sdImage
    g.m.swapCard(null)
    const said=g.show(54).text,saved=g.send('save\r')
    g.m.swapCard(image)
    const back=g.show(54).text
    // The program is still there when the game ends.
    g.send('quit\r');g.send('n\r',g.waits);g.send(' ',g.waits)
    report[name]={said:tail(said),described:!note.test(said),saved:tail(saved),backDescribed:!note.test(back),edits:g.m.screen()[0].trim()}
  }
  save('faults',report)
}

if(part('native')){
  const report={}
  for(const [name,files,out] of [['missing',{},false],['card out',texts,true]]){
    const {m}=boot({'BASEC.COM':read('dist/BASEC.COM'),'BASEC.RTL':read('dist/BASEC.RTL'),'CAVERND.BAS':seeded('CAVERND'),...files})
    assert.match(m.command('BASEC CAVERND',{maxCycles:3000e6}),/COM written/i)
    // Until the machine wants a key, or for 5 seconds with none wanted.
    const send=keys=>{
      const mark=m.output.length
      m.enqueueInput(keys,'matrix')
      for(let end=m.cycles+400e6,quiet=0;m.pending?.length||quiet<2e6;){
        if(m.cycles>end)throw Error(name+' '+keys+': '+m.text(mark).slice(-600))
        if(m.pending?.length)m.pumpInput()
        const from=m.cycles;m.step()
        quiet=m.waitingForInput()?quiet+m.cycles-from:quiet>0&&m.output.length===mark?quiet:Math.max(0,quiet-(m.cycles-from))
      }
      return m.text(mark)
    }
    const said=[send('CAVERND\r')]
    // Room 23 is in the second file, which nothing has read before the card
    // goes. The crystal lights the way there.
    const way=out?['take compass','galar','take crystal','south','west']:['north','inventory']
    for(const c of way){
      if(c==='west')m.swapCard(null)
      said.push(send(c+'\r'))
    }
    if(out)said.push(send(' '))
    report[name]=said.map(t=>t.replaceAll('\x1b[2J\x1b[H','').trim().split(/\r?\n/).slice(-8))
  }
  save('native',report)
}
