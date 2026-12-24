; Compare the values. WGroup ends as the
; list to call, or zero.
; Compiled programs use this file too,
; in WATCHRT.ASM.

  ld hl,0
  ld (WGroup),hl ; no list chosen
  ld hl,Watches
ywNext:
  call wNext
  jr z,ywEnd
  push hl
  inc hl
  inc hl
  ld c,(hl)
  inc hl
  ld b,(hl)      ; BC = its list
  inc hl
  push bc
  ex de,hl
  ld hl,(WGroup)
  ld a,h
  or l
  jr z,ywTest
  sbc hl,bc      ; OR cleared carry
  jr nz,ywSkip   ; not the one chosen
ywTest:
  ex de,hl
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = the cell
  inc hl
  ld a,(hl)
  res 7,(hl)
  inc hl         ; HL = the copy
  ld c,a
  res 7,c        ; its size, which is
  ld b,c         ; odd for a string
  rla            ; C: never compared
  bit 0,c
  jr z,ywOld
  ld a,(hl)      ; where the copy is
  inc hl
  ld h,(hl)
  ld l,a
ywOld:
  push hl
  push de
  jr c,ywNew     ; never compared
  bit 0,c
  jr z,ywByte
  ld a,(de)      ; the lengths
  ld b,a
  cp (hl)
  jr nz,ywNew
  or a
  jr z,ywTold
  call ywText    ; then the text
  call ywText
ywByte:
  call wSame
ywTold:
  jr z,ywKeep
ywNew:
  pop hl         ; the cell
  pop de         ; its copy
  ld b,0
  ldir
  pop bc
  ld (WGroup),bc
  jr ywBack
ywKeep:
  pop de
  pop hl
ywSkip:
  pop bc
ywBack:
  pop hl
  jr ywNext

