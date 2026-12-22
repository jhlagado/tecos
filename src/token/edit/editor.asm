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

; Match the reported BASIC line back
; to source, including DATA diagnostics.

edFault:
  call pFault
edDone:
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
EscSeq:   DB    27,"[$"
Discard:  DB    "Discard? Y/N$"
Ready:    DB    13,10,"[Edit]$"
MsgLong:  DB    "Line too long$"
WantCol:  DB    0

MsgMem:   DB    "Out of memory$"
Unfin:    DB    "Unfinished line$"
Dupl:     DB    "Duplicate label$"
