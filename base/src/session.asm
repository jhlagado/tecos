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

DocName:  DB    "Untitled$"
          DS    6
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

; Number new lines on demand. Only
; generate at the end of the program.
; Leave a bare final line empty until
; its first printable character.

AutoNum:  DB    0
edAuto:
  ld a,(AutoNum)
  xor 1
  ld (AutoNum),a
  jp edShow
edPrefix:
  cp 33          ; manual indentation
  ret c
  sub '0'        ; or a typed number
  cp 10
  ret c
  ld hl,(Anchor)
  ld a,h
  or l
  ret nz
  ld a,(AutoNum)
  or a
  ret z
  ld hl,(Cursor)
  ld a,(hl)
  cp 26
  ret nz
  ld de,(LinePtr)
  or a
  sbc hl,de
  ret nz
  ex de,hl
autoPrev:
  ld de,TextBase
  or a
  sbc hl,de
  add hl,de
  ld de,0
  jr z,autoAdd
  dec hl
  call edHome
  push hl
  call tdSpace
  pop hl
  cp 13
  jr z,autoPrev
  sub '0'
  cp 10
  ret nc
  call edReadNo
autoAdd:
  ex de,hl
  ld de,10
  add hl,de
  ret c
  ld de,64000
  or a
  sbc hl,de
  ret nc
  add hl,de
  ld de,DecBuf
  call wDec
  ld a,32
  ld (de),a
  inc c
  ld b,0
  ld hl,(TextEnd)
  add hl,bc
  inc hl         ; first typed character
  ld de,(Clip)
  or a
  sbc hl,de
  jp nc,edFull
  ld hl,DecBuf
autoPut:
  ld a,(hl)
  push hl
  push bc
  call edSpace
  pop bc
  pop hl
  inc hl
  dec c
  jr nz,autoPut
  xor a
  ld (Column),a  ; redraw prefix
  ret
