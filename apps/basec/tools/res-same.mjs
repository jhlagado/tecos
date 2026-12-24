// The programs that build/BASEC.COM writes, against those of another
// compiler. One that opens no file must be the same to the byte. One that
// opens files must print the same, leave the same files and be no larger.
// node tools/res-same.mjs TECOS SHARE/SHARES REFERENCE
// REFERENCE is a folder with the other BASEC.COM and BASEC.RTL. The programs
// do not depend on each other, so the shares can run at once. What REFERENCE
// gives is kept there in kept-*.json, by a hash of all that it depends on.
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {existsSync,readFileSync as read,readdirSync,writeFileSync} from 'node:fs'
import {resolve} from 'node:path'
import {boot} from './res-boot.mjs'
const [share,shares]=(process.argv[3]??'0/1').split('/').map(Number),reference=resolve(process.argv[4])
const tools=dir=>({'BASEC.COM':read(dir+'/BASEC.COM'),'BASEC.RTL':read(dir+'/BASEC.RTL')})
const pair=[tools(reference),tools('build')]
// Do WORK for each compiler, or take the reference's result from its folder.
function each(work,...inputs){
  const hash=createHash('sha256')
  for(const part of [...Object.values(pair[0]),read(resolve(process.argv[2])+'/dist/tecos.rom'),work.toString()+JSON.stringify(inputs)])hash.update(part)
  const kept=reference+'/kept-'+hash.digest('hex').slice(0,24)+'.json'
  if(!existsSync(kept))writeFileSync(kept,JSON.stringify(work(pair[0],...inputs)))
  return [JSON.parse(read(kept)),work(pair[1],...inputs)]
}
const listing=text=>Buffer.from(text.replace(/\r\n?/g,'\n').split('\x1a')[0].trim().replaceAll('\n','\r\n')+'\r\n\x1a','latin1')

// The listings of another check, taken by running it with a recorder in the
// place of the function that runs a program.
async function listings(name){
  const file='tools/'+name+'.mjs',from=new URL('../'+file,import.meta.url),found=[]
  const text=read(from,'utf8').replace("import {run} from './res-watch.mjs'",'const run=globalThis.record')
    .replace('export const run=compiled?native:interpret','const run=globalThis.record').replaceAll('process.exit(1)','')
    .replace(/from '(\.\/[^']+)'/g,(_,p)=>"from '"+new URL(p,from)+"'")
  assert.match(text,/globalThis\.record/)
  globalThis.record=source=>{found.push(source);throw Error('recorded')}
  const {argv}=process,{log}=console
  process.argv=[argv[0],file,'file://'+resolve(argv[2]),'0/1','compiled']
  console.log=()=>{}
  try{await import('data:text/javascript;base64,'+Buffer.from(text).toString('base64'))}
  finally{process.argv=argv;console.log=log}
  return found.map((source,i)=>[name+' '+i+' '+source.trim().split('\n')[0].slice(0,40),source])
}
const programs=[
  ...['../../programs/CAVERNS.BAS','../../programs/TIMES.BAS',...readdirSync('examples').filter(n=>/\.BAS$/.test(n)).map(n=>'examples/'+n)].map(n=>[n,read(n,'latin1')]),
  ...await listings('res-parity'),...await listings('res-watch')
].filter((_,i)=>i%shares===share)
assert(programs.length>30/shares,'only '+programs.length+' programs')
const failed=[]
const check=(name,body)=>{
  try{body()}catch(x){failed.push(name);console.log('FAIL '+name+': '+x.message.slice(0,1500))}
}

