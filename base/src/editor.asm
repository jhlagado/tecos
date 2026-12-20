; TextBase..TextEnd holds CR-separated
; source followed by ^Z. The cursor is
; the byte before which we insert.
; Tokens above ^Z are disposable.

%include "QUICK.ASM"
%include "SESSION.ASM"

edMain:
  ld hl,(6)
  ld (Clip),hl
  ld sp,BzStkTop
  ld hl,TextBase
  ld (TextEnd),hl
  ld (hl),26
  ld (Cursor),hl
  ld a,($5D)
  cp 32
  jp z,edShow
  ld hl,$5C
  ld de,FileFCB
  ld bc,12
  ldir
  ld a,(FileFCB+9)
  cp 32
  jp nz,edLoad
  ld hl,BasType
  ld de,FileFCB+9
  ld bc,3
  ldir
  jp edLoad

; Return HL at the start or the end
; of the line containing HL.

edHome:
  ld de,TextBase
edBack:
  or a
  sbc hl,de
  add hl,de
  ret z
  dec hl
  ld a,(hl)
  cp 13
  jr nz,edBack
  inc hl
  ret

edEnd:
  ld a,(hl)
  cp 13
  ret z
  cp 26
  ret z
  inc hl
  jr edEnd

; Render a window centred vertically
; on the insertion line. Scroll the
; current line horizontally in pages.

edShow:
  ld hl,$FFFF
  ld (WantCol),hl
  ld hl,0
  ld (Anchor),hl
edPaint:
  ld sp,BzStkTop
  ld c,0
  call $BF40
  ld a,h
  ld (Console),a
  or a
  jr nz,edSize
  ld hl,$1850    ; serial 80 x 24
edSize:
  dec l          ; avoid auto-wrap
  ld (Width),hl
  ld de,Clear
  call edMsg
  ld a,(Dirty)
  or a
  ld e,' '
  jr z,edFlag
  ld e,'*'
edFlag:
  ld c,6
  call 5
  ld de,DocName
  call edMsg
  ld a,(AutoNum)
  or a
  ld de,AutoMsg
  call nz,edMsg
  ld a,(Width)
  cp 38
  ld de,Header
  jr nc,edTitle
  ld de,Newline
edTitle:
  call edMsg
  ld hl,(Cursor)
  call edHome
  ld (LinePtr),hl
  call edRange
  ld hl,(LinePtr)
  ld a,(Height)
  dec a
  srl a
  ld b,a
  ld c,2
edAbove:
  ld de,TextBase
  or a
  sbc hl,de
  add hl,de
  jr z,edPage
  dec hl
  call edHome
  inc c
  djnz edAbove
edPage:
  ld a,c
  ld (Row),a
  ld a,(Height)
  dec a
  ld b,a
edRows:
  push bc
  push hl
  ld de,(LinePtr)
  or a
  sbc hl,de
  pop hl
  push hl
  call nz,edRow
  pop hl
  pop bc
  dec b
  jr z,edLine
  call edEnd
  cp 26
  jr z,edLine
  inc hl
  push bc
  push hl
  ld de,Newline
  call edMsg
  pop hl
  pop bc
  jr edRows

edLine:
  ld a,1
  call edPos
  ld de,Erase
  call edMsg
  ld hl,(LinePtr)
  call edMark
  ld hl,(Cursor)
  ld de,(LinePtr)
  or a
  sbc hl,de
  ld a,(Width)
  ld c,a
  ld b,0
  or a
  sbc hl,bc
  add hl,bc
  jr c,edWindow
  srl c          ; overlap by half
edPageX:
  or a
  sbc hl,bc
  ld a,h
  or a
  jr nz,edPageX
  ld a,(Width)
  cp l
  jr c,edPageX
  jr z,edPageX
edWindow:
  push hl
  ex de,hl
  ld hl,(Cursor)
  or a
  sbc hl,de
  ld (PageX),hl
  call edText
  pop hl
  ld a,l
  inc a
  ld (Column),a
  call edPos
