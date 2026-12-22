// Sequential files from a running program: records, fields, replacing a
// file, rolling back, a trapped error and a native call that moves the
// DMA address.
// node tools/res-files.mjs TECOS [COM MAP]
import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {boot,at} from './res-boot.mjs'
const [com='build/packed.com',map='build/packed.json']=process.argv.slice(3)
const s=JSON.parse(read(map)),on=at(com,map)
const W='OPEN 1,"SCORE.DAT","W"',R='OPEN 1,"SCORE.DAT","R"'
const sum=Array.from({length:80},(_,i)=>` ${i+1} \r\n`).join('')
const cases=[
  ['records',[W,'FOR I%=1 TO 80:PRINT#1,I%:NEXT:CLOSE 1',R+':FOR I%=1 TO 80:INPUT#1,K%:S%=S%+K%:NEXT:CLOSE 1:PRINT S%'],/3240/,sum],
  ['fields',[W+':PRINT#1,"ALPHA,12.5":CLOSE 1',R+':INPUT#1,A$,X:PRINT A$;X'],/ALPHA +12\.5/,'ALPHA,12.5\r\n'],
  ['close at end',[W+':PRINT#1,"DONE":PRINT "OK"'],/OK/,'DONE\r\n'],
  ['old text',[R+':INPUT#1,A$:PRINT A$'],/OLD/,'OLD'],
  ['rollback',[W+':PRINT#1,"PART"','PRINT 1/0'],/DIVISION BY ZERO ERROR IN 20/,'OLD'],
  ['direction',[W+':PRINT#1,"PART"','INPUT#1,A$'],/FILE I\/O ERROR IN 20/,'OLD'],
  ['trap',[W+':ON ERROR GOTO 30','OPEN 1,"TTY:"','PRINT ERR;ERL:PRINT#1,19:CLOSE 1:'+R+':INPUT#1,N%:PRINT N%'],/52\s+20\s+19/,' 19 \r\n'],
  ['moved DMA',['DIM M%(80):DEF CALL BD=5:A%=VARPTR(M%(0))',W,'FOR I%=1 TO 80:PRINT#1,I%:CALL BD,C=26,DE=A%:NEXT:CLOSE 1',
    'FOR I%=0 TO 80:IF M%(I%) THEN PRINT "WRITTEN"','NEXT:'+R+':FOR I%=1 TO 80:INPUT#1,K%:CALL BD,C=26,DE=A%:S%=S%+K%:NEXT:PRINT S%',
    'FOR I%=0 TO 80:IF M%(I%) THEN PRINT "READ"','NEXT'],/^\s*3240\s*$/,sum],
  // The default control block and record belong to the program. It fills
  // them while its own file is open, for writing and then for reading.
  ['default block',[W+':FOR I%=1 TO 80:PRINT#1,I%:IF I% AND 15 THEN 30','FOR J%=92 TO 255:POKE J%,69:NEXT',
    'NEXT:CLOSE 1',R+':FOR I%=1 TO 80:INPUT#1,K%:S%=S%+K%:IF I% AND 15 THEN 60','FOR J%=92 TO 255:POKE J%,49:NEXT',
    'NEXT:CLOSE 1:PRINT S%'],/^\s*3240\s*$/,sum],
  // Machine code looks for the open file with functions 17 and 18, and never
  // sets the DMA address. Tecos puts the entry in the default record.
  ['directory',['DIM M%(9),F%(18):FOR I%=0 TO 9:READ M%(I%):NEXT:FOR I%=0 TO 5:READ F%(I%):NEXT',
    'M%(1)=VARPTR(F%(0)):M%(5)=VARPTR(M%(9)):DEF CALL SR=VARPTR(M%(0))',W,
    'FOR I%=1 TO 80:PRINT#1,I%:IF I%=40 THEN CALL SR:GOSUB 100','NEXT:CLOSE 1:'+R,
    'FOR I%=1 TO 80:INPUT#1,K%:S%=S%+K%:IF I%=40 THEN CALL SR:GOSUB 100','NEXT:PRINT S%:END',
    'DATA 4352,0,4366,1485,12800,0,201,0,0,0,21248,20291,17746,8224,17440,21569',
    'REM','A%=129+32*M%(9):FOR J%=A% TO A%+7:PRINT CHR$(PEEK(J%));:NEXT:RETURN'],/SCORE {3}SCORE {3}\s*3240\s*$/,sum],
  ['drive',['OPEN 1,"A:SCORE.DAT","W":PRINT#1,"X":CLOSE 1:OPEN 1,"A:SCORE.DAT","R":INPUT#1,A$:PRINT A$'],/X/,'X\r\n']
]
const files=Object.fromEntries(cases.map(([,lines],i)=>['F'+i+'.BAS',Buffer.from(lines.map((l,n)=>(n+1)*10+' '+l).join('\r')+'\x1a')]))
const {m,disk}=boot({'BASE.COM':read(com),...files,'SCORE.DAT':Buffer.from('OLD\x1a')})
const names=()=>disk.list().map(f=>f.name).sort().join()
const before=names()
cases.forEach(([label,,want,text],i)=>{
  if(process.env.ONLY&&!process.env.ONLY.split(',').includes(label))return
  disk.erase('SCORE.DAT');disk.write('SCORE.DAT',Buffer.from('OLD\x1a'))
  m.type('BASE F'+i+'\r')
  m.runUntil(()=>on(m,'EDKEY'),250e6,label+' open')
  const from=m.output.length
  m.type('\x12')
  m.expect(/\[Edit\]$/,{from,maxCycles:200e6})
  const out=m.text(from).replaceAll('\x1b[2J\x1b[H','').replace(/\[Edit\]$/,'').trim()
  assert.match(out,want,label+' '+JSON.stringify(out.slice(-200)))
  assert.equal(Buffer.from(disk.read('SCORE.DAT')).toString('latin1').split('\x1a')[0],text,label)
  assert.equal(names(),before,label)
  m.runUntil(()=>on(m,'EDKEY'),50e6,label+' pause')
  m.type(' ')
  m.runUntil(()=>!on(m,'EDKEY'),5e6,label+' key')
  m.runUntil(()=>on(m,'EDKEY'),50e6,label+' edit')
  m.type('\x11')
  m.runUntil(()=>m.ready(),50e6,label+' quit')
  assert.deepEqual(disk.verify(),[],label)
})
console.log('Files passed',cases.length)
