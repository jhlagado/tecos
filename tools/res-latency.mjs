// Per-key editor latency on the emulated VDP and matrix keyboard.
// node tools/res-latency.mjs TECOS OUT.json [--fallback] [part ...]
// Parts: keys:DOC:EDITOR[:COLUMNS] (DOC is TEST, LIFE, BOUNCE, NEAR or
// ROOM, EDITOR release or packed, COLUMNS 40 unless given), run:DOC,
// acts:DOC[:COLUMNS] (keys that need little or no drawing, and work on
// several rows),
// open, expand, prior, find, defects. --fallback makes every TN_ROW call
// return TN_ENODV, as on the serial terminal or with the VDP claimed.
// Each part runs twice in fresh sessions, must match, and is merged
// into OUT.json. screen walks LIFE, BOUNCE, NEAR, NAMES and TEST at 40
// columns, LIFE and TEST at 80 and TEST under a longer name at 32, with
// edits, asserting every cell and row length after each key against a
// host model of the editor contract. screen:DOC[:COLUMNS] walks one of
// them, or RUNS, which runs a program that changes the console.
import assert from 'node:assert/strict'
import {readFileSync as read,writeFileSync,existsSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {execFileSync} from 'node:child_process'
import {boot,cursorRow} from './res-boot.mjs'

const [,,,out,...args]=process.argv
const parts=args.filter(a=>!a.startsWith('--'))
const FALLBACK=args.includes('--fallback')
// The service entry and the row write, from the Tecos ABI.
const TEC_SVC=0xbf40,TN_ROW=31,TN_ENODV=2,ABIMIN=0xc007
const hash=b=>createHash('sha256').update(b).digest('hex')
const pinned='899f467885f2913fea1186313f545a9851d2f8cf71a4dcfcbbc426607a79ef65'
const eds={
  release:{s:JSON.parse(read('build/symbols.json')),com:read('build/BASE.COM')},
  packed:{s:JSON.parse(read('build/packed.json')),com:read('build/packed.com')}
}
assert.equal(hash(eds.release.com),pinned)
const P=eds.packed.s

// The near-capacity listing res-editor builds: 12 bytes free.
function nearRows(spare){
  const rows=[]
  let free=0xb600-(P.TEXTBASE??P.FOOT)-2-spare
  while(free>245){rows.push('x'.repeat(200));free-=203}
  rows.push('x'.repeat(free-3))
  return rows
}
const rows=nearRows(12)
const crlf=t=>Buffer.from(t.replaceAll('\r','\r\n')+'\x1a')
// ROOM is NEAR with 300 bytes free, enough to stage its longest row.
const room=nearRows(300)
const docs={TEST:Buffer.from('10 PRINT 1\r\n20 END\x1a'),NEAR:Buffer.from(rows.join('\r')+'\x1a'),
  ROOM:Buffer.from(room.join('\r')+'\x1a')}

// Matrix keys: 3 up, 4 down, 5 left, 6 right. Modifiers 0 Shift,
// 1 Ctrl, 2 Fn. Fn with an arrow gives PgUp, PgDn, Home and End.
// The card's ROM gives a plain arrow for Ctrl with an arrow, so
// Ctrl-Right is typed as its xterm sequence.
const K={up:[3],down:[4],left:[5],right:[6],pgUp:[3,2],pgDn:[4,2],
  home:[5,2],end:[6,2],ctrlEnd:'\x1b[1;5C',shiftDown:[4,0],f1:[20,2],
  backTab:[9,0],find:[41,1],esc:'\x1b',bs:'\x08',cr:'\r'}
const ROUTINES=['RAWPOLL','PLOOK','PKEXPAND','PKSWEEP','PINDEX','PPRIOR','PMOVE']

function session(name,files,doc,cols=40){
  const {s,com}=eds[name]
  const {m,disk}=boot({'BASE.COM':com,...files})
  // The card starts at 40 columns. CON VDP selects another width.
  if(cols!==40)m.command('CON VDP '+cols)
  // The key that dismisses an error.
  const opt={dismiss:' ',refuse:FALLBACK,via:'matrix',message:null}
  const cpu=m.cpu.cpu
  // Whether the PC is at a label whose own part is in memory. The editor
  // and the interpreter load at the same address.
  const code={}
  const here=n=>{
    if(m.pc!==s[n])return false
    const from=(s.$FILE?.[n]??s[n])-256
    return (code[n]??=com.subarray(from,from+6)).every((b,i)=>m.read(s[n]+i)===b)
  }
  let c=null,frames=[],last=null
  // TN_ROW calls: all, those writing cells, and those refused.
  const rows={calls:0,writes:0,refused:0,refusedWrites:0,shows:0,pages:0,
    // The longest a page row takes to draw before the next poll.
    from:null,longest:0,
    // The looks for a key, by the cycle each began.
    watch:false,looks:[]}
  function rowCall(){
    rows.calls++
    if(cpu.b)rows.writes++
    if(c){c.calls.row=(c.calls.row??0)+1;c.bytes.row=(c.bytes.row??0)+cpu.b}
    if(!opt.refuse)return
    // Return TN_ENODV with carry, as the service does on serial.
    rows.refused++
    if(cpu.b)rows.refusedWrites++
    const sp=cpu.sp
    cpu.pc=m.read(sp)+256*m.read((sp+1)&65535)
    cpu.sp=(sp+2)&65535
    cpu.a=TN_ENODV
    Object.assign(cpu.flags,{C:1,Z:0,N:0})
  }
  // Cycles with the PC between pSwapTo and pFlush, including pFlip
  // before this increment, and in pMove calls: the replacement's moves.
  const inMove=pc=>s.PSWAPTO&&pc>=s.PSWAPTO&&pc<s.PFLUSH
  const watch=new Set([5,s.EDKEY+6,s.EDERROR,...ROUTINES.map(r=>s[r]).filter(Boolean)])
  function hook(){
    const pc=m.pc
    if(last!==null&&inMove(last.pc))c.move+=m.cycles-last.at
    last={pc,at:m.cycles}
    // BDOS runs rawPoll on its own stack, so that one ends at its return.
    while(frames.length&&cpu.sp>frames.at(-1).sp&&(frames.at(-1).ret===undefined||pc===frames.at(-1).ret)){
      const f=frames.pop(),r=c.routines[f.name],n=m.cycles-f.at
      r.cycles+=n
      if(f.name==='PPRIOR')c.prior.push({cycles:n,stale:f.stale})
    }
    if(!watch.has(pc))return
    if(pc===5){
      const f=cpu.c,e=cpu.e
      if(f===6&&e>=0xfd){c.polls++;return}
      let n=1
      if(f===9){n=0;const de=cpu.d*256+e;while(m.read(de+n)!==36)n++}
      c.calls[f]=(c.calls[f]??0)+1
      c.bytes[f]=(c.bytes[f]??0)+n
    }else if(here('EDERROR'))c.error=true
    else if(pc!==s.EDKEY+6){
      const name=ROUTINES.find(here),r=c.routines[name]
      if(!name)return
      r.calls++
      const stale=!m.read(s.PKINDEXV)
      if(name==='PINDEX'&&stale)r.rebuilds++
      if(!frames.some(f=>f.name===name))frames.push({name,sp:cpu.sp,at:m.cycles,stale,ret:name==='RAWPOLL'||name==='PLOOK'?m.read(cpu.sp)+256*m.read(cpu.sp+1):undefined})
    }
  }
  function run(stop,budget=1.5e9,what=''){
    const end=m.cycles+budget
    for(;;){
      if(c)hook()
      if(stop())return
      if(m.cycles>end)throw Error(name+' '+doc+' '+what+' pc='+m.pc.toString(16)+' '+m.text().slice(-200))
      m.pumpInput()
      if(m.pc===TEC_SVC&&cpu.c===TN_ROW)rowCall()
      if(m.pc===5&&(cpu.c===11||cpu.c===6&&cpu.e===255))rows.watch&&rows.looks.push(m.cycles)
      if(here('PSHOW'))rows.shows++
      if(here('PPAGE'))rows.pages++
      if(here('POTHER'))rows.from=m.cycles
      if(here('RAWPOLL')&&rows.from!==null){rows.longest=Math.max(rows.longest,m.cycles-rows.from);rows.from=null}
      m.step()
    }
  }
  const idle=()=>here('EDKEY')&&cpu.sp>=(s.EDSTKTOP??s.BZSTKTOP)-12
  function send(k){
    // ~ is Fn with the backslash key on this matrix.
    if(typeof k==='string'&&opt.via==='matrix')for(const ch of k)ch==='~'?m.enqueueKey(0x3f,2):m.enqueueInput(ch,'matrix')
    else if(typeof k==='string')m.enqueueInput(k,opt.via)
    else m.enqueueKey(...k)
  }
  // Deliver one key and run until the editor is back in edKey with
  // no key pending. Measure from edKey's return with the key.
  function key(k,measure=false,stop=null){
    send(k)
    if(!measure){
      // An unmeasured key may leave an error waiting for a key.
      let err=false
      run(()=>{if(here('EDERROR'))err=true;return !m.pending.length&&idle()},1.5e9,String(k))
      if(err&&opt.message)opt.message()
      if(err)key(opt.dismiss)
      return {error:err}
    }
    assert.equal(m.read(s.EDKEY+6),0xc9)
    run(()=>m.pc===s.EDKEY+6,1e8,'delivery')
    const at=m.cycles,from=m.output.length
    c={calls:{},bytes:{},polls:0,prior:[],error:false,move:0,
      routines:Object.fromEntries(ROUTINES.filter(r=>s[r]).map(r=>[r,{calls:0,cycles:0,...r==='PINDEX'?{rebuilds:0}:{}}]))}
    last=null
    const used=()=>word(s.TEXTEND)-(s.TEXTBASE??word(s.WIN)),end=s.PKEXPAND?used():0
    run(()=>m.cycles>at&&(stop?stop():idle()),1.5e9,String(k))
    const cycles=m.cycles-at,text=m.text(from)
    const r={cycles,ms:cycles/4000,calls:c.calls,bytes:c.bytes,conout:m.output.length-from,
      clears:text.split('\x1b[2J').length-1,polls:c.polls}
    if(s.PKEXPAND){
      const {PKEXPAND:pkExpand,PKSWEEP:pkSweep,PINDEX:pIndex,PPRIOR:pPrior}=c.routines
      Object.assign(r,{rawPoll:c.routines.RAWPOLL,look:c.routines.PLOOK,pkExpand,pkSweep,pIndex,pPrior,priors:c.prior,move:c.move+(c.routines.PMOVE?.cycles??0),
        grew:used()-end})
    }
    if(c.error)r.error=text.replace(/\x1b\[[0-9;]*[A-Za-z]/g,' ').trim().split(/\r\n/).at(-1)
    c=null;frames=[]
    if(stop)return r
    run(()=>!m.pending.length&&idle(),1e8,'release')
    if(r.error&&opt.message)opt.message()
    if(r.error)key(opt.dismiss)
    return r
  }
  const word=p=>m.read(p)+256*m.read(p+1)
  // The cursor row and column as each editor holds them.
  function where(){
    if(s.DRAFT){
      let at=0
      for(let p=s.TEXTBASE??word(s.WIN);p!==word(s.CURSOR);p+=m.read(p)||2+256*m.read(p+1)+m.read(p+2))assert(at++<5000,'cursor off the rows')
      return {text:cursorRow(m,s),col:m.read(s.POS),at}
    }
    const cur=word(s.CURSOR)
    let a=cur,b=cur
    while(a>s.TEXTBASE&&m.read(a-1)!==13)a--
    while(![13,26].includes(m.read(b)))b++
    return {text:Buffer.from(Array.from({length:b-a},(_,i)=>m.read(a+i))).toString('latin1'),col:cur-a,at:a}
  }
  if(doc){
    send('BASE '+doc+'\r')
    run(()=>!m.pending.length&&idle(),3e8,'open')
  }
  return {m,s,here,disk,key,where,run,idle,send,word,opt,rows,
    geometry:{cols:m.tmsLayout().cols,rows:24,width:m.read(s.WIDTH),height:m.read(s.HEIGHT),display:m.consoleDisplay()}}
}

function cardDocs(){
  if(cardDocs.v)return cardDocs.v
  const {disk}=boot()
  const v={}
  for(const n of ['LIFE','BOUNCE'])v[n]=Buffer.from(disk.read(n+'.BAS'))
  return cardDocs.v=v
}
const fileOf=doc=>docs[doc]??cardDocs()[doc]
const rowsOf=doc=>fileOf(doc).toString('latin1').split('\x1a')[0].split(/\r\n|\r/).filter((t,i,a)=>t||i<a.length-1)

function keysPart(doc,name,cols){
  const n=rowsOf(doc).length
  const out={rows:n}
  for(const [pos,target] of [['top',0],['middle',n>>1],['bottom',n-1]]){
    const e=session(name,{[doc+'.BAS']:fileOf(doc)},doc,cols)
    out.geometry=e.geometry
    const {key,where,s}=e
    if(pos==='bottom'){
      key(K.ctrlEnd);key(K.ctrlEnd);key(K.home)
      // A final CR leaves an empty last row in the release.
      if(!where().text){key(K.up);key(K.home)}
    }
    else for(let i=0;i<target;i++)key(K.down)
    const r={row:target,text:where().text.slice(0,24)}
    const sample=(label,k)=>{
      const before=where().col,res=key(k,true),w=where()
      r[label]={before,...res,after:{col:w.col,text:w.text.slice(0,24)}}
    }
    // Return to the row by its number, or in the release by its start
    // address, which edits to this row and later rows leave in place.
    const at=where().at
    const back=()=>{
      for(let i=0;i<3&&where().at!==at;i++)key(where().at>at?K.up:K.down)
      assert.equal(where().at,at,doc+' '+pos+' row')
    }
    sample('right',K.right)
    sample('home',K.home)
    sample('down',K.down)
    sample('up',K.up)
    sample('downAgain',K.down)
    sample('upAgain',K.up)
    back()
    key(K.home)
    sample('end',K.end)
    sample('typeFirst','x')
    sample('typeEnd','y')
    const len=where().text.length,mid=Math.min(len>>1,18)
    r.midCol=mid
    key(K.home)
    for(let i=0;i<mid;i++)key(K.right)
    sample('typeMid','z')
    sample('backMid',K.bs)
    sample('commit',K.down)
    back()
    // Leave the row one character longer, then shorter again.
    key(K.home)
    for(let i=0;i<mid;i++)key(K.right)
    key('z')
    sample('commitLonger',K.down)
    back()
    key(K.home)
    for(let i=0;i<=mid;i++)key(K.right)
    key(K.bs)
    sample('commitShorter',K.down)
    back()
    key(K.home)
    for(let i=0;i<mid;i++)key(K.right)
    key('z')
    key(K.bs)
    sample('commitSame',K.down)
    back()
    key(K.home)
    for(let i=0;i<mid;i++)key(K.right)
    sample('returnMid',K.cr)
    // Join only where Return split the row.
    if(r.returnMid.error)r.join={skipped:'Return failed: '+r.returnMid.error}
    else sample('join',K.bs)
    sample('pgDn',K.pgDn)
    sample('pgUp',K.pgUp)
    // Both editors keep the page while the cursor is on it. Cross
    // its bottom and top edges where the document allows.
    r.downAtPageBottom=null
    r.upAtPageTop=null
    const H=e.m.read(s.HEIGHT),row=()=>e.m.read(s.ROW)
    const top=()=>e.word(name==='release'?s.LINEPTR:s.CURSOR)
    for(let i=0;i<40&&row()<H;i++){const was=e.word(s.CURSOR);key(K.down);if(e.word(s.CURSOR)===was)break}
    if(row()===H)sample('downAtPageBottom',K.down)
    for(let i=0;i<40&&row()>2;i++)key(K.up)
    if(row()===2&&top()!==(s.TEXTBASE??e.word(s.WIN)))sample('upAtPageTop',K.up)
    r.final=where().text.slice(0,24)
    out[pos]=r
  }
  return out
}

// Ctrl-R to edReady, on the document as opened and after a commit
// that leaves the middle row as it was.
// Keys that change little of the page, and work on several rows. clears
// and pages count what was painted. Save, Find and Replace run from the
// Return that ends the prompt, Save including the card. Samples share a
// session where the last one leaves the document and page as they were.
function actsPart(doc,cols){
  const t=rowsOf(doc),r={rows:t.length}
  const at=t.length>>1,head=i=>/^\d+ \w+/.exec(t[i])[0]
  const start=(row=0,name=doc,file=fileOf(doc))=>{
    const e=session('packed',{[name+'.BAS']:file},name,cols)
    for(let i=0;i<row;i++)e.key(K.down)
    r.geometry=e.geometry
    return e
  }
  const take=(e,label,k,stop)=>{
    const was=e.rows.pages,v=e.key(k,true,stop)
    r[label]={...v,pages:e.rows.pages-was}
  }
  // Type a prompt's reply up to its Return.
  const reply=(e,k,text)=>{e.key(k);if(text)e.key(text)}
  let e=start(at)
  take(e,'tabClean','\t')
  take(e,'ctrlKClean','\x0b')
  take(e,'pasteEmpty','\x16')
  take(e,'shiftDownFirst',WALK.shiftDown)
  take(e,'shiftDown',WALK.shiftDown)
  take(e,'shiftUp',WALK.shiftUp)
  e.key(K.esc);e.key(K.up)
  take(e,'shiftUpFirst',WALK.shiftUp);take(e,'shiftUpMore',WALK.shiftUp);take(e,'shiftBack',WALK.shiftDown)
  e.key(K.esc);e.key(K.down)
  reply(e,K.find,'QZQZ');e.send('\r')
  e.run(()=>e.here('PDISMISS'),1e9,'miss')
  e.run(()=>!e.m.pending.length&&e.idle(),1e8,'message');take(e,'dismiss',' ')
  reply(e,'\x13','OUT.BAS');take(e,'save','\r')
  // The changed row again for each key, one character longer each time.
  const change=()=>{e.key(K.end);e.key('x')}
  change();take(e,'tabChanged','\t')
  change();take(e,'ctrlKChanged','\x0b')
  change();reply(e,'\x13','OUT.BAS');take(e,'saveChanged','\r')
  change();take(e,'copyChanged',WALK.copy)
  e.key(K.home);for(let i=0;i<6;i++)e.key(K.right)
  e.key('z');take(e,'typeMid','z');take(e,'backMid',K.bs)
  // Twenty rows, copied, cut and pasted back.
  e=start();for(let i=0;i<2;i++)e.key(WALK.shiftDown)
  take(e,'copy3',WALK.copy)
  for(let i=2;i<19;i++)e.key(WALK.shiftDown)
  take(e,'copy20',WALK.copy);take(e,'cut20','\x18');take(e,'paste20','\x16')
  // Find and Replace from the top of the document.
  e=start();reply(e,K.find,head(5));take(e,'findOnPage','\r');r.findOnPage.row=e.where().text.slice(0,24)
  for(let i=0;i<5;i++)e.key(K.up)
  e.key(K.home);reply(e,'\x14',head(5));e.key('\r');e.key(head(5)+' ');take(e,'replaceOnPage','\r')
  for(let i=0;i<5;i++)e.key(K.up)
  e.key(K.home);reply(e,K.find,head(t.length-3));take(e,'findOffPage','\r');r.findOffPage.row=e.where().text.slice(0,24)
  // A type directive makes Run scan every row again after any edit.
  const typed=Buffer.from('1 DEFINT Q\r\n'+fileOf(doc).toString('latin1'),'latin1')
  for(const edit of [false,true]){
    e=start(at,'TYPED',typed)
    if(edit){e.key('z');e.key(K.bs);e.key(K.down)}
    take(e,edit?'runTypedEdited':'runTyped','\x12',()=>e.here('RUNSTART'))
  }
  return r
}

function runPart(doc){
  const out={}
  for(const label of ['clean','afterCommit']){
    const e=session('packed',{[doc+'.BAS']:fileOf(doc)},doc)
    if(label==='afterCommit'){
      for(let i=rowsOf(doc).length>>1;i>0;i--)e.key(K.down)
      e.key('z');e.key(K.bs);e.key(K.down)
    }
    out[label]=e.key('\x12',true,()=>e.here('RUNSTART'))
  }
  return out
}

// Opening a listing from the shell: from the entry to edLoad, after the
// name is parsed, until the editor waits for a key.
function openPart(){
  const out={}
  for(const doc of ['LIFE','BOUNCE'])for(const name of ['release','packed']){
    const e=session(name,{[doc+'.BAS']:fileOf(doc)}),{m,s,here}=e
    e.send('BASE '+doc+'\r')
    e.run(()=>here('EDLOAD'),3e8,'edLoad')
    const at=m.cycles
    let expand=0,scan=0,f=null
    e.run(()=>{
      if(f&&m.cpu.cpu.sp>f.sp){if(f.pc===s.PKSTAGE)scan+=m.cycles-f.at;else expand+=m.cycles-f.at;f=null}
      if(!f&&s.PKSTAGE&&(here('PKSTAGE')||here('PKEXPAND')))f={pc:m.pc,sp:m.cpu.cpu.sp,at:m.cycles}
      return e.idle()
    },3e8,'open')
    ;(out[doc]??={})[name]={cycles:m.cycles-at,ms:(m.cycles-at)/4000,...name==='packed'?{pkStage:scan,pkExpand:expand}:{}}
  }
  return out
}

// pkExpand cost by row: REM text, keyword-dense, numeric DATA, raw.
function expandDoc(){
  const t=[{kind:'short',src:'1 REM'}]
  let no=10
  for(const L of [16,32,64,128,192,255]){
    const head=no+++' REM '
    t.push({kind:'rem',src:head+'a'.repeat(L-head.length)})
  }
  for(const L of [16,32,64,128,192,255]){
    let src=no+++' PRINT A'
    while(src.length+23<=L)src+=':IF A THEN PRINT ABS(B)'
    while(src.length+8<=L)src+=':PRINT A'
    t.push({kind:'keywords',src})
  }
  for(const L of [128,255]){
    let src=no+++' DATA 1'
    for(let i=2;src.length+String(i).length+1<=L;i++)src+=','+i
    t.push({kind:'data',src})
  }
  for(const L of [64,200,255])t.push({kind:'raw',src:'x'.repeat(L)})
  return t
}
function expandPart(){
  const t=expandDoc()
  const e=session('packed',{'EXP.BAS':crlf(t.map(r=>r.src).join('\r'))})
  const {m,s,here,run,send}=e
  const calls=[]
  let f=null
  send('BASE EXP\r')
  run(()=>{
    const pc=m.pc
    if(f&&m.cpu.cpu.sp>f.sp){
      let n=0
      while(m.read(s.PKLINE+n)!==13&&n<400)n++
      calls.push({row:f.row,cycles:m.cycles-f.at,expanded:n,text:Buffer.from(Array.from({length:n},(_,i)=>m.read(s.PKLINE+i))).toString('latin1')})
      f=null
    }
    if(pc===s.PKEXPAND&&!f)f={sp:m.cpu.cpu.sp,at:m.cycles,row:m.cpu.cpu.h*256+m.cpu.cpu.l}
    return !m.pending.length&&e.idle()
  },3e8,'open EXP')
  // Match each expansion to its source row by line number or text.
  return calls.map(x=>{
    const i=t.findIndex(r=>x.text===r.src||(/^\d+ /.test(r.src)&&x.text.startsWith(r.src.split(' ')[0]+' ')))
    return {kind:t[i]?.kind??'empty',source:t[i]?.src.length,expanded:x.expanded,cycles:x.cycles,ms:x.cycles/4000,
      text:x.text.slice(0,40)}
  })
}

// pPrior from the last row of NEAR: the first Ctrl-End walks to the
// end with the index as Open left it, then Up from the last row.
function priorPart(){
  return {NEAR:prior('NEAR',docs.NEAR),NEAR3:prior('NEAR3',Buffer.from(rows.slice(3).join('\r')+'\x1a'))}
}
function prior(doc,file){
  const e=session('packed',{[doc+'.BAS']:file},doc)
  const {m,s,here,key}=e
  const r={rows:file.toString().split('\r').length,free:freeIn(e),memTop:e.word(s.MEMTOP),textEnd:e.word(s.TEXTEND)}
  r.indexAfterOpen=m.read(s.PKINDEXV)
  key(K.ctrlEnd)
  r.ctrlEndFromTop=key(K.ctrlEnd,true)
  r.indexAfterEnd=m.read(s.PKINDEXV)
  r.upFresh=key(K.up,true)
  r.indexAfterUp=m.read(s.PKINDEXV)
  key(K.down)
  // Mark the index stale, the state a commit leaves, then Up again.
  m.write(s.PKINDEXV,0)
  r.upStale=key(K.up,true)
  r.indexAfterStaleUp=m.read(s.PKINDEXV)
  return r
}

function findPart(){
  const r={}
  for(const doc of ['LIFE','NEAR']){
    const e=session('packed',{[doc+'.BAS']:fileOf(doc)},doc)
    const {m,s,here,run,send}=e
    send(K.find)
    for(const ch of 'QZQZ\r')send(ch)
    run(()=>here('PSEARCH'),3e8,'find prompt')
    const at=m.cycles
    let ex=0,cyc=0,f=null
    run(()=>{
      if(f&&m.cpu.cpu.sp>f.sp){cyc+=m.cycles-f.at;f=null}
      if(here('PKEXPAND')&&!f){ex++;f={sp:m.cpu.cpu.sp,at:m.cycles}}
      return here('EDERROR')
    },3e9,'find miss')
    const search=m.cycles-at
    const from=m.output.length
    run(()=>e.idle(),1e8,'message')
    r[doc]={rows:rowsOf(doc).length,needle:'QZQZ',search,ms:search/4000,pkExpand:{calls:ex,cycles:cyc},
      toMessage:m.cycles-at,message:m.text(from).replace(/\x1b\[[0-9;]*[A-Za-z]/g,' ').trim()}
  }
  return r
}

// Reverse video is bit 7 of the VDP name-table byte.
function reverseRows(m){
  const {cols}=m.tmsLayout(),rs=[]
  for(let y=0;y<24;y++){let n=0;for(let x=0;x<cols;x++)if(m.cell(y,x)&0x80)n++;if(n)rs.push([y+1,n])}
  return rs
}
function defectsPart(){
  const r={}
  for(const name of ['packed','release'])for(const [label,k] of [['escape',K.esc],['f1',K.f1],['backTab',K.backTab]]){
    const e=session(name,{'LIFE.BAS':fileOf('LIFE')},'LIFE')
    const {m,s,here,key}=e
    key(K.shiftDown)
    const before={anchor:e.word(s.ANCHOR),reverse:reverseRows(m)}
    const res=key(k,true)
    const after={anchor:e.word(s.ANCHOR),reverse:reverseRows(m)}
    // The cursor shows as one reversed cell.
    const kept=after.reverse.reduce((n,[,c])=>n+c,0)>1
    r[name+'-'+label]={keys:['Shift-Down',{escape:'Esc (Ctrl with the key after Z, alone)',f1:'Fn+1 (ESC O P)',backTab:'Shift-Tab (ESC [ Z)'}[label]],
      before,after,cycles:res.cycles,clears:res.clears,
      defect:after.anchor===0&&kept?'anchor cleared, reverse video left':after.anchor!==0?'selection kept':'cleared'}
  }
  return r
}

// The screen walk. A host model of the written contract keeps its own
// document, top row, cursor, column, preferred column, selection and
// change mark from the keys alone. After every key each cell of the
// displayed VDP table, its reverse bit and the cursor are compared with
// the host's rendering, and the editor's own cursor, top row, window and
// anchor with the host's. Geometry comes from the console: Width is one
// less than its columns, so no row reaches the last column, and the
// page is rows 2 to its height. The stored length of every visible row
// is compared with the host's row. Any mismatch fails the run.
// NEAR leaves 12 bytes free, so a commit that grows a row by more
// fails under any storage design.
const FREE={NEAR:12}
// NAMES: ten rows with a numeric and a string name each, then raw
// rows filling memory to 60 bytes free. Renaming a numeric name leaves
// four bytes of unused key until a sweep. The filler is fitted to the
// free space the editor reports after Open.
const NAMED=Array.from({length:10},(_,i)=>{const l='ABCDEFGHIJ'[i];return `${10*(i+1)} C${l}=${i}:D${l}$="qq"`})
const SPARE=60
// The bytes free in the editor. A build with a fixed text base keeps the
// names above the gap and the rows below it.
const freeIn=({s,word})=>word(s.MEMTOP)-(s.TEXTBASE?word(s.TEXTEND)+2:word(s.CLIP))
function namesDoc(){
  if(docs.NAMES)return docs.NAMES
  const make=cut=>{
    const fill=nearRows(cut)
    return Buffer.from([...NAMED,...fill].join('\r')+'\x1a')
  }
  let cut=SPARE+NAMED.join('').length+3*NAMED.length+80
  for(let i=0;i<3;i++){
    const e=session('packed',{'NAMES.BAS':make(cut)},'NAMES')
    const free=freeIn(e)
    if(free===SPARE)return docs.NAMES=make(cut)
    cut-=free-SPARE
  }
  throw Error('NAMES does not fit')
}
const WALK={down:K.down,up:K.up,left:K.left,right:K.right,home:K.home,end:K.end,
  pgUp:K.pgUp,pgDn:K.pgDn,shiftDown:[4,0],shiftUp:[3,0],esc:K.esc,f1:K.f1,
  backTab:K.backTab,bs:K.bs,cr:K.cr,run:'\x12',cut:'\x18',copy:[38,1],paste:'\x16',
  findEnd:'\r',
  // Control keys the editor does not use.
  tab:'\t',ctrlK:'\x0b',
  // Sequences the editor does not use: Delete, Insert, F5 and Alt-Up.
  del:'\x1b[3~',ins:'\x1b[2~',f5:'\x1b[15~',altUp:'\x1b[1;3A'}
// The keys as a serial terminal sends them.
const SERIAL={...WALK,down:'\x1b[B',up:'\x1b[A',left:'\x1b[D',right:'\x1b[C',home:'\x1b[H',end:'\x1b[F',
  pgUp:'\x1b[5~',pgDn:'\x1b[6~',shiftDown:'\x1b[1;2B',shiftUp:'\x1b[1;2A'}
const LINK={1:'Unfinished line',2:'Duplicate label',3:'Missing label'}
// The title's key header, shown only when the whole title fits.
const HEADER=' ^R Run ^B ^S ^O ^Q'
// LONGNAME is TEST under a name too long for the header at 32 columns.
docs.LONGNAME=docs.TEST
// RUNS leaves reverse video on, and is longer than the page.
docs.RUNS=Buffer.from(['10 PRINT CHR$(27);"[7mReversed"','20 END',
  ...Array.from({length:40},(_,i)=>30+10*i+' REM '+'row '.repeat(1+i%9)+i)].join('\r\n')+'\x1a')

// A VT102 screen fed from the bytes sent to a serial terminal. It starts
// full of reversed marks with reverse video on and a scroll region set,
// as a program might leave it, so only what the editor sends is trusted.
function terminal(cols,H){
  let g=Array.from({length:H},()=>Array(cols).fill('#'.charCodeAt(0)|128)),y=5,x=9,rev=128,top=3,end=9,esc=null
  const blank=()=>Array(cols).fill(32)
  const finals={
    H:([r=1,c=1])=>{y=Math.min(H,r||1)-1;x=Math.min(cols,c||1)-1},
    K:()=>{for(let i=x;i<cols;i++)g[y][i]=32},
    J:([n=0])=>{for(let r=n===2?0:y;r<H;r++)for(let i=r===y&&n!==2?x:0;i<cols;i++)g[r][i]=32},
    L:()=>{if(y>=top&&y<=end){g.splice(end,1);g.splice(y,0,blank())}},
    M:()=>{if(y>=top&&y<=end){g.splice(y,1);g.splice(end,0,blank())}},
    m:([n=0])=>{rev=n===7?128:n===0?0:rev},
    r:([a=1,b=H])=>{top=a-1;end=b-1;y=x=0}}
  return {feed(bytes){
    for(const b of bytes){
      if(esc!==null){
        esc+=String.fromCharCode(b)
        if(esc==='['||b<64)continue
        const f=finals[esc.at(-1)],p=esc.slice(1,-1)
        assert(esc[0]==='['&&f,'serial sequence '+esc)
        f(p?p.split(';').map(Number):[])
        esc=null
      }else if(b===27)esc=''
      else if(b===13)x=0
      else if(b===10){if(y<H-1)y++}
      else{assert(b>=32&&x<cols,'serial byte '+b+' at '+x);g[y][x]=b|rev;if(x<cols-1)x++}
    }
    assert.equal(esc,null)
  },cell:(r,c)=>g[r][c]^(r===y&&c===x?128:0)}
}

function screenPart(only){
  const out={}
  const all=[...['LIFE','BOUNCE','NEAR','NAMES','TEST'].map(d=>[d,40]),['LIFE',80],['TEST',80],['LONGNAME',32],['RUNS',80]]
  for(const [doc,cols] of only?[only]:all){
    if(doc==='NAMES')namesDoc()
    out[doc+(cols===40?'':'-'+cols)]=walk(doc,cols)
  }
  const bad=Object.entries(out).filter(([,r])=>r.failures.length)
  if(bad.length)throw Error('screen walk: '+JSON.stringify(Object.fromEntries(bad.map(([d,r])=>[d,r.failures]))))
  return out
}

// Run the editor's own expander on a record from the idle editor.
function expandAt(m,s,at){
  const cpu=m.cpu.cpu,ret=cpu.pc,sp=cpu.sp
  const keep=Object.entries(cpu).filter(([k,v])=>typeof v!=='object'||/^flags/.test(k)).map(([k,v])=>[k,typeof v==='object'?{...v}:v])
  cpu.sp=sp-2
  m.write(sp-2,ret&255)
  m.write(sp-1,ret>>8)
  Object.assign(cpu,{pc:s.PKEXPAND,h:at>>8,l:at&255})
  m.runUntil(()=>m.pc===ret&&cpu.sp===sp,50e6,'pkExpand')
  for(const [k,v] of keep)
    if(typeof v==='object')Object.assign(cpu[k],v)
    else cpu[k]=v
  let n=0
  while(m.read(s.PKLINE+n)!==13)n++
  return Buffer.from(Array.from({length:n},(_,i)=>m.read(s.PKLINE+i))).toString('latin1')
}

function walk(doc,width=40){
  const file=fileOf(doc)
  const e=session('packed',{[doc+'.BAS']:file},doc,width)
  const {m,s,here,word}=e
  // TN_ROW draws the rows on a ROM at ABI 6.12 or later unless it is
  // refused. Otherwise function 6 draws them and no row is written.
  const rowWrite=m.read(ABIMIN)>=12&&!FALLBACK
  const cols=m.read(m.sym('VWID')),H=m.read(m.sym('VWID')+1)
  assert.equal(m.tmsLayout().cols,cols)
  assert.equal(cols,width)
  const W=cols-1,half=W>>1
  const st={rows:file.toString('latin1').split('\x1a')[0].split(/\r\n|\r|\n/),
    top:0,cur:0,pos:0,want:null,anchor:null,dirty:false,changed:false,base:'',
    clip:null,name:doc+'.BAS'}
  const last=()=>st.rows.length-1,len=i=>st.rows[i].length
  const bottom=()=>st.top+H-2
  // The window: the smallest multiple of half the width that holds
  // the column. Other rows are drawn from column 0.
  const win=p=>p<W?0:(Math.floor((p-W)/half)+1)*half
  // Leaving the page by one row scrolls it by one row.
  const follow=()=>{if(st.cur>bottom())st.top=st.cur-(H-2);else if(st.cur<st.top)st.top=st.cur}
  const centre=()=>{st.top=Math.max(0,st.cur-(H-1>>1))}
  // After a change of rows the page keeps its top if it holds the
  // cursor, and recentres otherwise.
  const keep=()=>{if(st.cur<st.top||st.cur>bottom())centre()}
  const unsel=()=>{st.anchor=null}
  // A commit that cannot fit leaves everything as it was.
  // A script sets fail for a commit that cannot fit even after a
  // sweep, and respell for the text a commit is expected to give.
  const commit=()=>{
    if(!st.changed)return true
    if(st.fail||len(st.cur)-st.base.length>(FREE[doc]??1e9))return false
    if(st.respell!==undefined)st.rows[st.cur]=st.respell
    delete st.respell
    st.changed=false
    return true
  }
  function vert(d,shift){
    if(!commit())return 'error'
    st.want??=st.pos
    if(shift)st.anchor??=st.cur
    else unsel()
    if(st.cur+d>=0&&st.cur+d<=last())st.cur+=d
    st.pos=Math.min(st.want,len(st.cur))
    follow()
  }
  // A page step is two rows less than the height, so one row stays in
  // view. The top moves up as far as the first row, and down only
  // while rows remain below the page.
  function page(d){
    if(!commit())return 'error'
    st.want??=st.pos
    unsel()
    const n=H-2
    if(d<0){st.cur=Math.max(0,st.cur-n);st.top=Math.max(0,st.top-n)}
    else{st.cur=Math.min(last(),st.cur+n);if(st.top+n<last())st.top+=Math.min(n,last()-st.top-n)}
    st.pos=Math.min(st.want,len(st.cur))
  }
  function across(d){
    if(!commit())return 'error'
    unsel()
    st.cur+=d
    st.pos=d<0?len(st.cur):0
    follow()
  }
  function type(c){
    if(len(st.cur)>=255)return 'error'
    if(!st.changed){st.changed=true;st.base=st.rows[st.cur]}
    const t=st.rows[st.cur]
    st.rows[st.cur]=t.slice(0,st.pos)+c+t.slice(st.pos)
    st.pos++
    st.dirty=true
  }
  // The selected rows, inclusive, or the cursor row.
  const span=()=>{const a=st.anchor??st.cur;return [Math.min(a,st.cur),Math.max(a,st.cur)]}
  // Replace n rows from lo. A top row at or below lo moves to lo.
  function replace(lo,n,rows){
    st.rows.splice(lo,n,...rows)
    if(st.top>=lo)st.top=lo
    st.anchor=null
    st.changed=false
    st.dirty=true
  }
  const rawRow=()=>st.rows.findIndex(t=>t.trim()&&!/^\d/.test(t))
  const host={
    down:()=>vert(1),up:()=>vert(-1),
    shiftDown:()=>vert(1,true),shiftUp:()=>vert(-1,true),
    pgDn:()=>page(1),pgUp:()=>page(-1),
    left(){if(st.pos){unsel();st.pos--}else if(st.cur)return across(-1);else unsel()},
    right(){if(st.pos<len(st.cur)){unsel();st.pos++}else if(st.cur<last())return across(1);else unsel()},
    home(){unsel();st.pos=0},
    end(){unsel();st.pos=len(st.cur)},
    bs(){
      if(st.pos){
        if(!st.changed){st.changed=true;st.base=st.rows[st.cur]}
        const t=st.rows[st.cur]
        st.rows[st.cur]=t.slice(0,st.pos-1)+t.slice(st.pos)
        st.pos--
        st.dirty=true
        return
      }
      if(!st.cur)return
      const a=st.rows[st.cur-1],b=st.rows[st.cur]
      if(a.length+b.length>255)return 'error'
      st.rows.splice(st.cur-1,2,st.respell??a+b)
      delete st.respell
      st.cur--
      st.pos=a.length
      st.changed=false
      st.dirty=true
      follow()
    },
    cr(){
      const t=st.rows[st.cur]
      st.rows.splice(st.cur,1,t.slice(0,st.pos),t.slice(st.pos))
      st.cur++
      st.pos=0
      st.changed=false
      st.dirty=true
      follow()
    },
    // Escape and key sequences the editor does not use clear a
    // selection.
    tab(){},ctrlK(){},
    esc:unsel,f1:unsel,backTab:unsel,del:unsel,ins:unsel,f5:unsel,altUp:unsel,
    // Save writes the draft too and leaves it a draft.
    save(){st.dirty=false},
    copy(){
      if(!commit())return 'error'
      const [lo,hi]=span()
      st.clip=st.rows.slice(lo,hi+1)
    },
    // Cut leaves the cursor at column 0 of the row after the cut, or of
    // the row before it at the end. A document is never left empty.
    cut(){
      if(!commit())return 'error'
      const [lo,hi]=span(),end=hi===last()
      st.clip=st.rows.slice(lo,hi+1)
      replace(lo,hi-lo+1,!lo&&end?['']:[])
      st.cur=end&&lo?lo-1:lo
      st.pos=0
      keep()
    },
    // Paste replaces a selection or goes before the cursor row, and
    // leaves the cursor on the first pasted row.
    paste(){
      if(!commit())return 'error'
      if(!st.clip)return
      const [lo,hi]=st.anchor===null?[st.cur,st.cur-1]:span()
      replace(lo,hi-lo+1,st.clip)
      st.cur=lo
      st.pos=Math.min(st.pos,len(lo))
      keep()
    },
    // Return on a Find prompt cut to the width rejects the reply.
    findEnd(){unsel();return 'error'},
    // Run commits, then a link error moves to column 0 of the first
    // unfinished row. On the page only the title row changes.
    run(){
      if(!commit())return 'error'
      unsel()
      st.cur=rawRow()
      assert(st.cur>=0,'run would start the program')
      st.pos=0
      if(st.cur>=st.top&&st.cur<=bottom())return 'link'
      centre()
      return 'error'
    }
  }
  let serial=null
  function screen(){
    if(serial)return serial.cell
    const {vram}=m.tec1g.state.display.tms9918.stateSnapshot(),{base}=m.tmsLayout()
    return (y,x)=>vram[base+y*cols+x]
  }
  // The title: the change mark in column 1, the name, and the keys
  // when the whole title fits the width.
  const title=()=>(st.dirty?'*':' ')+st.name+(st.name.length+1+HEADER.length<=W?HEADER:'')
  // The expected cell: its character and whether it shows reversed.
  function expected(y,x){
    if(!y)return [title().charCodeAt(x)||32,false]
    const r=st.top+y-1
    if(y>=H||r>last())return [32,false]
    const sh=r===st.cur?win(st.pos):0
    const vis=st.rows[r].replaceAll('\t',' ').slice(sh,sh+W)
    const sel=st.anchor!==null&&r>=Math.min(st.anchor,st.cur)&&r<=Math.max(st.anchor,st.cur)
    let rev=sel&&x<vis.length
    if(r===st.cur&&x===st.pos-sh)rev=!rev
    return [x<vis.length?vis.charCodeAt(x):32,rev]
  }
  function records(){
    const at=[]
    for(let p=s.TEXTBASE??word(s.WIN);p!==word(s.TEXTEND);p+=m.read(p)||2+256*m.read(p+1)+m.read(p+2)){
      at.push(p)
      assert(at.length<=st.rows.length+1,doc+' record count')
    }
    return at
  }
  function compare(){
    const cell=screen(),bad=[]
    // The cursor cell, and the reversed cells of selected rows, each
    // counted as checked.
    const cy=st.cur-st.top+1,cx=st.pos-win(st.pos)
    r.checked.compares++
    for(let y=0;y<24;y++)for(let x=0;x<cols;x++){
      const c=cell(y,x),[ch,rev]=expected(y,x)
      if(y===cy&&x===cx)r.checked.cursor++
      else if(rev)r.checked.reversed++
      if((c&127)!==ch||!!(c&128)!==rev)bad.push([y+1,x+1,String.fromCharCode(c&127),String.fromCharCode(ch),!!(c&128),rev])
    }
    // The length byte the editor keeps for each visible row.
    const lens=[]
    for(let y=1;y<H&&st.top+y-1<=last();y++){
      const got=m.read(s.PKLENS+y-1),want=len(st.top+y-1)
      if(got!==want)lens.push([y+1,got,want])
    }
    const at=records(),ix=p=>p?at.indexOf(p):null
    const model={rows:at.length,cur:ix(word(s.CURSOR)),top:ix(word(s.PKTOP)),row:m.read(s.ROW),
      pos:m.read(s.POS),shift:m.read(s.HSHIFT),anchor:ix(word(s.ANCHOR)),dirty:!!m.read(s.DIRTY)}
    const expect={rows:st.rows.length,cur:st.cur,top:st.top,row:st.cur-st.top+2,
      pos:st.pos,shift:win(st.pos),anchor:st.anchor,dirty:st.dirty}
    return {cells:bad,lens:lens.length?lens:null,model:JSON.stringify(model)===JSON.stringify(expect)?null:{model,expect}}
  }
  let seed={LIFE:1,BOUNCE:2,NEAR:3,TEST:4,LONGNAME:5,RUNS:6}[doc]
  const rnd=n=>((seed=(seed*1103515245+12345)%2147483648)>>16)%n
  const r={keys:0,counts:{},scrolls:0,windows:0,paints:0,commits:0,errors:0,links:0,stopped:0,spoiled:0,taps:{},failures:[],
    checked:{compares:0,cursor:0,reversed:0}}
  const history=[]
  // The text of rows 2 to the height, without reverse video.
  const pageText=()=>{const cell=screen();let t='';for(let y=1;y<H;y++)for(let x=0;x<cols;x++)t+=String.fromCharCode(cell(y,x)&127);return t}
  // Keys that leave the preferred column.
  const vertical=new Set(['up','down','shiftUp','shiftDown','pgUp','pgDn','tab','ctrlK'])
  // Keys that never paint the page, and those that do nothing at all.
  const quiet=new Set(['up','down','shiftUp','shiftDown','left','right','home','end','esc','f1','backTab','del','ins','f5','altUp',
    'copy','save','bs','cr','tab','ctrlK','findEnd'])
  // The message on the title row, read before it is dismissed.
  let message=null
  e.opt.message=()=>{message=String.fromCharCode(...Array.from({length:cols},(_,x)=>m.cell(0,x)&127)).trim()}
  // A paint of the page is a failure where the page had only to change
  // in part.
  function unpainted(i,k,pages){
    if(e.rows.pages!==pages)r.failures.push({key:i,label:'page painted by '+k,keys:history.slice(-12).join(' ')})
  }
  // Apply one key to the host and the editor, then compare.
  function go(k,measure=false){
    const i=r.keys++,was={anchor:st.anchor!==null,top:st.top,shift:win(st.pos),changed:st.changed,cur:st.cur}
    const want=k in host?host[k]():type(k)
    st.want=vertical.has(k)?st.want:null
    history.push(k)
    r.counts[k.length>1?k:'char']=(r.counts[k.length>1?k:'char']??0)+1
    const shown=pageText(),writes=e.rows.writes,pages=e.rows.pages,said=m.output.length,called=e.rows.calls
    message=null
    const got=e.key(k==='save'?'\x13'+st.name+'\r':(serial?SERIAL:WALK)[k]??k,measure)
    if(want==='link'){
      if(!got.error||message!==LINK[1])r.failures.push({key:i,label:'link on the page',title:message})
      unpainted(i,'a link error',pages)
      r.links++
    }else if(!!got.error!==(want==='error'))
      r.failures.push({key:i,label:'error',want:want==='error',got:!!got.error,keys:history.slice(-12).join(' ')})
    // An error drops the preferred column.
    if(want==='error'){r.errors++;st.want=null}
    if(was.changed&&!st.changed&&want!=='error')r.commits++
    if(Math.abs(st.top-was.top)===1)r.scrolls++
    if(win(st.pos)!==was.shift)r.windows++
    if(e.rows.pages!==pages)r.paints++
    // Nothing but a page key, a move to an end, cut, paste, or a key that
    // replaces a selection paints the page. A message leaves it alone.
    if(quiet.has(k)&&!(was.anchor&&(k==='cr'||k==='bs'))||k==='paste'&&!st.clip||want==='error'&&st.top===was.top)unpainted(i,k,pages)
    if((k==='tab'||k==='ctrlK')&&(m.output.length!==said||e.rows.calls!==called||m.read(s.CHANGED)!==+st.changed))
      r.failures.push({key:i,label:'an unused key did something',k})
    settle(i)
    // With the row write in use, text on the page changes only with
    // a TN_ROW call that writes cells.
    if(rowWrite&&!e.opt.refuse&&!serial&&pageText()!==shown&&e.rows.writes===writes)
      r.failures.push({key:i,label:'page text changed without TN_ROW',keys:history.slice(-12).join(' ')})
    if(r.failures.length>=4)throw Error('screen walk '+doc+': '+JSON.stringify(r.failures))
    return got
  }
  // The cursor appears at the next poll for a key.
  function settle(i){
    e.run(()=>e.idle(),1e8,'idle')
    e.run(()=>here('RAWPOLL'),1e8,'poll')
    e.run(()=>e.idle(),1e8,'idle')
    if(serial){serial.feed(m.serial.slice(serial.at));serial.at=m.serial.length}
    const c=compare()
    if(c.cells.length||c.lens||c.model)
      r.failures.push({key:i,keys:history.slice(-12).join(' '),...c,cells:c.cells.slice(0,6),count:c.cells.length})
  }
  // Fill row y of the displayed table with reversed marks, through the
  // VDP's own ports, between two instructions of a caller that sets its
  // address again before it writes.
  function spoil(y){
    const vdp=m.tec1g.state.display.tms9918,{base}=m.tmsLayout(),p=base+y*cols
    vdp.writeControl(p&255)
    vdp.writeControl(p>>8&0x3f|0x40)
    for(let x=0;x<cols;x++)vdp.writeData(163)
  }
  // Hold a matrix key down for 40 ms whether or not it is polled.
  function press(k){
    if(typeof k==='string')m.enqueueInput(k,'matrix')
    else m.enqueueKey(...k)
    m.pumpInput()
    const {combo,mod}=m.pending.pop()
    return ()=>{
      m.tec1g.applyMatrixKey(combo.row,combo.col,false)
      if(mod!==undefined)m.tec1g.applyMatrixKey(0,mod,false)
    }
  }
  const pass=(n,stop=()=>false)=>{const at=m.cycles+n;e.run(()=>m.cycles>=at||stop(),n+1e6,'hold')}
  // Tap keys 80 ms apart while the page painted by k1 has reached a
  // row. The first must stop the paint, all must be handled in order
  // and the page must finish from the model.
  // A press shorter than a row can fall between two looks. A row takes
  // up to 15 ms with TN_ROW and 54 ms through function 6, so a press
  // lasts 40 ms, or 60 ms with TN_ROW refused.
  function during(k1,ks,row){
    const i=r.keys++
    const act=k=>{
      const want=k in host?host[k]():type(k)
      assert.notEqual(want,'error')
      st.want=vertical.has(k)?st.want:null
      history.push(k)
    }
    history.push('during row '+row+':')
    act(k1)
    e.send(WALK[k1])
    let idle=false
    e.run(()=>(here('POTHER')&&!m.pending.length&&m.read(s.PROW)>=row)||(idle=!m.pending.length&&e.idle()),1e8,'paint')
    if(idle)return settle(i)
    let hit=null
    const at=m.read(s.PROW)
    // Spoil every row the stopped paint has yet to draw, but the cursor's,
    // which is always current. They must all be drawn after the key.
    const stopped=()=>{
      if(hit!==null||m.pc!==s.PKEY)return
      hit=m.read(s.STALE)
      const own=m.read(s.ROW)
      for(let y=hit;y<=H;y++)if(y!==own){spoil(y-1);r.spoiled++}
    }
    for(const k of ks){
      act(k)
      const up=press(WALK[k]??k)
      pass(e.opt.refuse?240000:160000,()=>{stopped();return false})
      up()
      pass(160000)
    }
    if(hit===null||at<H&&hit>H)r.failures.push({key:i,label:'key did not stop the paint',at,hit,longest:e.rows.longest,keys:history.slice(-6).join(' ')})
    if(hit<=H)r.stopped++
    settle(i)
    if(r.failures.length>=4)throw Error('screen walk '+doc+': '+JSON.stringify(r.failures))
  }
  // Search as the editor does: from the cursor, then later rows, then
  // from the first row to the cursor's.
  function search(needle){
    const n=st.rows.length
    for(let i=0;i<=n;i++){
      const j=(st.cur+i)%n,at=st.rows[j].indexOf(needle,i?0:st.pos)
      if(at>=0)return [j,at]
    }
    return null
  }
  // Find NEEDLE, or put TEXT in its place, from the Return that ends the
  // prompt. The page is painted only for a row that is not on it.
  function found(needle,text=null){
    commit();unsel()
    const got=search(needle)
    if(got){
      st.cur=got[0]
      if(text!==null){
        const t=st.rows[st.cur]
        replace(st.cur,1,[t.slice(0,got[1])+text+t.slice(got[1]+needle.length)])
      }
      st.pos=got[1]+(text??needle).length
      keep()
    }
    st.want=null
    history.push((text===null?'find ':'replace ')+needle)
    return got
  }
  function find(needle,text=null){
    const top=st.top,got=found(needle,text),i=r.keys++
    e.key(text===null?K.find:'\x14');e.key(needle)
    if(text!==null){e.key('\r');e.key(text)}
    const pages=e.rows.pages
    message=null
    const res=e.key('\r')
    if(got?res.error:message!=='No match')r.failures.push({key:i,label:'find '+needle,want:!!got,message})
    if(st.top===top)unpainted(i,'find',pages)
    r.counts.find=(r.counts.find??0)+1
    settle(i)
  }
  // A replacement too long for the memory left changes nothing but the
  // selection it clears. Rows selected before it lose their marks.
  function replaceFails(needle,text){
    const i=r.keys++
    unsel();st.want=null
    history.push('replace '+needle+' fails')
    e.key('\x14');e.key(needle);e.key('\r');e.key(text)
    message=null
    const res=e.key('\r')
    if(!res.error||message!=='Out of memory')r.failures.push({key:i,label:'replacement fitted',message})
    settle(i)
  }
  // Finds and replacements on the page and off it, from a shifted row,
  // with a selection and with a key changed first.
  function finds(){
    const head=i=>/^\d+ [A-Za-z]*/.exec(st.rows[i])?.[0]
    const first=(a,b)=>{const i=row(a,b);assert(i>=0,doc+' row to find');return head(i)}
    const row=(a,b)=>{for(let i=a;i<b;i++)if(st.rows[i]&&head(i)?.length>3)return i;return -1}
    const on=row(st.top+3,Math.min(bottom(),last()))
    if(on>=0){
      find(head(on));go('home')
      const h=head(on)
      find(h,h+' ');find(h+' ',h);find('QZQZ')
      go('end');find(head(on))
    }
    rep('shiftDown',2);find(first(st.top,last()+1))
    rep('shiftUp',2);const s=first(st.top,last()+1);find(s,s)
    const off=bottom()+4<last()?row(bottom()+3,last()):row(0,st.top)
    if(off>=0){
      find(head(off));go('home');find(head(off),head(off))
      // Above the page, where a replacement moves the top row.
      const up=row(0,st.top)
      if(up>=0){go('home');find(head(up),head(up))}
      rep('down',H);go('home')
      const again=row(0,st.top)
      if(again>=0)find(head(again))
    }
  }
  // Shift steps on the page, back over the anchor, past both page edges
  // and back to an anchor off the page, from a shifted row and to a
  // plain step, a crossing and a move within the row.
  function shifts(){
    const k=()=>Math.min(4,Math.max(1,last()-st.cur))
    rep('shiftDown',3);rep('shiftUp',5);rep('shiftDown',4);go('down')
    rep('shiftUp',3);rep('shiftDown',1);go('up')
    go('end');rep('shiftDown',2);go('left');rep('shiftUp',2);go('right')
    go('end');rep('shiftUp',2);go('home');rep('shiftDown',2);go('home');go('left')
    rep('shiftDown',H+2);rep('shiftUp',H+5);rep('shiftDown',3);go('esc')
    rep('shiftUp',H+2);rep('shiftDown',H+5);go('tab');go('copy');go('up')
    // At either end of the document a step only sets the anchor.
    toRow(0);rep('shiftUp',2);go('shiftDown');go('shiftUp');go('up')
    toRow(last());rep('shiftDown',2);go('shiftUp');go('shiftDown');go('down')
  }
  // Unused control keys on a clean and a changed row and in a selection.
  // Up and Down keep the preferred column across them.
  function unused(){
    go('end');go('down');go('tab');go('up');go('ctrlK');go('down')
    go('end')
    const c=zone(st.cur)
    if(c){toCol(c[1]);go('x');go('tab');go('ctrlK');go('bs')}
    go('copy');go('shiftUp');go('tab');go('copy');go('ctrlK');go('esc')
  }
  // Tap TAP for 20 ms at one moment after another of the work that k1
  // starts. A tap held across a whole look for a key must be handled
  // after the work, and one that no look overlaps is lost. setup puts
  // the document back. The longest time between looks is recorded.
  function taps(name,setup,k1,tap,model,count=10){
    const t=r.taps[name]={held:0,lost:0,gap:0}
    for(let n=0;n<count;n++){
      setup()
      const i=r.keys++
      e.rows.watch=true
      history.push('tap '+tap+' '+n+' in '+name)
      model()
      e.send(k1)
      e.run(()=>m.pc===s.EDKEY+6,1e8,'work')
      const from=m.cycles
      // The key that starts the work is let go at once.
      for(const p of m.pending.splice(0)){
        m.tec1g.applyMatrixKey(p.combo.row,p.combo.col,false)
        if(p.mod!==undefined)m.tec1g.applyMatrixKey(0,p.mod,false)
      }
      pass(20000+n*48000)
      const down=m.cycles,up=press(WALK[tap])
      let took=false
      pass(80000,()=>{if(here('EDARROW'))took=true})
      up()
      const over=m.cycles,looks=e.rows.looks,a=looks.findIndex(c=>c>=down),before=looks.at(a<0?-1:a-1)
      // A look takes under 6,000 cycles, or more where it reads the key.
      const held=a>=0&&looks[a]<over-6000,part=a>=0&&!held&&looks[a]<over||a&&before>down-6000
      // The work ends at the first wait for a key, where a kept one is
      // still to be read.
      e.run(()=>{if(here('EDARROW'))took=true;return !m.pending.length&&e.idle()},1e9,'work after a tap')
      pass(400000,()=>{if(here('EDARROW'))took=true})
      e.run(()=>e.idle(),1e9,'tap')
      if(held&&!took||!held&&!part&&took)r.failures.push({key:i,label:'tap in '+name,n,held,took})
      e.rows.watch=false
      if(took)host[tap]()
      st.want=null
      t[took?'held':'lost']++
      const work=looks.filter(c=>c>=from&&c<=over)
      for(let j=1;j<work.length;j++)t.gap=Math.max(t.gap,work[j]-work[j-1])
      settle(i)
      if(r.failures.length>=4)throw Error('screen walk '+doc+': '+JSON.stringify(r.failures))
    }
    if(!t.held)r.failures.push({label:'no tap reached '+name})
  }
  function tapping(){
    const z=i=>{const c=zone(i);return !!c&&c[1]>c[0]}
    const from=Math.min(last()-4,H-8)
    const edited=()=>{toRow(from);while(!z(st.cur))go('up');toCol(zone(st.cur)[1]);go('x')}
    taps('commit',edited,WALK.down,'home',()=>{host.down()})
    const splitAt=()=>{toRow(from);while(!z(st.cur))go('up');toCol(zone(st.cur)[0]);go('cr')}
    taps('join',splitAt,WALK.bs,'home',()=>{host.bs()})
    toRow(1);go('home');rep('shiftDown',Math.min(9,last()-2));go('copy');go('esc')
    const n=st.clip.length
    let once=0
    taps('paste',()=>{if(once++){rep('shiftDown',n-1);go('cut');go('home')}},WALK.paste,'end',()=>{host.paste()})
    rep('shiftDown',n-1);go('cut');go('home')
    // A Find that ends on the row before the cursor's reads every other.
    let r0=Math.min(last(),from+1)
    while(!/^\d+ [A-Za-z]{2}/.test(st.rows[r0-1]))r0--
    const text=/^\d+ [A-Za-z]+/.exec(st.rows[r0-1])[0]
    taps('find',()=>{toRow(r0);go('home');e.key(K.find);e.key(text)},'\r','home',()=>{found(text)})
  }
  // Keys the editor does not use at a prompt type nothing there.
  function prompts(){
    const entry=label=>{
      for(const k of [K.f1,'\x1b[3~',K.up,K.backTab]){
        e.send(k)
        e.run(()=>!m.pending.length&&here('EDKEY'),1e8,'prompt')
        pass(400000)
        if(m.read(s.INBUF+1))r.failures.push({label:'typed at '+label,key:String(k),n:m.read(s.INBUF+1)})
      }
    }
    const at=k=>{e.send(k);e.run(()=>!m.pending.length&&here('EDKEY'),1e8,'prompt')}
    at(K.find);entry('Find')
    st.want=null;unsel()
    e.key('\r');settle('find prompt')
    at('\x14');entry('Replace')
    at('qzq\r');entry('With')
    const res=e.key('\r')
    if(!res.error)r.failures.push({label:'replace found qzq'})
    settle('with prompt')
    at('\x13');entry('Save')
    e.key('\r');settle('save prompt')
  }
  // Return and join in the middle and at both ends of the cursor row.
  function splits(){
    const z=zone(st.cur)
    for(const c of [...z?[z[0]+(z[1]-z[0]>>1)]:[],0,len(st.cur)]){
      toCol(c);go('cr')
      go('bs')
    }
  }
  const rep=(k,n)=>{for(let i=0;i<n;i++)go(k)}
  // Joining 900 A=AB and CD gives a name of four letters, which the
  // commit shortens to AB. The joined row must show that at once.
  function joinNames(top=false){
    go('end');go('cr')
    for(const c of '900 A=AB')go(c)
    go('cr')
    for(const c of 'CD')go(c)
    go('home')
    if(top){
      const row=st.cur
      rep('down',H);while(st.cur>st.top)go('up')
      while(st.cur>row)go('up')
      assert(st.cur===row&&st.top===row,doc+' join on the top row')
    }
    st.respell='900 A=AB'
    go('bs')
    if(st.rows[st.cur]!=='900 A=AB')r.failures.push({label:'respelling join'})
    rep('bs',9)
  }
  // Columns where typing keeps the row's spelling: REM text or the
  // inside of the first string. Raw rows keep all their text.
  function zone(i){
    const t=st.rows[i]
    if(!/^\d/.test(t))return [0,t.length]
    const rem=/^\d+ REM /.exec(t)
    if(rem)return [rem[0].length,t.length]
    const q=t.indexOf('"'),q2=t.indexOf('"',q+1)
    return q<0||q2<0?null:[q+1,q2]
  }
  function toCol(c){
    if(c<=len(st.cur)>>1){go('home');rep('right',c)}
    else{go('end');rep('left',len(st.cur)-c)}
  }
  // Type inside the zone, then rub some of it out.
  function edit(n=3+rnd(6),text='ab cd'){
    const [a,b]=zone(st.cur)
    toCol(a+rnd(b-a+1))
    for(let i=0;i<n;i++)go(text[i%text.length])
    for(let i=rnd(n);i>0&&st.pos>zone(st.cur)[0];i--)go('bs')
  }
  const toRow=t=>{while(st.cur<t)go('down');while(st.cur>t)go('up')}
  // Reach the bottom or top page row, scrolling until test holds.
  function atBottom(test){
    while(st.cur<Math.min(bottom(),last()))go('down')
    while(!test(st.cur)&&st.cur<last())go('down')
    assert(test(st.cur)&&st.cur===bottom(),doc+' bottom row')
  }
  function atTop(test){
    while(st.cur>st.top)go('up')
    while(!test(st.cur)&&st.cur>0)go('up')
    assert(test(st.cur)&&st.cur===st.top,doc+' top row '+st.cur+' '+st.top+' '+JSON.stringify(st.rows[st.cur]))
  }
  // A row in the middle of the page passing test, if any.
  function mid(test){
    for(let t=st.top+2;t<=Math.min(bottom()-4,last());t++)if(test(t)){toRow(t);return true}
    return false
  }
  function moves(n){
    while(n>0){
      const k=['down','down','up','up','right','left','home','end'][rnd(8)]
      const c=k==='home'||k==='end'?1:k==='right'||k==='left'?1+rnd(60):1+rnd(30)
      rep(k,Math.min(c,n))
      n-=c
    }
  }
  const isRem=i=>/^\d+ REM /.test(st.rows[i])
  const hasZone=i=>!!zone(i)
  const zone2=i=>{const z=zone(i);return !!z&&z[1]-z[0]>=2}
  // A two-letter name: a letter typed after it is dropped by the commit.
  const NAME=/\b[a-z]{2}%/
  function respell(leave){
    const was=st.rows[st.cur]
    toCol(NAME.exec(was).index+2)
    go('q')
    st.respell=was
    go(leave)
  }
  // A Find prompt and its reply stay on the title row, cut to the
  // width. A reply longer than the room left is rejected.
  function promptCut(){
    assert(!st.changed)
    e.send(K.find)
    e.send('q'.repeat(W+8))
    e.run(()=>!m.pending.length&&here('EDKEY'),1.5e9,'find prompt')
    const head=String.fromCharCode(...Array.from({length:cols},(_,x)=>m.cell(0,x)&127))
    const want=('Find: '+'q'.repeat(W-6)).padEnd(cols)
    const below=compare().cells.filter(([y,,got,ch])=>y>1&&got!==ch)
    if(head!==want||below.length)r.failures.push({label:'prompt cut',head,want,below:below.slice(0,6)})
    go('findEnd')
  }

  // The cursor appears at the first poll for a key.
  e.run(()=>here('RAWPOLL'),1e8,'poll')
  e.run(()=>e.idle(),1e8,'idle')
  const first=compare()
  if(first.cells.length||first.lens||first.model)r.failures.push({after:'open',...first,cells:first.cells.slice(0,6)})
  if(doc==='NEAR'){
    // A link error off the page recentres on the row.
    rep('down',30)
    go('run')
    // A replacement that cannot fit, with rows selected.
    for(const k of ['shiftDown','shiftUp']){
      toRow(st.top+6);go('home');rep(k,2)
      replaceFails(st.rows[st.cur].slice(0,6),'x'.repeat(W-8))
    }
    // A join too long on the top row keeps the page. Its message is
    // dismissed by an arrow key, read whole.
    atBottom(()=>true)
    rep('down',3)
    atTop(i=>i>0)
    go('home')
    e.opt.dismiss=K.up
    go('bs')
    e.opt.dismiss=' '
    // A changed row that cannot be committed at the bottom row, by
    // Down, Right at its end, Left at its start and Up.
    atBottom(()=>true)
    go('end')
    rep('x',13)
    // A key pressed while the commit fails must not dismiss the message.
    history.push('typed ahead')
    host.down();st.want=null
    let up=press(K.down)
    e.run(()=>here('PFLUSH'),1e8,'commit')
    up()
    up=press(' ')
    e.run(()=>here('PDISMISS'),1e8,'message')
    pass(4e6)
    const head=()=>String.fromCharCode(...Array.from({length:13},(_,x)=>m.cell(0,x)&127))
    if(head()!=='Out of memory')r.failures.push({label:'message dismissed by a waiting key',head:head()})
    up()
    pass(400000)
    if(head()!=='Out of memory')r.failures.push({label:'message dismissed by a release',head:head()})
    e.key(' ')
    settle('typed ahead')
    go('down')
    go('right')
    go('home')
    e.opt.dismiss=K.down
    go('left')
    e.opt.dismiss=' '
    go('up')
    rep('right',45)
  }else if(doc==='NAMES'){
    const slots=()=>m.read(s.NSLOTS)
    const live=()=>new Set(st.rows.flatMap(t=>t.match(/[A-Z]{2}\$?(?==)/g)??[])).size
    // Rename row i's numeric name to C and the letter n.
    const rename=(i,n)=>{toRow(i);toCol(st.rows[i].indexOf('='));go('bs');go(n)}
    // Commits leave unused names until Run reclaims them.
    rename(0,'K');go('down')
    rename(1,'L');go('down')
    r.names={beforeRun:slots(),live:live()}
    go('run')
    r.names.afterRun=slots()
    if(!(r.names.beforeRun>r.names.live&&r.names.afterRun===r.names.live))
      r.failures.push({label:'names reclaimed by Run',...r.names})
    // Renames until a commit fits only after the sweep.
    r.swept=[]
    for(const n of 'MNOPQRST'){
      const before=slots()
      rename(2,n)
      const res=go('down',true)
      if(res.pkSweep.calls)r.swept.push({name:'C'+n,slots:[before,slots()],cycles:res.cycles,sweep:res.pkSweep.cycles})
    }
    if(!r.swept.length)r.failures.push({label:'no commit needed the sweep'})
    // A long name commits as its first two letters.
    toRow(3)
    const was=st.rows[3]
    toCol(was.indexOf('='))
    for(const c of 'XYZ')go(c)
    st.respell=was
    go('down')
    // Growth no sweep makes room for fails and keeps the draft.
    toRow(4)
    toCol(len(4)-1)
    rep('q',60)
    st.fail=true
    go('down')
    go('up')
    st.fail=false
    rep('bs',60)
    go('down')
  }else if(doc==='TEST'||doc==='LONGNAME'){
    // A document shorter than the page.
    rep('down',3);rep('up',3);go('end');go('right');go('left');go('home')
    go('pgDn');go('pgUp');go('pgDn')
    // Return at the end of the first row from a clean document, then
    // a raw row typed into it and committed.
    go('pgUp');go('end');go('cr')
    for(const c of 'ab cd')go(c)
    go('bs');go('down');go('up')
    // First changes after a save: typing, then Return on the last row.
    go('save');go('end');go('x');go('down')
    go('save');rep('down',3);go('end');go('cr');go('q');go('q');go('up')
    // Selections cleared by Escape, F1 and Shift-Tab. Escape drops the
    // preferred column.
    go('home');rep('shiftUp',2);go('esc');go('down')
    go('end');go('shiftDown');go('f1');go('up');go('shiftUp');go('backTab')
    // Cut, paste, copy, and a cut of every row.
    go('pgUp');go('down');go('shiftDown');go('cut');go('paste');go('paste')
    go('up');go('copy');rep('down',2);go('paste')
    go('pgUp');rep('shiftDown',12);go('cut');go('paste')
    go('end');go('down');go('esc')
    promptCut()
    prompts()
    go('pgDn');go('pgUp')
    unused();shifts();finds()
    toRow(1);joinNames();toRow(last());joinNames()
    // Return and join on the first, a middle and the last row.
    toRow(0);splits();toRow(last()>>1);splits();toRow(last());splits()
    moves(40)
    // Keys during a paint of a page the document does not fill.
    toRow(0)
    for(const k of ['down','cr','x','pgDn'])for(const row of [3,4]){rep('shiftDown',2);during('home',[k],row);go('home');toRow(0);during('pgDn',[k],row);go('home');toRow(0)}
  }else if(doc!=='RUNS'){
    // First changes from a clean document and after each save: typing
    // on the top row, typing and Backspace on the bottom row, Return on
    // the bottom row, Return and a join on the top row.
    rep('down',H+5)
    atTop(i=>i>0&&hasZone(i));edit();go('up')
    go('save')
    atBottom(hasZone);edit();go('down')
    go('save')
    atBottom(()=>true);go('end');go('cr')
    go('save')
    atBottom(zone2);toCol(zone(st.cur)[1]);go('bs');go('down')
    go('save')
    atTop(i=>i>0);go('home');go('cr');go('bs')
    go('save')
    atTop(i=>i>0&&isRem(i-1));go('home');go('bs')
    // Respelling commits on the top and bottom rows.
    rep('up',2*H)
    atBottom(i=>NAME.test(st.rows[i]));respell('down')
    rep('down',H)
    atTop(i=>i>0&&NAME.test(st.rows[i]));respell('up')
    // Page keys, also leaving a changed row and reaching both ends.
    rep('pgDn',3);rep('pgUp',2);go('pgDn');rep('down',3);go('pgUp')
    assert(mid(hasZone),doc+' middle row');edit();go('pgDn')
    rep('pgDn',8);rep('pgUp',12)
    rep('down',40);rep('up',45);rep('down',20);go('end');rep('down',30);rep('up',30);go('home')
    moves(150)
    // Leaving a changed row in the middle of the page.
    assert(mid(hasZone),doc+' middle row');edit();go('down')
    assert(mid(hasZone),doc+' middle row');edit();go('up')
    // At the page edges: Down and Right at the end of the bottom row,
    // Up and Left at the start of the top row.
    atBottom(hasZone);edit();go('down')
    atBottom(hasZone);edit();go('end');go('right')
    atTop(i=>i>0&&hasZone(i));edit();go('up')
    atTop(i=>i>0&&hasZone(i));edit();go('home');go('left')
    // Commits that grow, shrink and keep a row's length at the top,
    // middle and bottom of the page.
    const sizes=(leave,back)=>{
      for(const keys of [['a','b','c'],['bs','bs'],['k','bs']]){
        toCol(zone(st.cur)[1])
        for(const k of keys)go(k)
        go(leave);go(back)
      }
    }
    atTop(i=>i>0&&zone2(i));sizes('down','up')
    assert(mid(zone2),doc+' middle row');sizes('down','up')
    atBottom(zone2);sizes('up','down')
    moves(60)
    // Return on the bottom row scrolls; a join puts the rows back.
    atBottom(hasZone);edit();go('end');go('cr');go('bs')
    // Return in the middle, an unfinished row and a link error on
    // the page, its message dismissed by Down. Empty the row, commit
    // it and join the next row to it.
    assert(mid(hasZone),doc+' middle row')
    go('end');go('cr');go('q');go('q');go('up');go('up')
    e.opt.dismiss=K.down
    go('run')
    e.opt.dismiss=' '
    go('end');go('bs');go('bs');go('down');go('home');go('bs')
    // Joins into a REM row, in the middle and on the top row.
    if(mid(i=>i>0&&isRem(i-1))){go('home');go('bs')}
    rep('down',H)
    atTop(i=>i>0&&isRem(i-1));go('home');go('bs')
    // Return and join at the top, middle and bottom of the page.
    rep('down',2*H);atTop(i=>i>0&&zone2(i));splits()
    assert(mid(zone2),doc+' middle row');splits()
    rep('up',2*H);atBottom(zone2);splits()
    // Selections cleared by Escape, F1 and Shift-Tab, which also drop
    // the preferred column. Shift selections across both page edges,
    // one with its anchor scrolled off the page.
    assert(mid(()=>true));rep('shiftDown',3);go('esc');go('down')
    rep('shiftUp',2);go('f1');go('down');rep('shiftDown',2);go('backTab');go('esc')
    atBottom(()=>true);go('end');rep('shiftDown',3);go('esc');go('up')
    assert(mid(()=>true));rep('shiftDown',H+3);go('esc')
    atTop(i=>i>0);rep('shiftUp',3);go('up');rep('shiftDown',2);go('f1')
    // Cut and paste in the middle, a paste replacing a selection, a
    // copy, and a cut at each page edge and at the end.
    assert(mid(()=>true));rep('shiftDown',2);go('cut');rep('down',4);go('paste')
    go('up');go('paste');go('shiftDown');go('paste')
    go('copy');rep('up',3);go('paste')
    atTop(i=>i>1);rep('shiftUp',2);go('cut');go('paste')
    atBottom(()=>true);rep('shiftDown',2);go('cut');go('paste')
    rep('pgDn',12);go('shiftUp');go('cut');go('paste')
    moves(60)
    // Unknown sequences with parameters clear a selection and drop the
    // preferred column.
    rep('pgUp',12);rep('down',6)
    for(const k of ['del','ins','f5','altUp']){go('end');rep('shiftDown',2);go(k);go('down');go('up')}
    prompts()
    // Shift steps, unused keys, Find and Replace, and taps in long work.
    toRow(H+3);unused();shifts()
    toRow(last()>>1);finds()
    toRow(last()>>1);shifts()
    toRow(last()-H);joinNames(true);toRow(st.top+4);joinNames()
    tapping()
    rep('pgUp',12);rep('down',6)
    // Keys tapped during a page paint, from each part of the page.
    for(const row of [3,8,15,H-1,H])for(const k of ['down','up','cr','x','shiftDown','pgDn','pgUp','right']){
      toRow(Math.min(last()-1,st.top+2+rnd(H-6)))
      during(rnd(2)?'pgDn':'pgUp',k==='x'?['x','y','z']:[k],row)
      if(k==='x')rep('bs',3)
      if(k==='cr')go('bs')
      if(k==='shiftDown')go('esc')
    }
    // A scroll and a join during a paint, at the page edges.
    rep('pgUp',12);atBottom(()=>true);during('pgDn',['down'],6);during('pgDn',['cr'],9)
    rep('pgDn',2);while(st.cur>st.top)go('up')
    during('pgUp',['up'],6);during('pgUp',['cr'],12)
    // Joins during a paint, on the top row and others the page key lands
    // on. A name running into the next line number would be respelled, so
    // join only after a closing quote or bracket.
    const joins=i=>i>0&&len(i-1)+len(i)<=255&&/[")]$/.test(st.rows[i-1])
    const land=(d,i)=>d>0?Math.min(last(),i+H-2):Math.max(0,i-(H-2))
    // With top set the join starts from the top row: come up to it from
    // a page below.
    const join=(row,from,top)=>{
      for(const d of [1,-1])for(let i=0;i<=last();i++)if(joins(land(d,i))&&from(i,d)){
        if(top)toRow(Math.min(last(),i+H-1))
        toRow(i);go('home')
        if(top&&i!==st.top)continue
        during(d>0?'pgDn':'pgUp',['bs'],row)
        go('cr')
        return
      }
      assert(false,doc+' join row '+row+' of '+st.rows.map((t,i)=>joins(i)?i:'').filter(String)+' in '+st.rows.length)
    }
    rep('pgUp',12)
    join(7,()=>true,true);join(5,()=>true);join(H-1,(i,d)=>d<0)
    // Escape redraws the selected rows alone, and a key stops that too.
    // Escape while the page is stale draws the whole page.
    rep('pgUp',12);rep('down',3);rep('shiftDown',9);during('f1',['x'],7);go('bs')
    rep('shiftDown',9);during('f1',['cr'],8);go('bs')
    // So do keys that set new bounds before the old rows are redrawn.
    for(const k of ['shiftDown','shiftUp','copy']){
      rep('pgUp',12);rep('down',3);rep('shiftDown',Math.min(H-6,last()-5));during('f1',[k],6);go('esc')
    }
    rep('shiftUp',2);during('shiftUp',['f1'],5)
  }
  if(doc==='RUNS'){
    // Run the program, then return to the page. The program leaves
    // reverse video on, and may also redirect the console.
    const start=()=>{
      history.push('runs')
      commit();unsel();st.want=null;centre()
      e.send('\x12')
      e.run(()=>here('RUNSTART'),1e8,'run')
    }
    const back=()=>{e.send(' ');e.run(()=>here('PSHOW'),1e8,'return')}
    const paused=()=>e.run(()=>!m.pending.length&&e.idle(),1e8,'pause')
    rep('down',30)
    start();paused();back();settle('reverse left on')
    rep('down',3);go('pgUp');go('x');go('bs')
    if(rowWrite){
      // TN_ROW refused from here on, as if the VDP were claimed.
      start();e.opt.refuse=true;paused();back();settle('refused after Run')
      if(m.read(s.ROWON))r.failures.push({label:'row write on after a refusal'})
      go('pgDn');rep('down',12);go('end');go('cr');go('bs');go('pgUp')
      start();e.opt.refuse=false;paused();back();settle('row write back')
      if(!m.read(s.ROWON))r.failures.push({label:'row write not found again'})
      e.rows.refused=0
    }
    toRow(20)
    // The program selects the serial console in the IOBYTE.
    start()
    for(const p of m.pending.splice(0))m.tec1g.applyMatrixKey(p.combo.row,p.combo.col,false)
    m.tec1g.applyMatrixKey(0,1,false)
    m.write(3,m.read(3)&0xfc)
    e.opt.via='serial'
    paused()
    assert.equal(m.consoleDisplay(),'serial')
    serial=Object.assign(terminal(cols,H),{at:m.serial.length})
    back();settle('serial after Run')
    if(m.read(s.ROWON))r.failures.push({label:'row write on for serial'})
    rep('down',3);go('pgDn');go('end');go('cr');go('bs');rep('down',9);go('pgUp')
    go('home');rep('shiftDown',3);go('del');rep('up',14);go('x');go('bs')
    r.serial=m.serial.length
    r.keysAll=r.keys
    return r
  }
  // The document holds what the host holds.
  const at=records()
  const text=at.map(p=>p===word(s.CURSOR)&&m.read(s.CHANGED)?cursorRow(m,s):expandAt(m,s,p))
  if(JSON.stringify(text)!==JSON.stringify(st.rows))
    r.failures.push({label:'document',rows:text.length,want:st.rows.length,
      first:text.findIndex((t,i)=>t!==st.rows[i])})
  // Save writes the same rows, the draft included.
  if(e.key('\x13OUT.BAS\r').error)r.failures.push({label:'save failed'})
  const saved=Buffer.from(e.disk.read('OUT.BAS'))
  if(saved.subarray(0,saved.indexOf(26)).toString('latin1')!==st.rows.join('\r\n'))
    r.failures.push({label:'saved file'})
  // The back end: TN_ROW calls made, those writing cells and those
  // refused, and the editor's own flag. Each full paint asks again with
  // a call that writes no cells, and a refusal leaves function 6 until
  // the next.
  r.rowWrite=rowWrite
  r.rowCalls={...e.rows}
  for(const k of ['from','watch','looks'])delete r.rowCalls[k]
  r.rowOn=m.read(s.ROWON)
  if(rowWrite?!r.rowOn||!e.rows.writes||e.rows.refused:r.rowOn||e.rows.calls!==e.rows.refused||e.rows.refusedWrites||e.rows.refused>e.rows.shows)
    r.failures.push({label:'back end',rowWrite,rowOn:r.rowOn,...r.rowCalls})
  // Every comparison checked the cursor cell, and walks with
  // selections checked reversed cells.
  if(r.checked.cursor!==r.checked.compares||!['NEAR','NAMES'].includes(doc)&&!r.checked.reversed)
    r.failures.push({label:'cursor or reverse video unchecked',...r.checked,keys:r.keys})
  // Ctrl-Q leaves only the shell's prompt on the screen.
  e.send('\x11')
  e.run(()=>!m.pending.length&&m.ready(),3e8,'quit')
  const left=Array.from({length:H},(_,y)=>String.fromCharCode(...Array.from({length:cols},(_,x)=>m.cell(y,x)&127)).trim()).filter(Boolean)
  if(left.length!==1||!left[0].endsWith('>'))r.failures.push({label:'screen after quit',left:left.slice(0,4)})
  r.quit=left[0]
  return r
}

const report=existsSync(out)?JSON.parse(read(out)):{}
const head=execFileSync('git',['rev-parse','--short','HEAD']).toString().trim()
report.images={release:{bytes:eds.release.com.length,sha256:pinned,source:'BASE.COM pinned in Tecos test/inputs.json (basec 74da77f)'},
  packed:{bytes:eds.packed.com.length,sha256:hash(eds.packed.com),source:'build/packed.com at token-program '+head}}
// The Tecos media the run booted, and whether TN_ROW was refused.
const media=n=>read(process.argv[2]+'/dist/'+n)
report.media={rom:hash(media('tecos.rom')),starter:hash(media('starter.img')),
  abi:media('tecos.rom')[6]+'.'+media('tecos.rom')[7],fallback:FALLBACK}
report.method=[
  'Cycles run from the edKey return that hands the editor its key to its next entry to edKey at the top of its stack. Later bytes of an escape sequence are read inside that span. 4,000 cycles are 1 ms.',
  'Keys are matrix presses as on the board: arrows are keys 3 to 6, Fn with an arrow gives PgUp, PgDn, Home and End, Shift-Down is Shift with key 4. The card ROM gives a plain arrow for Ctrl with an arrow, so the move to the bottom types ESC [ 1 ; 5 C.',
  'calls and bytes count BDOS entries by function. Function 6 with E of FDh or above is counted under polls. Function 9 bytes exclude the dollar. conout counts bytes reaching the BIOS and clears counts ESC [ 2 J. calls.row and bytes.row count TN_ROW calls through TEC_SVC and the cells they pass. With --fallback every TN_ROW call returns TN_ENODV with carry, as on the serial terminal.',
  'pkExpand, pkSweep, pIndex, pPrior and pMove give calls and the cycles of outermost calls. pIndex rebuilds are entries with the index marked stale. priors lists each pPrior call. move is the cycles spent between pSwapTo and pFlush, which held the three pFlip reversals before increment 4, plus pMove. grew is the change in TextEnd, the encoded length difference.',
  'rawPoll gives the calls and cycles spent looking for a key inside the span: once a row in a page paint, and while an escape sequence is read. look gives those of pLook, which asks function 11 during a commit, a copy, a cut, a paste and a Find.',
  'commit leaves the row after typeFirst, typeEnd, typeMid and backMid, so it holds two more characters. commitLonger types one character at the middle column and leaves the row, commitShorter rubs it out and leaves it, and commitSame types and rubs out a character and leaves it. Each leaves by Down. ROOM is the NEAR listing with 300 bytes free, enough to stage its longest row.',
  'open runs from the entry to edLoad to the first wait for a key with the page drawn, and includes reading the card. pkStage and pkExpand give the cycles in the scanner and the expander.',
  'run measures Ctrl-R from the key to edReady, on the document as opened and after typing and rubbing out a character on the middle row and leaving it by Down.',
  'acts holds keys that need little drawing and work on several rows, on the middle row unless named. tab and ctrlK are unassigned control keys. Clean and Changed say whether the row held an edit. shiftDownFirst sets the anchor, shiftDown extends and shiftUp gives a row back. copy3 copies three rows and copy20, cut20 and paste20 take the first twenty. save, find and replace run from the Return that ends the prompt, and save includes the card. findOnPage and replaceOnPage find row 6 from the top row, and findOffPage a row near the end. dismiss runs from the key that dismisses No match. runTyped is Ctrl-R to edReady with DEFINT Q added as the first row, and runTypedEdited after typing and rubbing out one character. pages counts page paints.',
  'Right, Home, Down and Up start at column 0. Mid-row is column min(length/2, 18), inside the first window. downAgain and upAgain repeat Down and Up, so the second pPrior finds the index the first one built. downAtPageBottom and upAtPageTop are Down on the bottom row and Up on row 2, reached by plain Down and Up after the page keys.',
  'screen walks LIFE, BOUNCE, NEAR, NAMES and TEST at 40 columns, LIFE and TEST at 80 and TEST\'s rows as LONGNAME at 32, all selected with CON VDP, with seeded movement and scripted episodes: typing and Backspace, leaving a changed row in the middle and at both page edges, first changes on the top and bottom rows from a clean document and after Ctrl-S (typing, Backspace, Return and join), commits that respell a name on the top and bottom rows, commits that grow, shrink and keep a row\'s length at the top, middle and bottom of the page, Return and join, Page Up and Page Down, a link error on and off the page, error and link messages dismissed by an arrow key, Shift selection across both page edges cleared by Escape, F1 and Shift-Tab, cut, copy and paste, a Find prompt longer than the width, and failed commits near capacity. Return and join are made within and at both ends of the row on the top, middle and bottom rows of the page and on every part of TEST, and may not repaint the page. Delete, Insert, F5 and Alt-Up clear a selection, and F1, Delete, Up and Shift-Tab type nothing at the Find, With and Save prompts. During page paints keys are pressed for 40 ms, or 60 ms with TN_ROW refused, whether or not they are polled, from the moment the paint reaches a chosen row, and must stop it, be handled in order and leave the page the host expects. When a key stops a paint, the rows not yet drawn are filled with reversed marks through the display ports, so the page passes only if every one of them is drawn afterwards. stopped counts the paints a key stopped. rowCalls.longest is the most cycles from the start of drawing a page row to the next look for a key. With TN_ROW refused it is over 40 ms at 80 columns, so a shorter press can be missed. In NEAR a key pressed during a failing commit must leave its message up. RUNS runs a program that leaves reverse video on, has TN_ROW refused from the start of a second run until a third, then selects the serial console during a fourth, after which the bytes sent to the serial line are drawn by a separate VT102 model that starts full of reversed marks with a scroll region set. NAMES holds ten rows with two names each and raw rows filling memory to 60 bytes free. Its walk renames names and runs, checking that Run leaves only live names, renames until a commit succeeds only after a sweep, commits a long name as its first two letters and fails a commit no sweep can fit. Unassigned control keys are pressed on clean and changed rows and in a selection and must send nothing to the screen. Shift steps cross the page with the anchor on it and off it, in both directions, from shifted rows and at both ends of the document, and are followed by plain steps. Find and Replace run on hits on the page, below it and above it, from a selection and after an edit, and end in No match. Tab and the other unassigned keys, copy, an empty paste, Shift steps on the page, a hit on the page and a dismissed message may not paint the page. taps presses a key for 20 ms at ten moments of a commit, a join, a paste of ten rows and a Find. Each tap that spans a whole look for a key must be handled after the work, and gap is the longest time in cycles between two looks. A join whose commit respells a name must show the respelled row at once. After each walk the document and a file saved with Ctrl-S equal the host\'s rows. On a ROM at ABI 6.12 or later without --fallback, any key that changes the text of rows 2 to the height must make a TN_ROW call that writes cells, and the editor must end the walk with the row write in use. With --fallback or an earlier ROM no refused call may carry cells, and there may be at most one for each paint of the title and page. Each walk counts the cursor cells and reversed selected cells it checked and fails if any comparison missed the cursor or a walk with selections checked no reversed cell. A host model of the brief\'s contract keeps its own document, top row, cursor, column, preferred column, selection, clipboard, change mark and title from the keys alone. Width is one less than the console\'s columns and the page is rows 2 to its height, both read from Tecos. After each key every cell of the displayed VDP table and its reverse bit are compared with the host rendering, the stored length of each visible row with the host\'s row, and the editor\'s cursor, top row, row, column, window and anchor with the host\'s. Any mismatch fails the run. Typing stays inside REM text, strings and raw rows, where a commit keeps the spelling, and the document is compared with the host after the walk.',
  'The release is BASE.COM pinned in Tecos test/inputs.json, written to the BASIC volume over any BASE.COM the starter carries. Each part ran twice in fresh sessions and the results were identical.']
let failed=0
for(const part of parts){
  const [kind,doc,name,cols=40]=part.split(':')
  const fn={keys:()=>keysPart(doc,name,+cols),run:()=>runPart(doc),acts:()=>actsPart(doc,+(name??40)),open:openPart,expand:expandPart,prior:priorPart,find:findPart,defects:defectsPart,screen:()=>screenPart(doc&&[doc,+(name??40)])}[kind]
  const t=Date.now()
  try{
    const a=fn(),b=fn()
    assert.deepEqual(b,a,part+' differs between sessions')
    if(kind==='keys'){
      report.geometry??=a.geometry
      assert.deepEqual(a.geometry,report.geometry)
      delete a.geometry
      ;(report.keys??={})[doc]??={}
      report.keys[doc][name]=a
    }else if(kind==='acts')((report.acts??={})[a.geometry.cols]??={})[doc]=a
    else if(kind==='run')(report.run??={})[doc]=a
    else if(kind==='screen')report.screen={...report.screen,...a}
    else report[kind]=a
    writeFileSync(out,JSON.stringify(report,null,1)+'\n')
    console.error(part,'ok',Date.now()-t,'ms')
  }catch(e){failed++;console.error(part,'FAILED',e.stack)}
}
writeFileSync(out,JSON.stringify(report,null,1)+'\n')
process.exitCode=failed?1:0
