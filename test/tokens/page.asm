; Indexed access to packed BASE rows.
; All routines may change AF BC DE HL.
; Valid rows are followed by 00 00.
; No absolute address survives an edit.

  ORG $0100
  DS $0400-$

; HL at header. Return HL at the next
; header, NZ. At EOF leave HL, Z.
advance:
  ld e,(hl)
  ld d,0
  ld a,e
  or a
  jr nz,addSize
  inc hl
  ld d,(hl)
  ld a,d
  or a
  jr nz,bigRow
  dec hl
  ret
bigRow:
  inc hl
  ld e,(hl)
addSize:
  add hl,de
  ret

; HL first header, DE reserved index.
; Clobbers alternate DE and HL.
; Return BC row count, HL at EOF.
; One pointer per 16 rows. Caller
; reserves ceil(rows/16) words.

index:
  ld (baseIx),de
  ld bc,0
  exx
  ld hl,(baseIx)
  exx
ixLoop:
  push hl
  call advance
  jr z,ixDone
  ld a,c
  and 15
  jr nz,ixMiss
  exx
  pop de
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  exx
  jr ixNext
ixMiss:
  pop de
ixNext:
  inc bc
  jr ixLoop
ixDone:
  pop de
  ld (rowCnt),bc
  ld (endPtr),hl
  ret

; BC zero-based row. Return carry if
; past EOF. The row at count is EOF.

seek:
  ld hl,(rowCnt)
  or a
  sbc hl,bc
  ret c
  ld hl,(endPtr)
  ret z
  ld a,c
  and 15
  ld h,b
  ld l,c
  ld b,4
ixShift:
  srl h
  rr l
  djnz ixShift
  add hl,hl
  ld de,(baseIx)
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  or a
  ret z
  ld b,a
ixStep:
  call advance
  djnz ixStep
  or a
  ret

; Replace [HL,DE) with BC bytes.
; top is exclusive, including EOF.
; limit is exclusive too. No writes
; to document or top on failure.
; The caller fills the gap only after
; successful preflight. Preserve IX.

splice:
  push hl
  add hl,bc
  jr c,noRoom
  ld (dst),hl
  ld hl,(top)
  or a
  sbc hl,de      ; bytes to move
  jr c,noRoom
  ld b,h
  ld c,l
  ld hl,(dst)
  add hl,bc
  jr c,noRoom
  ld de,(limit)
  or a
  sbc hl,de
  jr c,fits
  jr nz,noRoom
fits:
  add hl,de
  ld de,(top)
  ld (top),hl
  ld a,b
  or c
  jr z,moved
  or a
  sbc hl,de
  jr z,moved
  jr c,down
  ld hl,(top)
  ex de,hl
  dec hl
  dec de
  lddr
  jr moved
down:
  ex de,hl
  or a
  sbc hl,bc
  ld de,(dst)
  ldir
moved:
  pop hl
  or a
  ret
noRoom:
  pop hl
  scf
  ret

baseIx:   DW    0
rowCnt:   DW    0
endPtr:   DW    0
top:      DW    0
limit:    DW    0
dst:      DW    0
