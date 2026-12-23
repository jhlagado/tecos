; Poll once per 16 line entries or
; frame returns. Use the same check
; in WAIT every 256 unsuccessful reads.
; The two matrix rows are active low.
; Looking directly leaves GET and
; INKEY$ in charge of the keyboard.

BrCount:  DB    16
KeyCount: DB    0
KeyBuf:   DS    8
Console:  DB    0
BreakMsg: DB    13,10,"Break in "
BreakLen  EQU   $-BreakMsg

brCheck:
  ld a,16
  ld (BrCount),a
  ld a,(Console)
  or a
  jr z,brSerial
  ld a,$FE       ; row 0, Ctrl
  in a,($FE)
  bit 1,a
  ret nz
  ld a,$EF       ; row 4, C
  in a,($FE)
  bit 6,a
  ret nz
  jr brStop
brSerial:
  push hl
  push bc
  push de
  call rawPoll
  cp 3
  jr z,brStop
  or a
  jr z,brBack
  ld b,a
  ld a,(KeyCount)
  cp 8           ; keep oldest keys
  jr nc,brBack
  ld e,a
  ld d,0
  inc a
  ld (KeyCount),a
  ld hl,KeyBuf
  add hl,de
  ld (hl),b
brBack:
  pop de
  pop bc
  pop hl
  ret

; Break bypasses ON ERROR. Release
; the display before printing and
; use the fault exit to roll back I/O.

brStop:
  ld sp,BzStkTop
  ld a,(RT_COL+1)
  or a
  call nz,RGFREE
  ld hl,(RT_CTX)
  ld (FaultNo),hl
  push hl
  ld hl,BreakMsg
  ld b,BreakLen
  jp erFull

; Keep the document name separately
; from BASIC's reusable file slot.
; HL points to the successful FCB.

docSet:
  ld de,DocName
  ld a,(hl)
  or a
  jr z,docBase
  add a,'A'-1
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
docBase:
  inc hl
  ld b,8
  call docPart
  ld a,(hl)
  and $7F
  cp 32
  jr z,docEnd
  ld a,'.'
  ld (de),a
  inc de
  ld b,3
  call docPart
docEnd:
  ld a,'$'
  ld (de),a
  jp edClean
docPart:
  ld a,(hl)
  inc hl
  and $7F
  cp 32
  jr z,docNext
  ld (de),a
  inc de
docNext:
  djnz docPart
  ret
