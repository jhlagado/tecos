; Back from a run. The program's screen is
; still up, and the text of its error goes
; there with the line.

edBack:
  ld sp,EdStkTop
  ld a,(Home)    ; the drive to save on
  ld e,a
  ld c,14
  call 5
  call edReset
  call pClipDn
  ld a,(errCode)
  cp RanOff
  jr z,edDone
  cp BadClose
  jr z,ioError
  inc a
  ld de,BreakMsg
  jr z,edAtRow
  ld a,(RT_COL)
  or a
  ld de,CrLf
  call nz,edMsg
  ld a,(errCode)
  ld b,a
  ld hl,ErrTexts
edText:
  ld a,(hl)
  inc hl
  cp b
  jr z,edFound
edPast:
  ld a,(hl)
  inc hl
  cp '$'
  jr nz,edPast
  jr edText
edFound:
  ex de,hl
  call edMsg
  ld de,ErrIn
edAtRow:
  call edMsg
  ld hl,(FaultNo)
  ld de,DecBuf
  push de
  call wDec
  ld a,'$'
  ld (de),a
  pop de
  call edMsg
  ld de,CrLf
  call edMsg
  call pFault
edDone:
  ld de,Ready
  call edMsg
edPause:
  call pDismiss
  cp 3
  jr z,edPause
  jp edShow

ioError:
  ld de,IoMsg
  jp edError

; The interpreter could not be loaded. The
; work area may be lost, and the card has
; none to keep.
edNoRun:
  ld sp,EdStkTop
  call edReset
  ld hl,Foot
  ld (Base),hl
  call pClipDn
  ld de,NoBase
  jp edError

; Zero the variables. The first page is
; centred on the cursor.
edReset:
  ld hl,EdVars
  ld b,EDSIZE
  call edZero
  ld (Running),a ; a refused Run set it
  ld a,255
  ld (WantCol),a
  jp pFresh

NoBase:   DB    "Cannot load "
          DB    "BASE.COM$"
Ready:    DB    13,10,"[Edit]$"
BreakMsg: DB    13,10,"Break in $"
ErrIn:    DB    " ERROR IN $"
CrLf:     DB    13,10,"$"

; Each error's code and text.
ErrTexts: DB    52
IoMsg:    DB    "?FILE I/O$"
          DB    9
          DB    "?BAD SUBSCRIPT$"
          DB    10
          DB    "?REDIM'D ARRAY$"
          DB    18
          DB    "?UNDEF'D FUNCTION$"
          DB    4
          DB    "?OUT OF DATA$"
          DB    2
          DB    "?SYNTAX$"
          DB    13
          DB    "?TYPE MISMATCH$"
          DB    7
          DB    "?OUT OF MEMORY$"
          DB    0
          DB    "?NOT IMPLEMENTED$"
          DB    5
          DB    "?ILLEGAL QUANTITY$"
          DB    11
          DB    "?DIVISION BY ZERO$"
          DB    6
          DB    "?OVERFLOW$"
          DB    3
          DB    "?RETURN WITHOUT GOSUB$"
          DB    1
          DB    "?NEXT WITHOUT FOR$"
          DB    15
          DB    "?STRING TOO LONG$"
