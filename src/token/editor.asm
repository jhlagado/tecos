%include "SESSION.ASM"
Clip:     DW    0
edShow:
  jp pBack
edPos:
  push af
  ld de,DecBuf
  ld a,(Column)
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
  ld a,(de)
  cp '$'
  ret z
  call pOut
  inc de
  jr edMsg
edDigits:
  ld l,a
  ld h,0
  jp wDec
edKey:
  call rawPoll
  or a
  jr z,edKey
  ret

edQuit:
  call edAsk
  ld de,Clear
  call edMsg
  jp 0
edAsk:
  ld a,(Dirty)
  or a
  ret z
  ld de,Discard
  call pNote
  call pDismiss
  call upper
  cp 'Y'
  ret z
  jp edShow

; Start the linked program with a clear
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
  xor a
edClear:
  ld (hl),a
  inc hl
  djnz edClear
  ret

; Match the reported BASIC line back
; to source, including DATA diagnostics.

edFault:
  ld sp,BzStkTop
  call ioAbort
  call pFault
edDone:
  ld sp,BzStkTop
  ld a,(RT_COL+1)
  or a
  call nz,RGFREE
  call RT_RSW
  xor a
  ld (Running),a
  ld (Serial),a
  call pReturn
  call ioFinish
  ld de,Ready
  call edMsg
edPause:
  call pDismiss
  cp 3
  jr z,edPause
  jp edShow

edError:
  call pCancel
  ld sp,BzStkTop
  call pNote
  call pDismiss
  jp edShow

Header:   DB    " ^R Run ^B ^S ^O ^Q$"
Newline   EQU   MsgMem+13
Clear:    DB    27,"[2J",27,"[H$"
EscSeq:   DB    27,"[$"
Discard:  DB    "Discard? Y/N$"
Ready:    DB    13,10,"[Edit]$"
MsgLong:  DB    "Line too long$"
Width     EQU   CtA+133
Height    EQU   CtA+134
Row       EQU   CtA+135
Column    EQU   CtA+136
PageX     EQU   CtA+137
TextEnd:  DW    0
WantCol:  DB    0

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
  jr z,getNext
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
  cp 'O'
  jr z,getSeq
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