edWait:
  call edKey
  ld hl,(Cursor)
  cp 3           ; ^C copy
  jp z,edYank
  cp 24          ; ^X cut
  jp z,edCut
  cp 22          ; ^V paste
  jp z,edPaste
  cp 25          ; ^Y delete line
  jp z,edKill
  cp 14          ; ^N auto number
  jp z,edAuto
  cp 18          ; ^R run
  jp z,edRun
  cp 19          ; ^S save
  jp z,edSave
  cp 15          ; ^O open
  jp z,edOpen
  cp 17          ; ^Q quit
  jp z,edQuit
  cp 11          ; ^K end
  jp z,edLast
  cp 27
  jp z,edEsc
  cp 8
  jp z,edRub
  cp 127
  jp z,edRub
  cp 4           ; ^D delete
  jp z,edDelete
  cp 13
  jr z,edInsert
  cp 32
  jr c,edWait
  cp 127
  jp nc,edWait
  push af
  call edPrefix
  pop af
edInsert:
  push af
  ld hl,(Anchor)
  ld a,h
  or l
  jr z,edSingle
  call edRemove
  pop af
  cp 13
  jp z,edShow
  push af
  ld hl,(Cursor)
  ld a,(hl)
  cp 26
  jr z,edSingle
  ld a,13
  call edSpace
  ld hl,(LinePtr)
  ld (Cursor),hl
edSingle:
  pop af
  call edSpace
  ld hl,(Anchor)
  ld a,h
  or l
  jp nz,edShow
  dec de
  ld a,(de)
  cp 13
  jp z,edCheck
  jp edFast

edSpace:
  ld hl,$FFFF
  ld (WantCol),hl
  push af
  ld hl,(TextEnd)
  inc hl
  ld de,(Clip)
  or a
  sbc hl,de
  jr c,edRoom
  ld de,MsgMem
  jp edError
edRoom:
  add hl,de
  ld (TextEnd),hl
  push hl
  ld de,(Cursor)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  pop de
  ld h,d
  ld l,e
  dec hl
  lddr           ; include ^Z
  pop af
  ld (de),a
  inc de
  ld (Cursor),de
  ld a,(Dirty)
  or a
  ret nz
  ld (Column),a  ; redraw header
  inc a
  ld (Dirty),a
  ret

edFast:
; Appending needs just the new glyph
; until we cross a horizontal page.
  ld c,a
  ld a,(Column)
  or a
  jp z,edShow
  inc de
  ld a,(de)
  cp 13
  jr z,edAppend
  cp 26
  jp nz,edLine
edAppend:
  ld a,(Column)
  ld hl,Width
  cp (hl)
  jp nc,edLine
  inc a
  ld (Column),a
  ld e,c
  ld c,6
  call 5
  jp edWait

edRub:
  ld de,(Anchor)
  ld a,d
  or e
  jp nz,edKill
  ld de,TextBase
  or a
  sbc hl,de
  jp z,edWait
  add hl,de
  dec hl
  ld (Cursor),hl
edDelete:
  ld hl,(Anchor)
  ld a,h
  or l
  jp nz,edKill
  ld de,(Cursor)
  ld hl,(TextEnd)
  or a
  sbc hl,de
  jp z,edWait
  ld b,h
  ld c,l
  ld h,d
  ld l,e
  inc hl
  ldir
  dec de
  ld (TextEnd),de
  ld a,1
  ld (Dirty),a
  jp edShow

edFirst:
  call edHome
  jr edMove
edLast:
  call edEnd
  jr edMove
edRight:
  ld a,(hl)
  cp 26
  jp z,edShow
  inc hl
  jr edMove
edLeft:
  ld de,TextBase
  or a
  sbc hl,de
  jp z,edShow
  add hl,de
  dec hl
