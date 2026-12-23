import { basename } from 'node:path'
// Interactive host for the packed document and Tecos execution experiment.
import { emitKeypressEvents } from 'node:readline'
import { closeSync, fsyncSync, lstatSync, openSync, readSync, renameSync,
  unlinkSync, writeFileSync } from 'node:fs'

export function* read(name) {
  const fd=openSync(name,'r')
  try {
    const bytes=Buffer.alloc(128)
    for (;;) {
      const n=readSync(fd,bytes)
      if (!n) return
      yield bytes.subarray(0,n)
    }
  } finally {closeSync(fd)}
}

export function save(name,chunks) {
  const stat=lstatSync(name,{throwIfNoEntry:false})
  if (stat && (!stat.isFile() || !(stat.mode&0o222))) throw new Error('Read only')
  const temp=name+'.tmp'
  const fd=openSync(temp,'wx',stat?.mode??0o600)
  try {
    try {
      for (const chunk of chunks) writeFileSync(fd,chunk)
      fsyncSync(fd)
    } finally {closeSync(fd)}
    renameSync(temp,name)
  } catch(e) {unlinkSync(temp);throw e}
}

export function terminal(editor,input,out) {
  let message='',prompt,answer='',running=false,paused=false
  function execute() {
    const m=editor.m,steps=editor.execute({limit:Infinity})
    let from=m.output.length
    running=true
    function advance() {
      let result
      try {result=steps.next()}
      catch(e) {
        running=false
        message=e.message
        paint()
        return
      }
      if(m.output.length>from) {
        // Keep terminal control local. BASIC output is plain text here.
        out.write(m.text(from).replaceAll('\x1b[2J\x1b[H','').replace(/[^\t\n\r -~]/g,''))
        from=m.output.length
      }
      if(!result.done) {setImmediate(advance);return}
      running=false
      message=result.value.error||'Ready'
      if (result.value.out) paused=true
      else paint()
    }
    out.write('\x1b[2J\x1b[H')
    advance()
  }
  function ask(label,done) {
    prompt={label,done}
    answer=''
  }
  function paint() {
    if (running || paused) return
    const width=Math.max(2,out.columns||80), height=Math.max(3,out.rows||24)
    const help=editor.execute?'^R Run  ^B Build  F5 Link  ^S Save  ^O Open  ^Q Quit':'^S Save  ^O Open  ^F Find  ^T Replace  F5 Link  ^Q Quit'
    const info=(editor.dirty?'*':'')+basename(editor.name||'Untitled').slice(-Math.floor(width/3))+'  '+(editor.row+1)+
      ','+(editor.col+1)+'  '+(message||help)
    const header=(prompt?prompt.label+answer:info).replace(/[^ -~]/g,'?')
    out.write('\x1b[H\x1b[2J'+(prompt?header.slice(1-width):header.slice(0,width)))
    let cursor=''
    for (const {text,x,y,selected} of editor.screen(width,height)) {
      out.write('\x1b['+y+';1H'+(selected?'\x1b[7m':'')+text+'\x1b[0m')
      if (x) cursor='\x1b['+y+';'+x+'H'
    }
    out.write(prompt?'\x1b[1;'+Math.min(width,header.length+1)+'H':cursor)
  }
  function quit() {
    input.off('keypress',key)
    out.off('resize',paint)
    input.setRawMode(false)
    input.pause()
    out.write('\x1b[?1049l')
  }
  function confirm(fn) {
    if (editor.dirty) ask('Discard changes? Type YES ',s=>{if (s==='YES') fn()})
    else fn()
  }
  function key(ch,{name,ctrl,shift,meta}) {
    if (running) {
      if(ch) editor.key(ch)
      return
    }
    if (paused) {paused=false;paint();return}
    message=''
    try {
      if (prompt) {
        if (name==='escape') prompt=null
        else if (name==='return') {
          const {done}=prompt
          prompt=null
          done(answer)
        } else if (name==='backspace') answer=answer.slice(0,-1)
        else if (!ctrl && !meta && /^[ -~]$/.test(ch)) answer+=ch
      } else if (editor.execute && ctrl && name==='r') {
        execute()
        return
      } else if (editor.build && ctrl && name==='b') {
        if (!editor.name) throw new Error('Save first')
        editor.save(save)
        const result=editor.build()
        message=result.message
        if(result.program) ask('Save COM as ',path=>{
          if (!path) return
          const fd=openSync(path,'wx',0o600)
          try {writeFileSync(fd,result.program)} finally {closeSync(fd)}
        })
      } else if (ctrl && name==='q') confirm(quit)
      else if (ctrl && name==='s') {
        if (editor.name) editor.save(save)
        else ask('Save as ',s=>{if (s && !lstatSync(s,{throwIfNoEntry:false})) editor.save(save,s)
          else if (s) message='File exists'})
      } else if (ctrl && name==='o') confirm(()=>ask('Open ',s=>{if(s) editor.open(read(s),s)}))
      else if (ctrl && name==='f') ask('Find ',s=>{if(!editor.find(s)) message='No match'})
      else if (ctrl && name==='t') ask('Find ',s=>ask('Replace with ',r=>{
        if(!editor.find(s,r)) message='No match'
      }))
      else if (ctrl && name==='y') editor.remove()
      else if (ctrl && name==='v') editor.paste()
      else if (ctrl && (name==='c'||name==='x')) editor.copy(name==='x')
      else if (name==='f5') {
        const r=editor.link()
        message=r.error||'Linked'
      } else if (name==='return') editor.split()
      else if (name==='backspace') editor.backspace()
      else if (name==='home'||name==='end') editor.edge(name==='end',ctrl)
      else if (name==='left'||name==='right') editor.across(name==='left'?-1:1)
      else if (['up','down','pageup','pagedown'].includes(name)) {
        const amount=ctrl || name.startsWith('page')?Math.max(1,(out.rows||24)-2):1
        editor.travel(name.endsWith('up')?-amount:amount,shift)
      } else if (!ctrl && !meta && /^[\t -~]$/.test(ch)) editor.insert(ch)
    } catch(e) {message=e.message}
    if (input.isRaw) paint()
  }
  emitKeypressEvents(input)
  input.setRawMode(true)
  input.on('keypress',key)
  out.on('resize',paint)
  out.write('\x1b[?1049h')
  paint()
}

if (import.meta.main) {
  if (!process.stdin.isTTY || !process.stdout.isTTY) throw new Error('Terminal required')
  const {Session}=await import('./token-execute.mjs')
  const editor=new Session(),name=process.argv[5]
  if (name) editor.open(read(name),name)
  terminal(editor,process.stdin,process.stdout)
}