// Every program is compiled on one machine for each compiler. The mark that
// turns with the records read from the card is not compared.
const built=each(function compile(compiler,texts){
  const names=texts.map((_,i)=>'T'+i),files=Object.fromEntries(texts.map((text,i)=>[names[i]+'.BAS',listing(text)]))
  const {m,disk}=boot({...compiler,...files})
  return names.map(name=>{
    const said=m.command('BASEC '+name,{maxCycles:9000e6}).replace(/\x1b\[[\d;]*[A-Za-z]/g,'').replace(/[-/|\\]\x08/g,'')
    const com=disk.list().some(f=>f.name===name+'.COM')?Buffer.from(disk.read(name+'.COM')).toString('latin1'):null
    if(com)m.command('ERA '+name+'.COM')
    return {said,com}
  })
},programs.map(([,text])=>text))
let bytes=0,refused=0
programs.forEach(([name],i)=>check(name,()=>{
  const [old,now]=built.map(b=>b[i])
  assert.equal(now.said,old.said)
  assert.equal(now.com?.length,old.com?.length,'the size')
  if(!old.com){assert.doesNotMatch(old.said,/COM written/);refused++;return}
  const at=[...old.com].findIndex((b,n)=>b!==now.com[n])
  assert(at<0,'the first other byte is at '+(at+256).toString(16))
  bytes+=old.com.length
}))
console.log(programs.length+' programs, '+refused+' of them refused, '+bytes+' bytes the same')

// Programs that open files: the lines, the keys and the bytes on the serial
// port, if any. SCORE.DAT holds OLD first.
const D='"SCORE.DAT"'
const cases=[
  ['Write, then read numbers',['OPEN 1,'+D+',"W":PRINT#1,"1,2":PRINT#1,37:CLOSE 1','OPEN 1,'+D+',"R":INPUT#1,X:INPUT#1,Y:PRINT X;Y:CLOSE 1']],
  ['Read a string',['OPEN 1,'+D+',"R":INPUT#1,A$:PRINT A$;LEN(A$)']],
  ['Write only',['OPEN 1,'+D+',"W":FOR I=1 TO 90:PRINT#1,I;"ROW":NEXT:PRINT "OK"']],
  ['Read of every kind',['N%=3:F$="SCORE":OPEN N%,F$+".DAT",CHR$(87)','FOR I%=1 TO 80:PRINT#N%,I%;",T";I%:NEXT:CLOSE N%','OPEN 2,'+D+',"r":FOR I%=1 TO 80:INPUT#2,K%,A$:S=S+K%+LEN(A$):NEXT:PRINT S','INPUT#2,Q']],
  ['GET from a file',['OPEN 1,'+D+',"W":PRINT#1,"A7";CHR$(0);"Z":CLOSE 1:OPEN 1,'+D+',"R"','GET#1,A$,K%,B$:PRINT A$;K%;LEN(B$);ASC(B$);:GET#1,A$:PRINT A$:GET#1,A$,A$:PRINT ASC(A$):GET#1,A$']],
  ['GET of a letter as a number',['OPEN 1,'+D+',"R":GET#1,X']],
  ['A number that is not one',['OPEN 1,'+D+',"R":INPUT#1,N%']],
  ['A string for a string only',['OPEN 1,'+D+',"W":PRINT#1,CHR$(34);"A,B";CHR$(34);"X":CLOSE 1:OPEN 1,'+D+',"R":INPUT#1,A$:PRINT A$']],
  ['Extra items from the keys and the file',['OPEN 1,'+D+',"W":PRINT#1,"1,2,3":CLOSE 1:OPEN 1,'+D+',"R":INPUT#1,A$:PRINT A$:INPUT "NAME";B$:PRINT B$'],'JO,ANNE\r'],
  ['The end of a file',['OPEN 1,'+D+',"R":INPUT#1,A$:INPUT#1,A$']],
  ['Keys while a file is written',['OPEN 1,'+D+',"W":PRINT#1,"START":INPUT A$,X:PRINT#1,A$;X:PRINT "GOT ";A$;X'],'\x1bHX\x08I,4\r'],
  ['Redo from the keys while a file is written',['OPEN 1,'+D+',"W":INPUT X:PRINT#1,X:CLOSE 1:INPUT X:PRINT X'],'P\r5\rQ\r6\r'],
  ['Ctrl-C while a file is written',['OPEN 1,'+D+',"W":PRINT#1,"PARTIAL":INPUT A$'],'\x03'],
  ['A full disk at the end',['ON ERROR GOTO 30:OPEN 1,'+D+',"W":PRINT#1,"DONE":PRINT "OK"','END','PRINT "TRAPPED"'],'full'],
  ['GET from the keys with a file open',['OPEN 1,'+D+',"W"','PRINT "? ";','GET A$:IF A$="" THEN 30','PRINT#1,A$:PRINT "KEY ";A$'],'K'],
  ['A trapped error keeps the file',['OPEN 1,'+D+',"W":ON ERROR GOTO 30','OPEN 1,"TTY:"','PRINT ERR;ERL:PRINT#1,19:CLOSE 1:OPEN 1,'+D+',"R":INPUT#1,N%:PRINT N%']],
  ['An error undoes a write',['OPEN 1,'+D+',"W":PRINT#1,"PARTIAL"','PRINT "X";:PRINT 1/0']],
  ['The wrong direction',['OPEN 1,'+D+',"W":PRINT#1,"PARTIAL"','INPUT#1,A$']],
  ['A channel that is not open',['PRINT#3,"BAD"']],
  ['Names that are refused',['ON ERROR GOTO 30:FOR I=1 TO 6:READ A$:OPEN 1,A$,"R":PRINT "OPENED":CLOSE 1','NEXT:END','PRINT ERR;A$:ON ERROR GOTO 30:RESUME 20','DATA "NONE.DAT","A*B","LONGNAMES.X",".DAT","SCORE.~B1","SCORE.DAT"']],
  ['The end commits a file',['ON ERROR GOTO 30:OPEN 1,'+D+',"W":PRINT#1,"DONE":PRINT "OK"','END','PRINT "TRAPPED"']],
  ['Every other module as well',['DIM P(9):DEF FNA(X)=SIN(X)+LEN(STR$(X)):ON CHANGE P(1) GOSUB 40:OPEN 1,'+D+',"W"','FOR I=1 TO 5:P(1)=INT(I/2):YIELD:PRINT#1,FNA(I);RND(1);VAL("1.5")*I;I% AND 3;KEY("A"):NEXT:CLOSE 1:OPEN 1,'+D+',"R"','INPUT#1,A$:PRINT A$:GET#1,B$:PRINT B$:END','PRINT "C";P(1):RETURN']],
  ['The serial port',['OPEN 1,"tty:":OPEN 2,'+D+',"W"','GET#1,A$,B$:PRINT LEN(A$);ASC(B$):INPUT#1,N%:PRINT N%:PRINT#1,"SERIAL":CLOSE 1','PRINT#2,"Z7":CLOSE 2:OPEN 2,'+D+',"R":GET#2,A$,K%:PRINT A$;K%:CLOSE 2'],'',[0,26,...Buffer.from('317\r')]],
  ['The serial port, too many bytes',['OPEN 1,"TTY:":INPUT#1,A$:PRINT A$'],'',Array(81).fill(65)],
  ['The serial port, written only',['OPEN 1,"TTY:":FOR I=1 TO 3:PRINT#1,I:NEXT:PRINT "OK"']]
].filter((_,i)=>i%shares===share)
function withFiles(compiler,rows,keys,serial){
  const source=listing(rows.map((r,i)=>(10*i+10)+' '+r).join('\n'))
  let {m,disk}=boot({...compiler,'TEST.BAS':source,'SCORE.DAT':Buffer.from('OLD\r\n\x1a')})
  assert.match(m.command('BASEC TEST',{maxCycles:3000e6}),/COM written/)
  const size=disk.read('TEST.COM').length
  // Tecos counts the free blocks when it starts, so a full disk needs a start.
  if(keys==='full'){
    const only={'TEST.COM':Buffer.from(disk.read('TEST.COM')),'SCORE.DAT':Buffer.from('OLD\r\n\x1a')}
    const room=boot(only).disk.freeBytes();
    ({m,disk}=boot({...only,'FILL.DAT':new Uint8Array(room)}))
    assert.equal(disk.freeBytes(),0)
    keys=''
  }
  if(serial){m.command('CON TTY');m.command('CON VDP 40')}
  const from=m.output.length,port=m.serialText().length
  m.type('TEST\r')
  for(const byte of serial??[]){
    m.runUntil(()=>m.pc===m.sym('BREADER')||m.ready(),100e6,'the serial input')
    if(m.ready())break
    m.tec1g.queueSerial([byte])
    m.runUntil(()=>m.pc===m.sym('BRDRX'),20e6,'the reader')
  }
  // Each key goes in once the program has shown its question.
  if(keys)m.runUntil(()=>/\? $/.test(m.text(from))||m.ready(),400e6,'the question')
  if(keys==='\x03')m.enqueueKey(38,1)
  else if(keys)m.type(keys)
  m.runUntil(()=>{if(m.pending?.length)m.pumpInput();return m.ready()},2000e6,'the end')
  const left=disk.list().map(f=>f.name).filter(n=>n!=='TEST.COM').sort()
  return {size,text:m.text(from),port:m.serialText().slice(port),left,data:Buffer.from(disk.read('SCORE.DAT')).toString('latin1')}
}
for(const [name,rows,keys,serial] of cases)check(name,()=>{
  const [old,now]=each(withFiles,rows,keys,serial)
  console.log(name+': '+old.size+' bytes, now '+now.size+', '+JSON.stringify(now.text.slice(0,90)))
  assert(now.size<=old.size,'the size grew')
  assert.deepEqual({...now,size:0},{...old,size:0})
})
if(failed.length){console.log('Failed: '+failed.join(', '));process.exit(1)}
console.log('Share '+share+' of '+shares+' passed')