edMove:
  ld de,$FFFF
  ld (WantCol),de
  ld (Cursor),hl
  ld de,(Anchor)
  ld a,d
  or e
  jp nz,edShow
  call edHome
  ld de,(LinePtr)
  or a
  sbc hl,de
  jp nz,edShow

; The line is already visible. Move
; only the cursor within this page.
edOnRow:
  ld hl,(Cursor)
  ld de,(PageX)
  or a
  sbc hl,de
  jp c,edLine
  ld a,h
  or a
  jp nz,edLine
  ld a,(Width)
  cp l
  jp c,edLine
  jp z,edLine
  ld a,l
  inc a
  ld (Column),a
  call edPos
  jp edWait

edRow:
  call edMark
edText:
  call edDraw
  ld hl,(Anchor)
  ld a,h
  or l
  ret z
  ld de,Normal
  jp edMsg
edDraw:
  ld a,(Width)
  ld b,a
edChar:
  ld a,(hl)
  cp 13
  ret z
  cp 26
  ret z
  cp 9
  jr nz,edPut
  ld a,32
edPut:
  push bc
  push hl
  ld e,a
  ld c,6
  call 5
  pop hl
  pop bc
  inc hl
  djnz edChar
  ret

; ANSI position using the interpreter's
; unsigned decimal formatter.

edPos:
  push af
  ld de,DecBuf
  ld a,(Row)
  call edDigits
  ld a,';'
  ld (de),a
  inc de
  pop af
  call edDigits
  ld a,'H'
  ld (de),a
  inc de
  ld a,'$'
  ld (de),a
  ld de,EscSeq
  call edMsg
  ld de,DecBuf
edMsg:
  ld c,9
  jp 5
edDigits:
  ld l,a
  ld h,0
  jp wDec
edKey:
  ld e,255
  ld c,6
  call ioCall
  or a
  jr z,edKey
  ret

edQuit:
  call edAsk
  jp 0
edAsk:
  ld a,(Dirty)
  or a
  ret z
  ld de,Discard
  call edMsg
  call edKey
  call upper
  cp 'Y'
  ret z
  jp edShow

; Tokenise on Return, then rebuild all
; lines on Run. Reset loader defaults,
; runtime context and traps each time.

edCheck:
  call edReset
  ld hl,(LinePtr)
  call edToken
  jp edShow

edRun:
  ld hl,TextBase
  ld (ScanPtr),hl
  call edReset
  ld hl,TextBase
edScan:
  ld a,(hl)
  cp 26
  jr z,edReady
  call edToken
  jr edScan

edToken:
  ld (ScanPtr),hl
  push hl
  call edEnd     ; matched CR or EOF
  pop de         ; carry is clear
  sbc hl,de
  ld a,h
  or a
  jp nz,longLine
  ex de,hl
  jp bzLine

edReset:
  ld hl,RT_CTX
  ld b,24
  call edZero
  ld hl,LoadTop
  ld b,57
  call edZero
  ld hl,errTrap
  ld b,5
  call edZero
  ld hl,(Clip)
  ld (Win),hl
  ld (MemTop),hl
  ld hl,(TextEnd)
  inc hl
  ld (ProgBase),hl
  ld (PEnd),hl
  ret
edZero:
  xor a
edClear:
  ld (hl),a
  inc hl
  djnz edClear
  ret

edReady:
  ld hl,(PEnd)
  ld de,(Clip)
  inc hl
  or a
  sbc hl,de
  jp nc,noMem
  ld hl,(PEnd)
  ld (hl),0
  inc hl
  ld (hl),0
  ld de,Clear
  call edMsg
  ld a,1
  ld (Running),a
  ld a,16
  ld (BrCount),a
  xor a
  ld (KeyCount),a
  jp runProg

; Match the reported BASIC line back
; to source, including DATA diagnostics.

edFault:
  ld sp,BzStkTop
  call ioAbort
  ld hl,TextBase
edFind:
  ld a,(hl)
  cp 26
  jr z,edDone
  call edReadNo
  push hl
  jr edMatch
