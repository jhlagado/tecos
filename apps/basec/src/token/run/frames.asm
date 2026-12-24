; Five bytes shared by all frames.
; tag, token, line. Add cell and two
; words for integers. Floats also keep
; limit, step, count and last value.

head      EQU   RT_CTX+6
fEnd      EQU   RT_CTX+20

more:
  ld hl,(fEnd)
  push ix
  pop bc
  or a
  sbc hl,bc
  ret

past:
  ld bc,11
  ld a,(ix+0)
  cp 2
  jr z,addIx
  ld c,25
addIx:
  add ix,bc
  ret

; DE zero means the nearest loop.
; Never search across a subroutine.

seek:
  ld ix,(head)
seekAt:
  call more
  jr z,noLoop
  ld a,(ix+0)
  or a
  jr z,noLoop
  ld a,d
  or e
  ret z
  ld a,e
  cp (ix+5)
  jr nz,seekOn
  ld a,d
  cp (ix+6)
  ret z
seekOn:
  call past
  jr seekAt
noLoop:
  or 1
  ret

; Push at IX, returning with a saved
; line and continuation from BodyAt.

reserve:
  add ix,bc
  push ix
  pop hl
  ld de,(Varend)
  or a
  sbc hl,de
  jp c,outMem
  ld (head),ix
  ld (ix+0),a
  ld hl,(BodyAt)
  ld (ix+1),l
  ld (ix+2),h
  ld hl,(CurLine)
  ld (ix+3),l
  ld (ix+4),h
  ret

; HL is where the routine returns to. A
; YIELD there needs its colon, but YIELD
; enters below with its own address.

subFrame:
  ld a,(hl)
  cp $E2
  jp z,synErr
yldFrame:
  ld (BodyAt),hl
  ld ix,(head)
  xor a
  ld bc,-5
  jr reserve

popSub:
  ld ix,(head)
subFind:
  call more
  jr z,missing
  ld a,(ix+0)
  or a
  jr z,gotSub
  call past
  jr subFind
gotSub:
  push ix
  ld bc,5
  add ix,bc
  ld (head),ix
  pop ix
  jr resumeAt
missing:
  call rtMsg
          DB    3

resumeAt:
  ld l,(ix+3)
  ld h,(ix+4)
  ld (CurLine),hl
  ld a,(hl)
  inc hl
  or a
  jr nz,frameNo
  inc hl
  inc hl
frameNo:
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld (RT_CTX),de
  ld hl,BrCount
  dec (hl)
  call z,brCheck

; A newly entered FOR already owns
; the current line and its number.
forBody:
  ld hl,VStk
  ld (RT_CTX+8),hl
  ld l,(ix+1)
  ld h,(ix+2)
  ld a,(hl)
  cp $E2         ; back to a YIELD
  jp z,runStmt
  jp stmtTest

xfPush:
  ld a,(hl)
  cp $E2         ; YIELD with no colon
  jp z,synErr
  ld (BodyAt),hl
  ld a,d
  or e
  jr nz,stepOk
  ld de,oneF
stepOk:
  push de
  ld de,(ForCell)
  call seek
  jr nz,fNew
  call past
  jr fFound
fNew:
  ld ix,(head)
fFound:
  ld a,(ForKind)
  ld bc,-11
  cp 2
  jr z,room
  ld bc,-25
room:
  call reserve
  ld hl,(ForCell)
  ld (ix+5),l
  ld (ix+6),h
  ld a,(ix+0)
  cp 2
  jr nz,fFloat
  push ix
  pop hl
  ld de,7
  add hl,de
  ex de,hl
  ld hl,limitF
  push de
  call F32I16
  pop de
  inc de
  inc de
  pop hl
  call F32I16
  jr forBody
fFloat:
  push ix
  pop hl
  ld de,11
  add hl,de
  ex de,hl
  ld hl,limitF
  ld bc,4
  ldir
  pop hl
  ld bc,4
  ldir
  ld hl,(ForCell)
  call FPWHOLE
  jp c,forBody
  ld (ix+19),e
  ld (ix+20),d
  push ix
  pop hl
  ld de,11
  add hl,de
  call FPWHOLE
  jp c,forBody
  ld (ix+7),e
  ld (ix+8),d
  call FPWHOLE
  jp c,forBody
  ld (ix+9),e
  ld (ix+10),d
  ld (ix+0),3
  call copyLast
  jp forBody
