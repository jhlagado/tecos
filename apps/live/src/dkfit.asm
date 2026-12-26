; Guest RAM belongs to the converter
; while the stopped program is on disk.
; HL type of checked COM or staged COM.

imgOpen:
  ld de,Types    ; working image has
  or a           ; a header record
  sbc hl,de
  ld a,0
  jr nz,.plain
  inc a

.plain:
  add hl,de
  ld (ImgSkip),a
  ld a,$FF
  ld (ImgTag),a
  ld de,ImFcb
  jp imOpen

; PjLen is bounded by Ceiling - $100.
; Validate file length before DMA.
; Return DE checksum and carry clear.

imgLoad:
  ld de,ImFcb
  ld c,F_SIZE
  call BDOS
  ld hl,(PjLen)
  ld de,127
  add hl,de
  add hl,hl      ; H = records
  ld a,(ImgSkip)
  add a,h
  ld h,a
  ld a,(ImFcb+33)
  ld (ImgRecs),a
  cp h
  scf
  ret nz
  ld hl,(ImFcb+34)
  ld a,h
  or l
  scf
  ret nz
  ld a,(ImgSkip)
  ld l,a
  ld h,0
  ld bc,$100

.read:
  ld a,(ImgRecs)
  cp l
  jr z,.done
  push hl
  push bc
  ld de,ImFcb
  call recRead
  pop bc
  pop hl
  ret c
  inc hl
  ld a,c
  add a,128
  ld c,a
  jr nc,.read
  inc b
  jr .read

.done:
  call tSum
  or a
  ret
ImgSkip:  DB    0
ImgRecs:  DB    0
