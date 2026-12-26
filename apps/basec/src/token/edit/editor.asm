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
  ld a,(Dirty)
  or a
  jr z,edLeave
  ld de,QuitMsg
  call pNote
  call pDismiss
  call upper
  cp 'N'
  jr z,edLeave
  cp 'Y'
  jp nz,edShow
  call docFile
  call saveDoc
edLeave:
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

edError:
  call pCancel
  ld sp,EdStkTop
  call pNote
  call pDismiss
  jp edShow

Header:   DB    " F5 Run F9 Build ^Q$"
EscSeq:   DB    27,"[$"
QuitMsg:  DB    "Save changes? Y/N$"
Discard:  DB    "Discard? Y/N$"
MsgLong:  DB    "Line too long$"
WantCol:  DB    0

MsgMem:   DB    "Out of memory$"
Unfin:    DB    "Unfinished line$"
Dupl:     DB    "Duplicate label$"