edReadNo:
  ld de,0
edNumber:
  call tdSpace
  sub '0'
  cp 10
  ret nc
  call mulDigit
  inc hl
  jr edNumber
edMatch:
  ld hl,(FaultNo)
  or a
  sbc hl,de
  pop hl
  jr z,edFound
  call edEnd
  cp 26
  jr z,edDone
  inc hl
  jr edFind
edFound:
  ld (Cursor),hl
edDone:
  ld sp,BzStkTop
  ld a,(RT_COL+1)
  or a
  call nz,RGFREE
  call RT_RSW
  xor a
  ld (Running),a
  ld (Serial),a
  call ioFinish
  ld de,Ready
  call edMsg
edPause:
  call edKey
  cp 3
  jr z,edPause
  jp edShow

badByte:
  ld de,MsgBad
  jr fail
longLine:
  ld de,MsgLong
fail:
  ld hl,(ScanPtr)
  ld (Cursor),hl
edError:
  ld sp,BzStkTop
  push de
  ld de,Newline
  call edMsg
  pop de
  call edMsg
  call edKey
  jp edShow

AutoMsg:  DB    " +10$"
Header:   DB    "  ^R Run ^S ^O ^Q"
Newline:  DB    13,10,"$"
Clear:    DB    27,"[2J",27,"[H$"
Erase:    DB    27,"[K$"
EscSeq:   DB    27,"[$"
Discard:  DB    13,10,"Discard? Y/N$"
Ready:    DB    13,10,"[Edit]$"
MsgBad:   DB    "Invalid source byte$"
MsgLong:  DB    "Line too long$"
BasType:  DB    "BAS"
Dirty:    DB    0
Running:  DB    0
Width:    DB    0
Height:   DB    0
Row:      DB    0
Column:   DB    0
Cursor:   DW    0
LinePtr:  DW    0
PageX:    DW    0
ScanPtr:  DW    TextBase
TextEnd:  DW    0
ProgBase: DW    0
FaultNo:  DW    0
WantCol:  DW    -1

; Bounded console input. BDOS 10 can
; warm boot on ^C, losing the program.
; Consume Return even at full length.

; Read every INPUT byte in order,
; including escape tails and overflow.
getRead:
  ld a,(Running)
  or a
  jp z,edKey
getMore:
  call getPoll
  or a
  jr z,getMore
  ret

getLine:
  ld (INBUF),a
  xor a
  ld (INBUF+1),a
getNext:
  call getRead
  cp 3
  jp z,getBreak
  cp 27
  jr z,getEsc
  cp 13
  jr z,getDone
  cp 8
  jr z,getRub
  cp 127
  jr z,getRub
  cp 32
  jr c,getNext
  ld c,a
  ld a,(INBUF)
  ld hl,INBUF+1
  cp (hl)
  jr z,getFull
  inc (hl)
  ld e,(hl)
  ld d,0
  add hl,de
  ld (hl),c
  ld e,c
  call getEcho
  jr getNext
getEsc:
  call getRead
  cp '['
  jr nz,getNext
getSeq:
  call getRead
  cp 64
  jr c,getSeq
  jr getNext

; Consume through Return and reject the
; whole entry instead of a short prefix.
getFull:
  call getRead
  cp 3
  jr z,getBreak
  cp 13
  jr nz,getFull
  ld a,(Running)
  or a
  ld de,MsgLong
  jp z,edError
  jp INREDO
getRub:
  ld hl,INBUF+1
  ld a,(hl)
  or a
  jr z,getNext
  dec (hl)
  ld e,8
  call getEcho
  ld e,32
  call getEcho
  ld e,8
  call getEcho
  jr getNext
getDone:
  ld e,13
  call getEcho
  xor a
  ld (RT_COL),a
  ld e,10
getEcho:
  ld c,6
  jp ioCall
getBreak:
  ld a,(Running)
  or a
  jp z,edShow
  jp brStop