copyLast:
  push ix
  pop de
  ld hl,21
  add hl,de
  ex de,hl
  ld l,(ix+5)
  ld h,(ix+6)
  jp copy4

xnCall:
  ld (NxPtr),hl
  call seek
  jr z,gotLoop
xnFail:
  call rtMsg
          DB    1
gotLoop:
  ld (head),ix
xnTop:
  ld c,(ix+5)
  ld b,(ix+6)
  ld a,(ix+0)
  cp 2
  jr c,slowAdd
  jr nz,counted
  ld a,(bc)
  ld l,a
  inc bc
  ld a,(bc)
  ld h,a
  dec bc
  ld e,(ix+9)
  ld d,(ix+10)
  or a
  adc hl,de
  jp pe,QHOOK
  ld a,l
  ld (bc),a
  inc bc
  ld a,h
  ld (bc),a
  jp testWord
counted:
  push ix
  pop hl
  ld de,21
  add hl,de
  ld d,4
stillInt:
  ld a,(bc)
  cp (hl)
  jr nz,toFloat
  inc hl
  inc bc
  dec d
  jr nz,stillInt
  ld l,(ix+19)
  ld h,(ix+20)
  ld e,(ix+9)
  ld d,(ix+10)
  or a
  adc hl,de
  jp pe,toFloat
  ld (ix+19),l
  ld (ix+20),h
  push de
  push hl
  ld (FORWRD),hl
  ld hl,FORWRD
  ld e,(ix+5)
  ld d,(ix+6)
  call I16F32
  call copyLast
  pop hl
  pop de
  jr testWord
toFloat:
  ld (ix+0),1
slowAdd:
  push ix
  pop hl
  ld de,15
  add hl,de
  ex de,hl
  ld l,(ix+5)
  ld h,(ix+6)
  xor a
  call F32BIN
  ld l,(ix+5)
  ld h,(ix+6)
  ld de,FORCTMP
  ld bc,4
  ldir
  push ix
  pop hl
  ld de,11
  add hl,de
  ex de,hl
  ld hl,FORCTMP
  ld a,(ix+17)
  and 128
  ld b,a
  ld a,(ix+18)
  and 127
  or b
  ld a,2
  jr z,which
  ld a,1
  bit 7,(ix+18)
  jr z,which
  ld a,4
which:
  call F32CMP
  ld a,(FORCTMP+3)
  or a
  jr nz,finished
  jp resumeAt
testWord:

; Bias both signed words. Carry now
; means the sum is below the limit.

  ld a,h
  xor $80
  ld h,a
  ld a,(ix+8)
  xor $80
  ld b,a
  ld c,(ix+7)
  sbc hl,bc
  jr z,equalLim
  sbc a,a        ; FF if below
  xor d          ; opposite signs run
  jp m,resumeAt
  ld a,d
  or e           ; zero step, unequal
  jp z,resumeAt
  jr finished
equalLim:
  ld a,d
  or e
  jp nz,resumeAt
finished:
  call past
  ld (head),ix
  jp nextItem
oneF:     DB    0,0,128,63

FPWHOLE:
  push hl        ; the value
  inc hl
  inc hl
  ld a,(hl)
  rla            ; exponent bit 0
  inc hl
  ld a,(hl)
  adc a,a        ; A = the exponent
  pop hl
  cp 142         ; 32768 or more?
  ccf
  ret c
  push hl        ; the value again
  ld de,FORWRD
  call F32I16    ; rounded down
  ld hl,FORWRD
  ld de,FORCTMP
  call I16F32    ; and back to f32
  pop hl
  ld de,FORCTMP
  ld b,4         ; the same four bytes?

FPWSAME:
  ld a,(de)
  cp (hl)        ; whole if they match
  scf
  ret nz         ; carry: not whole
  inc hl
  inc de
  djnz FPWSAME   ; all four match
  ld de,(FORWRD)
  or a           ; carry clear
  ret
