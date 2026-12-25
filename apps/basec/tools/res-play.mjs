// CAVERNS opened, run and won inside BASE.COM.
// node tools/res-play.mjs TECOS [CAVERND [LOG]] or TECOS CAVERNS LOG
// CAVERND is the version tools/caverns-text.mjs writes to build/, with its descriptions in files. With
// LOG, and always for CAVERND, the random numbers start from a fixed seed, so
// that two versions play alike. With LOG what each command prints and costs goes to that file.
// The route is the quest that Tecos's own test plays with the compiled
// game: every treasure, all 54 rooms and 126 points. Rooms and objects are
// read from the running program's variables. Break and a second run follow,
// and the listing must save as it was opened.
import assert from 'node:assert/strict'
import {readFileSync as read,writeFileSync as write} from 'node:fs'
import {boot,at,listing,watchKept} from './res-boot.mjs'
const s=JSON.parse(read('build/packed.json')),on=at('build/packed.com','build/packed.json')
const [name='CAVERNS',log]=process.argv.slice(3)
const files=name==='CAVERNS'?{}:Object.fromEntries(['.BAS','1.TXT','2.TXT','3.TXT'].map(x=>[name+x,Buffer.from(read((x==='.BAS'?'build/':'examples/')+name+x,'latin1').replace(/\r?\n/g,'\r\n')+'\x1a')]))
if(log||name!=='CAVERNS'){
  const rows=name==='CAVERNS'?listing(name).join('\r\n')+'\r\n\x1a':files[name+'.BAS'].toString('latin1')
  assert.equal(rows.split('880 RANDOMIZE\r').length,2)
  files[name+'.BAS']=Buffer.from(rows.replace('880 RANDOMIZE\r','880 RANDOMIZE 7\r'),'latin1')
}
const {m,disk}=boot({'BASE.COM':read('build/packed.com'),...files})
const kept=watchKept(m,s,on)
const word=p=>m.read(p)+256*m.read(p+1),signed=p=>word(p)<<16>>16
const map=JSON.parse(read(process.argv[2]+'/test/caverns-refined-map.json'))
// What each command costs, by the lines that run. A room is described from
// line 1050 to line 1070. A command is answered from line 1540, once it has
// been typed. The strings lie from word 12 of the context to the clipboard,
// and what a collection leaves there is in use.
const now={reads:0,from:null,typed:0,shown:null,line:0},heap={collections:0,live:0}
const step=m.step.bind(m),sdread=m.sym('SDREAD')
m.step=()=>{
  if(m.pc===sdread)now.reads++
  else if(m.pc===s.STGDONE&&on(m,'STGDONE'))heap.collections++
  else if(m.pc===s.RUNSTMT&&on(m,'RUNSTMT')){
    const line=word(s.RT_CTX)
    if(heap.collections!==heap.seen){heap.seen=heap.collections;if(heap.seen)heap.live=Math.max(heap.live,word(s.CLIP)-word(s.RT_CTX+12))}
    if(line!==now.line){
      if(line===1540)now.typed=m.cycles
      if(line===1050&&!now.from)now.from=[m.cycles,now.reads]
      if(line===1070&&now.from){now.shown={cycles:m.cycles-now.from[0],reads:now.reads-now.from[1]};now.from=null}
      now.line=line
    }
  }
  return step()
}
// The editor alone waits in edKey.
const waits=()=>on(m,'EDKEY')
const until=(what,done,limit=400e6)=>{
  const mark=m.output.length
  for(const end=m.cycles+limit;m.pending?.length||!done();m.step()){
    if(m.cycles>end||on(m,'EDERROR'))throw Error('no '+what+': '+m.text(mark).slice(-600))
    if(m.pending?.length)m.pumpInput()
  }
  return m.text(mark)
}
// The program waits in getMore for INPUT.
const asks=()=>on(m,'GETMORE')&&m.text().endsWith('? ')
const send=(k,what,done)=>{
  if(k==='break')m.enqueueKey(38,1)
  else m.enqueueInput(k,'matrix')
  return until(what,done)
}
m.type('BASE '+name+'\r')
until('editor',waits)
const report={opened:word(s.WIN)-word(s.MEMTOP)+word(s.TEXTEND)-word(s.WIN)+2,spareEditing:word(s.MEMTOP)-word(s.CLIP)}
const start=m.cycles
const events=[]
const run=()=>{const out=send('\x12','first question',asks);assert.match(out,/darkened room/);events.push({command:'run',room:1,text:out,shown:now.shown})}
run()
report.toFirstQuestion=Number(((m.cycles-start)/4e6).toFixed(2))
// A variable's cell by its name, in the dictionary below the program.
function cell(name,kind){
  for(let p=word(s.MEMTOP);p<word(s.WIN);p+=4)
    if(String.fromCharCode(m.read(p),m.read(p+1)).toUpperCase()===name&&(m.read(p+2)&7)===kind)return word(s.VARBASE)+4*m.read(p+3)
  throw Error('no variable '+name)
}
const integer=name=>signed(cell(name,1)),room=()=>integer('RM'),turns=()=>integer('TU')
const obj=i=>{const b=word(cell('OB',4));assert.equal(m.read(b),1);return signed(b+4+2*i)}
// Cells, frames and arrays grow up from the interpreter to word 10 of the
// context, and strings have the rest, up to the clipboard. The editor lies
// between if it waits in memory.
let data=0,strings=Infinity
const look=()=>{const top=word(s.RT_CTX+10);data=Math.max(data,top-s.RUNFOOT-(kept.kept?s.SWAPLEN:0));strings=Math.min(strings,word(s.CLIP)-top)}
const visited=new Set([1]),squash=t=>t.replace(/\s+/g,'')
let last=''
function command(cmd){
  const before=room()
  now.shown=null
  const reads=now.reads
  last=send(cmd+'\r',cmd,asks)
  events.push({command:cmd,room:room(),text:last,reply:m.cycles-now.typed,reads:now.reads-reads,shown:now.shown})
  assert.doesNotMatch(last,/Another adventure|ERROR IN|killed|smashes your skull/i,cmd)
  if(room()!==before)assert(squash(last).includes(squash(map.descriptions[room()])),cmd+' room '+room())
  visited.add(room());look()
  return last
}
const walk=route=>{for(const c of route.split(','))command(c)}
function fight(id){
  assert.equal(obj(id),room())
  for(let i=0;i<14&&obj(id);i++)command('attack creature with sword')
  assert.equal(obj(id),0,'creature '+id)
}
assert.equal(room(),1)
walk('take compass,north,west,west,south,west,take sword,east,east,take coin,west,north,east,east,east,east,south')
fight(3);walk('south,east,west,south,east,take rope,west,west,south');fight(4)
walk('south,take crystal,east,west,west,take key,west,north,east,east,south,north,east,east,west,south,east')
assert.match(command('down'),/tie the rope/)
walk('tie rope to rail,down');assert.equal(room(),35)
walk('up,down,unlock gate with key');assert.equal(room(),37)
walk('vard,east,west,east,take grille,drop grill,east,south');fight(1)
walk('east,north,take ruby,north');fight(6)
walk('east,take pearl,south');assert.match(command('south'),/latched/)
walk('open hatch,south,north,east,west,west,west,west,take stone,south,east,north');assert.equal(room(),50)
walk('east,take flask,west,west,west,north,west,north,west,west,south,up,west,north,north,north');assert.equal(room(),21)
walk('galar,north,north,east,north,north,north,west,west')
assert.match(command('use key'),/Welcome home/)
walk('galar,south,west,north,take diamond,west,north,use crystal with flask');assert.equal(room(),20)
walk('east');fight(2);walk('take ring,take pendant,take grail,take shield,galar,north,north,east,north,north,north,west,west')
assert.match(command('use key'),/quest is complete/)
assert.equal(integer('SC'),126)
assert.equal(visited.size,54)
assert.match(command('score'),/126/)
Object.assign(report,{score:126,rooms:visited.size,turns:turns(),data,stringRoom:strings,collections:heap.collections,stringsInUse:heap.live,
  runs:kept.kept?'from memory':'with a load'})
// Quit ends the program. Then break a second run at its question.
send('quit\r','another',asks)
send('n\r','end',waits)
send(' ','editor',waits)
run()
assert.match(send('break','break',waits),/Break in 1530/)
send(' ','editor',waits)
send('\x0bCOPY.BAS\r','save',()=>disk.list().some(f=>f.name==='COPY.BAS')&&waits())
const text=n=>Buffer.from(disk.read(n)).toString('latin1').split('\x1a')[0].split(/\r\n|\r|\n/).join('\n').trimEnd()
assert.equal(text('COPY.BAS'),text(name+'.BAS'))
if(log)write(log,JSON.stringify({name,report,events}))
console.log(JSON.stringify(report))
