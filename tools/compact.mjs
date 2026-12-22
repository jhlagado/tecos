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
  patch('bztoken','putInt:\n  jp pkInt','  jp pkInt')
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

  // An error is one call with its length, code and text inline. The
  // suffix they share follows SYNTAX. All of them report the current
  // line, so READ makes the DATA line current first.
  const text=(code,words)=>`          DB    ${words.length},${code}\n          DB    "${words}"\n`
  const raise=(name,label,code,words)=>patch(name,
    new RegExp(`\\n${label}:\\n  ld de,.*\\n  ld b,.*\\n(?:  j[pr] rtError.*\\n)?`),
    '\n'+label+':\n  call rtMsg\n'+text(code,words))
  raise('bzexec','synErr',2,'?SYNTAX')
  patch('bzexec','"?SYNTAX"\n','"?SYNTAX"\nErrIn:    DB    " ERROR IN "\n')
  raise('bzexec','typeErr',13,'?TYPE MISMATCH')
  raise('bzexec','outMem',7,'?OUT OF MEMORY')
  raise('bzexec','notImpl',0,'?NOT IMPLEMENTED')
  patch('bzexec',/\nrtError:\n[^]*?(?=Space: )/,'\n')
  raise('frames','missing',3,'?RETURN WITHOUT GOSUB')
  patch('frames',/          DB    3\nretErr:.*\nretLen.*\n/,'')
  raise('frames','xnFail',1,'?NEXT WITHOUT FOR')
  patch('frames',/          DB    1\nnxtErr:.*\nnxtLen.*\n/,'')
  raise('bzcall','clunDef',18,"?UNDEF'D FUNCTION")
  patch('bzcall',/          DB    18\nClunm:.*\nCLUNN.*\n/,'')
  patch('bzdata',/  ld de,MsGood .*\n  ld b,MSGOODLN\n  jp rtError.*\n/,'  call rtMsg\n'+text(4,'?OUT OF DATA'))
  patch('bzdata',/          DB    4\nMsGood:.*\nMSGOODLN.*\n/,'')
  patch('bzdata',/  ld hl,\(DtLNum\)\n  ld de,MsgSynt\n  ld b,MSGSYNLN\n  jp GORAIS.*\n/,'  ld hl,(DtLNum)\n  ld (RT_CTX),hl\n  jp synErr\n')
  patch('files',/  ld b,IoLen\n  jp rtError\n          DB    52\nIoMsg:.*\nIoLen.*\n/,'  call rtMsg\n          DB    9,52\nIoMsg:    DB    "?FILE I/O"\n')
  patch('bzktab',/MsgSyb    EQU.*\nMSGSYBN   EQU.*\n/,'')
  const runtime=(from,to)=>patch('bazrt',from,to)
  for(const [label,code,words] of [['STLONG',15,'?STRING TOO LONG'],['ARBAD',9,'?BAD SUBSCRIPT'],['ARREDIM',10,"?REDIM'D ARRAY"]])
    raise('bazrt',label,code,words)
  runtime(/          DB    15\nSTLNG:.*\nSTLNGN.*\n/,'')
  runtime(/          DB    9\nARBADM:[^]*?ARREDN.*\n/,'')

  // The bound runtime calls three errors at fixed addresses. The space
  // their full texts and jumps left holds editor messages.
  const fixed=(label,at,code,words,name,filler)=>`  DS ${at}-$\n${label}:\n  call rtMsg\n${text(code,words)}${name}DB    ${filler}\n`
  runtime(/  jp raiseNow\nQHOOK:[^]*?(?=F32LOAD:)/,'BasType:  DB    "BAS"\n'+
    fixed('QHOOK','$01E7',5,'?ILLEGAL QUANTITY','MsgMem:   ','"Out of memory",13,10,"$"')+
    fixed('DHOOK','$020D',11,'?DIVISION BY ZERO','Unfin:    ','"Unfinished line$"')+
    fixed('OHOOK','$0233',6,'?OVERFLOW','Dupl:     ','"Duplicate label$"'))
  patch('editor',/BasType: .*\n/,'')
  patch('bztoken',/MsgMem: .*\n.*13,10.*\n/,'')
  patch('screen',/Unfin: .*\nDupl: .*\n/,'')

  patch('errors',/errTrap:  DW    0\n[^]*?  ld hl,\(errTrap\)\n/,`errTrap:  DW    0
FaultNo:  DW    0
errCode:  DB    0
errLine   EQU   FaultNo

; Raise the error whose length, code and
; text follow the call.
rtMsg:
  call ioReset
  ld hl,(RT_CTX)
  ld (FaultNo),hl
  pop hl
  ld b,(hl)
  inc hl
  ld a,(hl)
  ld (errCode),a
  inc hl
  ex de,hl       ; DE = the text
  ld hl,(errTrap)
`)
  patch('errors',/  bit 7,b +; hooks[^]*?  ld b,10\n/,'  call RT_PRINT\n  ld hl,ErrIn\n  ld b,10\n')
  patch('errors','  call RT_PRINT\n  pop hl\n','  call RT_PRINT\n  ld hl,(FaultNo)\n')
  patch('errors',/trapped:\n[^]*?  push hl\n/,'trapped:\n  push hl\n')
  patch('errors',/; The short diagnostics keep[^]*?(?=WdCnt )/,'')
  patch('session','  ld (FaultNo),hl\n  push hl\n','  ld (FaultNo),hl\n')
  patch('editor',/FaultNo: .*\n/,'')

  // The program is always at TextBase and ends at TextEnd, whose zero
  // word is kept by every edit and lies below the names.
  patch('bzexec','  ld hl,(ProgBase)','  ld hl,TextBase')
  patch('bzdata','  ld hl,(ProgBase)','  ld hl,TextBase')
  patch('editor',/ProgBase: .*\n/,'')
  for(const name of ['bzexec','bzcall']) patch(name,'(PEnd)','(TextEnd)')
  patch('resolve','  ld (table),de\n  ld (first),hl\n','')
  patch('resolve',/\(first\)/g,'TextBase')
  patch('resolve',/\(table\)/g,'PkCanon')
  patch('resolve',/first: .*\n/,'')
  patch('resolve',/table: .*\n/,'')
  patch('screen','  ld hl,TextBase\n  ld de,PkCanon\n  call lklink','  call lklink')

  // Run parks the scanner's state below the names, at the top of the
  // program's memory, and the return puts it back.
  patch('screen',/  xor a\n  ld \(PkIndexV\),a\n  call lklink/,'  call lklink')
  patch('screen',/  ld hl,LoadTop\n  ld de,PkSave\n[^]*?  jp edReady\n/,`  ld hl,(MemTop)
  ld bc,-57
  add hl,bc
  ld de,(TextEnd)
  inc de
  inc de
  or a
  sbc hl,de
  jp c,pNoRoom
  add hl,de
  ld (Clip),hl
  ex de,hl
  ld hl,LoadTop
  call pState
  jp edReset

`)
  patch('screen','pReturn:\n  call pkUndo\n',`
; The run has used the editor's own
; variables. Zero suits them all.
pReturn:
  ld hl,(Clip)
  ld de,LoadTop
  call pState
  ld hl,CtA
  ld b,EDSIZE
  call edZero
`)
  patch('editor',/; Tokenise on Return, then[^]*?edZero:\n([^]*?\n  ret\n)[^]*?  jp runProg\n/,(_,zero)=>`; Start the linked program with a clear
; context and no error trap.

edReset:
  ld hl,RT_CTX
  ld b,24
  call edZero
  ld hl,errTrap
  ld b,5
  call edZero

edReady:
  ld de,Clear
  call edMsg
  ld a,1
  ld (Running),a
  ld hl,16       ; and KeyCount
  ld (BrCount),hl
  jp runProg

edZero:
${zero}`)

  // One copy of what several statements do. The program editor and the
  // arithmetic keep their own.
  patch('bzmisc','  rst $08        ; DE = the value\n  call numWord   ; a number\n  call chkByte   ; 0 to 255\n  ld a,(de)\n  push af\n  rst $20        ; freed\n  pop af\n  ret\n',`
; The byte in A of the expression at HL.
byteVal:
  call argByte
  ld a,(de)
  rst $20        ; freed, A kept
  ret

; DE at the expression's value, a word
; from 0 to 255.
argByte:
  rst $08
  call numWord
  jp chkByte
`)
  patch('bzexec',/  rst \$08 +; DE = the selector\n[^]*?  pop af\n/,'  call byteVal\n')
  patch('files','  rst $08\n  call numWord\n  call chkByte\n  ld a,(de)\n  rst $20\n','  call byteVal\n')
  for(const name of ['bzexec','bzexpr'])
    patch(name,/  rst \$08( +; DE = (?:n|the count|the length))\n  call numWord .*\n  call chkByte.*\n/g,'  call argByte   ; DE = its value\n')

  const values=/  ld hl,VStk.*\n  ld \(RT_CTX\+8\),hl\n/
  patch('errors',values,'  call noVals\n')
  patch('errors','trapped:',`; Free every value.
noVals:
  ld hl,VStk
  ld (RT_CTX+8),hl
  ret

trapped:`)
  patch('bzdata',new RegExp(values,'g'),'  call noVals\n')
  patch('bzcall',values,'  call noVals\n')
  patch('bzexec',/(xDim:[^]*?)  ld hl,VStk.*\n  ld \(RT_CTX\+8\),hl\n/,(_,head)=>head+'  call noVals\n')
  patch('bzexec',/(ctxInit:\n)  ld hl,VStk.*\n  ld \(RT_CTX\+8\),hl\n/,(_,head)=>head+'  call noVals\n')

  patch('bzfn',/xdSkip:\n[^]*?  jr xdSkip\n/,'  jp inSLoop\n')
  patch('bzdata',/  push hl +; the text\n  ld h,d[^]*?  pop hl +; the text again\n/,'  call mulDigit\n')
  patch('bzdata','  ld bc,4\n  ldir           ; stored\n','  call copy4     ; stored\n')
  patch('frames','  ld bc,4\n  ldir\n  ret\n','  jp copy4\n')
  patch('bazrt',/(  ld de,MVBASE\n)  ld bc,4\n  ldir\n(  call FRND\n  ld hl,MVBASE\+4\*VR\n  ld de,\(MFDST\)\n)  ld bc,4\n  ldir\n  ret\n/,(_,a,b)=>a+'  call copy4\n'+b+'  jp copy4\n')

  // Strings that end or repeat others.
  patch('editor',/Newline: .*\n/,'Newline   EQU   MsgMem+13\n')
  patch('editor',/Erase: .*\n/,'')
  patch('screen',/PkHead:   DB    27,"\[0m",27,"\[H",27,"\[K\$"\n/,'PkHead:   DB    27,"[0m",27,"[H"\nErase:    DB    27,"[K$"\n')
  patch('bzrst',/Clsseq: .*\nCLSLEN .*\n/,'')
  patch('bzrst',/  ld hl,Clsseq.*\n  ld b,CLSLEN\n/,'  ld hl,Clear    ; without its $\n  ld b,7\n')

  // Short jumps on errors, on waits for a key or a file, and in tests
  // that seldom jump, where they are also faster.
  patch('readline',/  jp (n?[zc]),ioError/g,(_,on)=>'  jr '+on+',ioError')
  patch('bzdata','  jp nz,INREDO','  jr nz,INREDO')
  patch('bzexec',/(  cp 17\n)  jp nz,synErr\nonPRef:/,(_,a)=>a+'  jr nz,synErr\nonPRef:')
  patch('bzexec',/(xReturn:\n.*\n)  jp nz,synErr/,(_,a)=>a+'  jr nz,synErr')
  patch('compile','  jp nz,bcBad','  jr nz,bcBad')
  patch('files','  jp ioChars','  jr ioChars')
  patch('records','  jp ioCall','  jr ioCall')
  patch('resolve',/(findRow:[^]*?)  jp fault/,(_,head)=>head+'  jr fault')
  patch('bztoken',/  jp z,tk(Data|Rem|Eol)\b/g,(_,to)=>'  jr z,tk'+to)

  // A new name keeps the case of its first letter as bit 5 of its kind.
  patch('bztoken',/  ld a,\(FKind\)\n  ld \(hl\),a +; the kind\n  inc hl\n/,`  ex de,hl
  ld hl,(PkName)
  ld a,(hl)
  and 32
  ld hl,FKind
  or (hl)
  ld (de),a
  and 7
  ex de,hl
  inc hl
`)

  // The editor's variables overlap those of a running program. The two
  // halves are assembled apart, and the core uses only the Pk names.
  let used=0
  const equates={core:'',editor:''}
  const overlay=(name,...labels)=>{
    for(const label of labels) patch(name,new RegExp(`^${label}: +D([BWS]) +(\\d+) *\\n`,'m'),(_,kind,n)=>{
      equates[label.startsWith('Pk')?'core':'editor']+=(label+' ').padEnd(9)+` EQU   CtA+${used}\n`
      used+=kind==='S'?Number(n):kind==='W'?2:1
      return ''
    })
  }
  overlay('codec','PkSP','PkBody','PkEndIn','PkStart','PkTail','PkAt','PkName','PkPrev','PkDest','PkNest','PkBack','Respelt','PkSave','PkPass','Unswept','PkIndexV')
  overlay('spell','PkLimit')
  overlay('resolve','current','after','pending','pageNo','nextPage')
  overlay('screen','NavKey','RowOn','Stale','Some','From','KeyArg','Low','High','Anchor','Target','Len','GoCol','Changed','LowBack',
    'Near','Rebind','Staging','RetSP','RetPC','Loading','WriteOut','WasCR','Sum','NewTail',
    'ClipAt','Replace','FindLen','HitRow','HitAt','FromCol','Wrapped')
  for(const [name,label,size] of [['editor','Width',1],['editor','Height',1],['editor','Row',1],['editor','Column',1],
    ['editor','PageX',1],['files','Stage',2],['boot','BuildErr',1]]) {
    patch(name,new RegExp(`^(${label} +EQU   )EdSpaceX.*$`,'m'),(_,head)=>head+'CtA+'+used)
    used+=size
  }
  patch('editor',/LinePtr +EQU.*\n/,'')
  patch('editor',/WantCol +EQU.*\n/,'WantCol:  DB    0\n')
  patch('base',/EdSpaceX: DS    24\n/,'')
  patch('base',/PkTypes   EQU.*\n/,line=>line+`EDSIZE    EQU   ${used}\n`+equates.core)
  patch('codec',/^/,equates.editor+'\n')
  if(used>183) throw Error('editor variables take '+used)
}
