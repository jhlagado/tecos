// Size patches for the resident build. The released sources stay as
// they are, because they still build the baseline editor.
import {readFileSync} from 'node:fs'

export function compact(patch,put) {
  // Run links and never renumbers.
  patch('resolve','  xor a\n  ld (pageNo),a\n  ld (renMode),a','  xor a\n  ld (pageNo),a')
  patch('resolve','  ld a,(renMode)\n  or a\n  jp nz,copyNo\n\n','')
  patch('resolve','  ld a,(renMode)\n  or a\n  ret nz\n','')
  patch('resolve',/; Commit only after successful linking[^]*?newNo:[^]*?renMode:.*\n/,'')

  // The linker reports a missing label before a program runs.
  patch('bzexec',/unDefErr:[^]*?synErr:/,'synErr:')
  patch('bzexec',/          DB    8\nMsgUndef:[^]*?MSGUNDLN.*\n/,'')

  // READ starts at the first line, so no first DATA is kept.
  patch('bzdata',/  ld hl,\(FirstD\)[^]*?dtRsAll:/,'  ld hl,(ProgBase)')
  patch('bztoken',/  ld hl,\(FirstD\)[^]*?haveData:\n  pop hl\n  push hl\n/,'')

  // The input module's entries need no fixed offsets here.
  patch('bzdata',/IN_START:\n  jp I_START[^]*?I_START:/,'IN_START:')
  for(const name of ['ITEM','END','GET']) patch('bzdata','\nI_'+name+':','\nIN_'+name+':')

  // The scanner lets only a label follow RESUME.
  patch('bzmisc',/; RESUME requires a line[^]*?prErr:/,'prErr:')
  patch('bzexec','  jp z,xResume','  jp z,xGoto')

  // Nothing reads the last line number.
  patch('bztoken',/  push hl +; the body\n+blFirst:\n  pop hl +; the body\n  push hl\n  ld \(LastNo\),de\n/,'  push hl        ; the body\nblFirst:\n')

  // Load and typing admit only a tab and the
  // CR below a space. All failures keep the
  // row as typed.
  patch('bztoken',/blNumber:\n[^]*?blHasNum:/,'blNumber:\n  cp 32          ; no text\n  jp c,pkRaw\n')
  patch('bztoken',/  cp 13 +; CR\n  jr z,tkEol\n  cp 26[^]*?badCtrl:\n  jp badByte\n/,'')
  patch('bztoken',/tkBlank:\n  jp pkRaw\n[^]*?  inc hl\n  ret\n/,'')
  patch('bztoken',/noNumber:\n  jp pkRaw\nnoMem:\n  jp pkFull\n/,'')
  patch('bztoken',/putInt:\n  jp pkInt\n/,'')
  patch('bzktab',/cvBad:\n  jp pkRaw\n/,'')
  patch('editor',/badByte:\n  jp pkRaw\n/,'')
  const target={cvBad:'pkRaw',badByte:'pkRaw',noNumber:'pkRaw',noMem:'pkFull',putInt:'pkInt'}
  for(const name of ['bztoken','bzktab','editor'])
    patch(name,/\b(jp (?:\w+,)?)(cvBad|badByte|noNumber|noMem|putInt)\b/g,(_,jump,label)=>jump+target[label])

  // Maths steps take two bytes and follow the call that runs them.
  put('maths.asm',readFileSync('src/packed/maths.asm','utf8'))
  patch('base',/; Function A updates the f32 at HL\.[^]*?(?=; The cells: eight work values)/,'%include "MATHS.ASM"\n')
  patch('base',/MROOT     EQU   Work\+115[^]*?MQSUM     EQU   Work\+136/,`MREM      EQU   Work+115
MROOT     EQU   Work+119
MT        EQU   Work+122
MSQEX     EQU   Work+126
MN        EQU   Work+127
MFDST     EQU   Work+129
MSIGN     EQU   Work+131
MQSUM     EQU   Work+132
MPASS     EQU   Work+133`)
  patch('base','BzStack   EQU   Work+137','BzStack   EQU   Work+134')

  // BuildErr is zero in the file.
  patch('boot','edMain:\n  xor a\n  ld (BuildErr),a','edMain:')

  // The one disk file uses CP/M's own control block and record buffer
  // at 005Ch and 0080h, which nothing else needs once BASE has read
  // its command tail. A CALL can move the DMA address, so it is set
  // for each record. A save keeps only the extension it replaces.
  patch('base','FileFCB   EQU   BzStkTop\nRecord    EQU   FileFCB+36\n','FileFCB   EQU   $5C\nRecord    EQU   $80\n')
  patch('base','TextBase  EQU   Record+128','TextBase  EQU   BzStkTop')
  patch('records',/; Set DMA only for one record[^]*?ioGet:/,'ioGet:')
  patch('records','ioFile:',`; Set the DMA address for each record, as
; a native call may have moved it.
ioRecord:
  push bc
  ld c,26
  ld de,Record
  call ioCall
  pop bc
ioFile:`)
  patch('records','  xor a\n  call ioTarget\n','  call ioTarget\n')
  patch('records','  ld hl,FileFCB\n  ld de,DestFCB\n  ld bc,12\n  ldir\n',`  ld hl,FileFCB+9
  ld de,DestExt
  ld bc,3
  ldir
`)
  patch('records',/ioTemp:\n[^]*?ioCommit:/,`ioTarget:
  ld hl,DestExt
ioTemp:
  ld de,FileFCB+9
ioExt:
  ld bc,3
  ldir
  ret

; Rename the file, giving it the
; extension at HL. NZ if it is done.
ioRename:
  push hl
  ld hl,FileFCB
  ld de,FileFCB+16
  ld bc,9
  ldir
  pop hl
  call ioExt
  ld c,23
  call ioFile
  inc a
  ret
ioCommit:`)
  patch('records',/  ld hl,DestFCB\n  ld de,FileFCB\+16[^]*?  jp z,ioAbortE\nioMove:\n  call ioTarget\n/,`  ld hl,Backup
  call ioRename
  jp z,ioAbortE
ioMove:
`)
  patch('records',/  ld hl,DestFCB\n  call ioRename/g,'  ld hl,DestExt\n  call ioRename')
  patch('files','DestFCB:  DS    12','DestExt:  DS    3')
  patch('files','  ld hl,DestFCB\n','  call ioTarget\n  ld hl,FileFCB\n')
  patch('abort','  call ioTarget\n','')
  // Opening the file reads into the command tail, so keep a copy in
  // the draft buffer.
  patch('boot','BuildErr  EQU','BcArgs    EQU   BzStack+64\nBuildErr  EQU')
  patch('boot',/  ld hl,\$5C\n  ld de,FileFCB\n  ld bc,12\n  ldir\n/,'')
  patch('boot','bootLoad:',`bootLoad:
  ld hl,$80
  ld de,BcArgs
  ld bc,128
  ldir`)
  patch('boot','; The tail remains at 0080h. A return','; The tail is at BcArgs, a return')
  patch('boot','  ld hl,$80\n  ld c,(hl)','  ld hl,BcArgs\n  ld c,(hl)')
}
