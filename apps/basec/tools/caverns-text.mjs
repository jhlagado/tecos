// Write CAVERND.BAS and CAVERND1.TXT to CAVERND3.TXT from CAVERNS.BAS. The disk
// version keeps every line of the original but the few below, and reads the
// description of a room from its file each time it shows one. A file is read
// from its start, so each holds 18 rooms and fits one block of the card.
// node tools/caverns-text.mjs CAVERNS.BAS [--check]
// CAVERND.BAS goes to build/ and the text files are in examples/, which
// --check compares and does not write.
import assert from 'node:assert/strict'
import {mkdirSync,readFileSync as read,writeFileSync as write} from 'node:fs'
const ROOMS=54,EACH=18,[source,check]=process.argv.slice(2)
const lines=new Map(read(source,'latin1').trimEnd().split(/\r?\n/).map(l=>[parseInt(l),l]))
// The first DATA lines hold a count and that many strings for each room.
const rooms=[],moved=[]
let left=0
for(const [no,line] of lines){
  const data=line.match(/^\d+ DATA (.*)$/)?.[1]
  if(!data)continue
  if(rooms.length===ROOMS&&!left)break
  for(const [,text,count] of data.matchAll(/"([^"]*)"|(\d+)/g)){
    if(text===undefined){assert.equal(left,0,'line '+no);rooms.push([]);left=+count}
    else{assert(left-->0,'line '+no);rooms.at(-1).push(text)}
  }
  moved.push(no)
}
assert(rooms.length===ROOMS&&!left)
for(const no of moved)lines.delete(no)
const swap=(no,from,to)=>{assert.equal(lines.get(no),no+' '+from);lines.set(no,no+' '+to)}
const add=(no,text)=>{assert(!lines.has(no));lines.set(no,no+' '+text)}
add(65,'REM The descriptions of the rooms are in CAVERND1.TXT to CAVERND3.TXT.')
swap(800,'RESTORE:FOR ix%=1 TO 54:READ dc%:FOR iy%=1 TO dc%:READ ds$:NEXT iy%:NEXT ix%','RESTORE')
swap(1050,'RESTORE:FOR ix%=1 TO rm%:READ dc%:FOR iy%=1 TO dc%:READ ds$:IF ix%=rm% THEN PRINT ds$',
  'op%=0:cn%=(rm%-1)\\18:ds$="CAVERND"+CHR$(49+cn%)+".TXT":ON ERROR GOTO 1064:OPEN 1,ds$,"R":op%=1')
add(1055,'FOR ix%=cn%*18+1 TO rm%:INPUT#1,dc%:FOR iy%=1 TO dc%:INPUT#1,ds$:IF ix%=rm% THEN PRINT ds$')
swap(1060,'NEXT iy%:NEXT ix%','NEXT iy%:NEXT ix%:CLOSE 1:ON ERROR GOTO 0:GOTO 1070')
add(1062,'REM The file is missing, short or on a card that cannot be read. The game goes on.')
add(1064,'IF op% THEN CLOSE 1')
add(1066,'PRINT "Cannot read CAVERND";CHR$(49+cn%);".TXT, which describes this room."')
add(1068,'RESUME 1070')
const listing=[...lines].sort((a,b)=>a[0]-b[0]).map(([,l])=>l).join('\n')+'\n'
// INPUT# takes 80 bytes a line. The quote before a line keeps its commas, and
// one after it would make the longest 81.
const text=n=>rooms.slice(n*EACH-EACH,n*EACH).map(r=>[r.length,...r.map(t=>'"'+t)].join('\r\n')+'\r\n').join('')
const files=[1,2,3].map(n=>['CAVERND'+n+'.TXT',text(n)])
for(const [,t] of files){assert(t.length<4096);for(const l of t.split('\r\n'))assert(l.length<=80,l)}
mkdirSync('build',{recursive:true})
write('build/CAVERND.BAS',listing,'latin1')
for(const [name,want] of files){
  const path='examples/'+name
  if(check)assert.equal(read(path,'latin1'),want,path)
  else write(path,want,'latin1')
  console.log(name,want.length)
}
