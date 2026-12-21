// Per-key editor latency on the emulated VDP and matrix keyboard.
// node tools/res-latency.mjs TECOS OUT.json [part ...]
// Parts: keys:DOC:EDITOR (DOC is TEST, LIFE, BOUNCE or NEAR, EDITOR
// release or packed), expand, prior, find, defects. Each part runs
// twice in fresh sessions, must match, and is merged into OUT.json.
// screen walks LIFE and BOUNCE, comparing every cell after each key
// with a host rendering of the saved source.
import assert from 'node:assert/strict'
import {readFileSync as read,writeFileSync,existsSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {execFileSync} from 'node:child_process'
import {boot,cursorRow} from './res-boot.mjs'

const [,,,out,...parts]=process.argv
const hash=b=>createHash('sha256').update(b).digest('hex')
const pinned='899f467885f2913fea1186313f545a9851d2f8cf71a4dcfcbbc426607a79ef65'
const eds={
  release:{s:JSON.parse(read('build/symbols.json')),com:read('build/BASE.COM')},
  packed:{s:JSON.parse(read('build/packed.json')),com:read('build/packed.com')}
}
assert.equal(hash(eds.release.com),pinned)
const P=eds.packed.s

// The near-capacity listing res-editor builds: 12 bytes free.
const rows=[]
let free=0xb600-P.TEXTBASE-2-12
while(free>245){rows.push('x'.repeat(200));free-=203}
rows.push('x'.repeat(free-3))
const crlf=t=>Buffer.from(t.replaceAll('\r','\r\n')+'\x1a')
const docs={TEST:Buffer.from('10 PRINT 1\r\n20 END\x1a'),NEAR:Buffer.from(rows.join('\r')+'\x1a')}

// Matrix keys: 3 up, 4 down, 5 left, 6 right. Modifiers 0 Shift,
// 1 Ctrl, 2 Fn. Fn with an arrow gives PgUp, PgDn, Home and End.
// The card's ROM gives a plain arrow for Ctrl with an arrow, so
// Ctrl-Right is typed as its xterm sequence.
const K={up:[3],down:[4],left:[5],right:[6],pgUp:[3,2],pgDn:[4,2],
  home:[5,2],end:[6,2],ctrlEnd:'\x1b[1;5C',shiftDown:[4,0],f1:[20,2],
  backTab:[9,0],find:[41,1],esc:'\x1b',bs:'\x08',cr:'\r'}
const ROUTINES=['PKEXPAND','PKSWEEP','PINDEX','PPRIOR']

function session(name,files,doc){
  const {s,com}=eds[name]
  const {m}=boot({'BASE.COM':com,...files})
  const cpu=m.cpu.cpu
  let c=null,frames=[]
  const watch=new Set([5,s.EDKEY+6,s.EDERROR,...ROUTINES.map(r=>s[r]).filter(Boolean)])
  function hook(){
    const pc=m.pc
    while(frames.length&&cpu.sp>frames.at(-1).sp){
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
    }else if(pc===s.EDERROR)c.error=true
    else if(pc!==s.EDKEY+6){
      const name=ROUTINES.find(r=>s[r]===pc),r=c.routines[name]
      r.calls++
      const stale=!m.read(s.PKINDEXV)
      if(name==='PINDEX'&&stale)r.rebuilds++
      if(!frames.some(f=>f.name===name))frames.push({name,sp:cpu.sp,at:m.cycles,stale})
    }
  }
  function run(stop,budget=1.5e9,what=''){
    const end=m.cycles+budget
    for(;;){
      if(c)hook()
      if(stop())return
      if(m.cycles>end)throw Error(name+' '+doc+' '+what+' pc='+m.pc.toString(16)+' '+m.text().slice(-200))
      m.pumpInput()
      m.step()
    }
  }
  const idle=()=>m.pc===s.EDKEY&&cpu.sp>=s.BZSTKTOP-12
  function send(k){
    if(typeof k==='string')m.enqueueInput(k,'matrix')
    else m.enqueueKey(...k)
  }
  // Deliver one key and run until the editor is back in edKey with
  // no key pending. Measure from edKey's return with the key.
  function key(k,measure=false){
    send(k)
    if(!measure){
      // An unmeasured key may leave an error waiting for a key.
      let err=false
      run(()=>{if(m.pc===s.EDERROR)err=true;return !m.pending.length&&idle()},1.5e9,String(k))
      if(err)key(' ')
      return
    }
    assert.equal(m.read(s.EDKEY+6),0xc9)
    run(()=>m.pc===s.EDKEY+6,1e8,'delivery')
    const at=m.cycles,from=m.output.length
    c={calls:{},bytes:{},polls:0,prior:[],error:false,
      routines:Object.fromEntries(ROUTINES.filter(r=>s[r]).map(r=>[r,{calls:0,cycles:0,...r==='PINDEX'?{rebuilds:0}:{}}]))}
    run(()=>m.cycles>at&&idle(),1.5e9,String(k))
    const cycles=m.cycles-at,text=m.text(from)
    const r={cycles,ms:cycles/4000,calls:c.calls,bytes:c.bytes,conout:m.output.length-from,
      clears:text.split('\x1b[2J').length-1,polls:c.polls}
    if(s.PKEXPAND){
      const {PKEXPAND:pkExpand,PKSWEEP:pkSweep,PINDEX:pIndex,PPRIOR:pPrior}=c.routines
      Object.assign(r,{pkExpand,pkSweep,pIndex,pPrior,priors:c.prior})
    }
    if(c.error)r.error=text.replace(/\x1b\[[0-9;]*[A-Za-z]/g,' ').trim().split(/\r\n/).at(-1)
    c=null;frames=[]
    run(()=>!m.pending.length&&idle(),1e8,'release')
    if(r.error)key(' ')
    return r
  }
  const word=p=>m.read(p)+256*m.read(p+1)
  // The cursor row and column as each editor holds them.
  function where(){
    if(s.DRAFT)return {text:cursorRow(m,s),col:m.read(s.POS),at:word(s.CURSOR)}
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
  return {m,s,key,where,run,idle,send,word,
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

function keysPart(doc,name){
  const n=rowsOf(doc).length
  const out={rows:n}
  for(const [pos,target] of [['top',0],['middle',n>>1],['bottom',n-1]]){
    const e=session(name,{[doc+'.BAS']:fileOf(doc)},doc)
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
    // Return to the row by its start address, which edits to this
    // row and later rows leave in place.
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
    if(row()===2&&top()!==s.TEXTBASE)sample('upAtPageTop',K.up)
    r.final=where().text.slice(0,24)
    out[pos]=r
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
  const {m,s,run,send}=e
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
  const {m,s,key}=e
  const r={rows:file.toString().split('\r').length,free:m.read(6)+256*m.read(7)-e.word(s.TEXTEND)-2,memTop:e.word(s.MEMTOP),textEnd:e.word(s.TEXTEND)}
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
    const {m,s,run,send}=e
    send(K.find)
    for(const ch of 'QZQZ\r')send(ch)
    run(()=>m.pc===s.PSEARCH,3e8,'find prompt')
    const at=m.cycles
    let ex=0,cyc=0,f=null
    run(()=>{
      if(f&&m.cpu.cpu.sp>f.sp){cyc+=m.cycles-f.at;f=null}
      if(m.pc===s.PKEXPAND&&!f){ex++;f={sp:m.cpu.cpu.sp,at:m.cycles}}
      return m.pc===s.EDERROR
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
    const {m,s,key}=e
    key(K.shiftDown)
    const before={anchor:e.word(s.ANCHOR),reverse:reverseRows(m)}
    const res=key(k,true)
    const after={anchor:e.word(s.ANCHOR),reverse:reverseRows(m)}
    const kept=after.reverse.length>0
    r[name+'-'+label]={keys:['Shift-Down',{escape:'Esc (Ctrl with the key after Z, alone)',f1:'Fn+1 (ESC O P)',backTab:'Shift-Tab (ESC [ Z)'}[label]],
      before,after,cycles:res.cycles,clears:res.clears,
      defect:after.anchor===0&&kept?'anchor cleared, reverse video left':after.anchor!==0?'selection kept':'cleared'}
  }
  return r
}

// Walk a listing with cursor keys and compare the screen after each
// key with a host rendering of the saved source. The host keeps its
// own top row, cursor, column and preferred column from the keys.
function screenPart(){
  const out={}
  for(const doc of ['LIFE','BOUNCE']){
    const e=session('packed',{[doc+'.BAS']:fileOf(doc)},doc)
    const {m,s,key,word}=e
    const W=m.read(s.WIDTH),H=m.read(s.HEIGHT),{cols}=m.tmsLayout()
    const rows=fileOf(doc).toString('latin1').split('\x1a')[0].split(/\r\n|\r|\n/)
    const last=rows.length-1,len=i=>rows[i].length
    const at=[]
    for(let p=s.TEXTBASE;p!==word(s.TEXTEND);p+=m.read(p)||2+256*m.read(p+1)+m.read(p+2)){
      at.push(p)
      assert(at.length<=rows.length,doc+' row count')
    }
    assert.equal(at.length,rows.length,doc+' rows')
    const st={top:0,cur:0,pos:0,want:null}
    const win=p=>{let x=p;while(x>=W)x-=W>>1;return p-x}
    const page=()=>{if(st.cur<st.top||st.cur>st.top+H-2)st.top=Math.max(0,st.cur-(H-1>>1))}
    const host={
      left(){st.want=null;if(st.pos)st.pos--;else if(st.cur){st.cur--;st.pos=len(st.cur);page()}},
      right(){st.want=null;if(st.pos<len(st.cur))st.pos++;else if(st.cur<last){st.cur++;st.pos=0;page()}},
      home(){st.want=null;st.pos=0},
      end(){st.want=null;st.pos=len(st.cur)},
      down(){st.want??=st.pos;if(st.cur<last&&++st.cur>st.top+H-2)st.top++;st.pos=Math.min(st.want,len(st.cur))},
      up(){st.want??=st.pos;if(st.cur&&--st.cur<st.top)st.top--;st.pos=Math.min(st.want,len(st.cur))}
    }
    const title=Array.from({length:cols},(_,x)=>m.cell(0,x))
    // VDP row y is screen row y+1. The cursor is the one reversed cell.
    function compare(){
      const sh=win(st.pos),bad=[]
      for(let y=0;y<24;y++)for(let x=0;x<cols;x++){
        const r=st.top+y-1,off=r===st.cur?sh:0
        const text=y===0||y>=H||r>last?'':rows[r].replaceAll('\t',' ').slice(off,off+W)
        const c=m.cell(y,x),want=y===0?title[x]&127:(text.charCodeAt(x)||32)
        const cursor=y===st.cur-st.top+1&&x===st.pos-sh
        if((c&127)!==want||!!(c&128)!==cursor)bad.push([y+1,x+1,String.fromCharCode(c&127),String.fromCharCode(want),cursor])
      }
      const model={top:word(s.PKTOP),cursor:word(s.CURSOR),row:m.read(s.ROW),pos:m.read(s.POS),shift:m.read(s.HSHIFT)}
      const expect={top:at[st.top],cursor:at[st.cur],row:st.cur-st.top+2,pos:st.pos,shift:sh}
      return {cells:bad,model:JSON.stringify(model)===JSON.stringify(expect)?null:{model,expect}}
    }
    // A seeded script: runs of each key, long enough to reach both
    // page edges and to cross the window on long rows.
    let seed=doc==='LIFE'?1:2
    const rnd=n=>((seed=(seed*1103515245+12345)%2147483648)>>16)%n
    // Start with both page edges and a vertical walk from the end of
    // a row, then mix.
    const script=[...Array(40).fill('down'),...Array(45).fill('up'),
      ...Array(20).fill('down'),'end',...Array(30).fill('down'),...Array(30).fill('up'),'home']
    while(script.length<500){
      const k=['down','down','up','up','right','left','home','end'][rnd(8)]
      const n=k==='home'||k==='end'?1:k==='right'||k==='left'?1+rnd(60):1+rnd(30)
      for(let i=0;i<n;i++)script.push(k)
    }
    const r={keys:script.length,counts:{},scrolls:0,windows:0,clamped:0,leftShifted:0,arrivedShifted:0,paints:0,mismatches:[]}
    // The cursor appears at the first poll for a key.
    e.run(()=>m.pc===s.RAWPOLL,1e8,'poll')
    e.run(()=>e.idle(),1e8,'idle')
    let first=compare()
    if(first.cells.length||first.model)r.mismatches.push({after:'open',...first,cells:first.cells.slice(0,8)})
    for(let i=0;i<script.length;i++){
      const k=script[i],top=st.top,cur=st.cur,sh=win(st.pos),from=m.output.length
      host[k]()
      key(K[k])
      r.counts[k]=(r.counts[k]??0)+1
      if((k==='up'||k==='down')&&st.top!==top&&Math.abs(st.top-top)===1)r.scrolls++
      if(win(st.pos)!==sh)r.windows++
      if(k==='up'||k==='down'){
        if(st.want>st.pos)r.clamped++
        if(sh&&st.cur!==cur)r.leftShifted++
        if(win(st.pos))r.arrivedShifted++
      }
      if(m.text(from).includes('\x1b[2J'))r.paints++
      const c=compare()
      if((c.cells.length||c.model)&&r.mismatches.length<5)
        r.mismatches.push({key:i,keys:script.slice(Math.max(0,i-12),i+1).join(' '),...c,cells:c.cells.slice(0,8)})
    }
    out[doc]=r
  }
  return out
}

const report=existsSync(out)?JSON.parse(read(out)):{}
const head=execFileSync('git',['rev-parse','--short','HEAD']).toString().trim()
report.images={release:{bytes:eds.release.com.length,sha256:pinned,source:'BASE.COM pinned in Tecos test/inputs.json (basec 74da77f)'},
  packed:{bytes:eds.packed.com.length,sha256:hash(eds.packed.com),source:'build/packed.com at token-program '+head}}
report.method=[
  'Cycles run from the edKey return that hands the editor its key to its next entry to edKey at the top of its stack. Later bytes of an escape sequence are read inside that span. 4,000 cycles are 1 ms.',
  'Keys are matrix presses as on the board: arrows are keys 3 to 6, Fn with an arrow gives PgUp, PgDn, Home and End, Shift-Down is Shift with key 4. The card ROM gives a plain arrow for Ctrl with an arrow, so the move to the bottom types ESC [ 1 ; 5 C.',
  'calls and bytes count BDOS entries by function. Function 6 with E of FDh or above is counted under polls. Function 9 bytes exclude the dollar. conout counts bytes reaching the BIOS and clears counts ESC [ 2 J.',
  'pkExpand, pkSweep, pIndex and pPrior give calls and the cycles of outermost calls. pIndex rebuilds are entries with the index marked stale. priors lists each pPrior call.',
  'Right, Home, Down and Up start at column 0. Mid-row is column min(length/2, 18), inside the first window. downAgain and upAgain repeat Down and Up, so the second pPrior finds the index the first one built. downAtPageBottom and upAtPageTop are Down on the bottom row and Up on row 2, reached by plain Down and Up after the page keys.',
  'screen walks LIFE and BOUNCE with a seeded script of Left, Right, Home, End, Up and Down. After each key every cell of the displayed VDP table, its reverse bit (the cursor) and the editor model (top row, cursor, row, column, window) are compared with a host rendering of the saved source from the host\'s own top row, cursor, column and preferred column.',
  'The release is BASE.COM pinned in Tecos test/inputs.json, installed over the BAZ.COM still on dist/starter.img. Each part ran twice in fresh sessions and the results were identical.']
let failed=0
for(const part of parts){
  const [kind,doc,name]=part.split(':')
  const fn={keys:()=>keysPart(doc,name),expand:expandPart,prior:priorPart,find:findPart,defects:defectsPart,screen:screenPart}[kind]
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
    }else report[kind]=a
    writeFileSync(out,JSON.stringify(report,null,1)+'\n')
    console.error(part,'ok',Date.now()-t,'ms')
  }catch(e){failed++;console.error(part,'FAILED',e.stack)}
}
writeFileSync(out,JSON.stringify(report,null,1)+'\n')
process.exitCode=failed?1:0
