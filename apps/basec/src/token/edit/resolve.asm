; Link validated packed rows. HL points
; at the first lkheader. Return A zero
; only on success. On error HL points
; to the offending editor row.
; Scratch is two unaligned pages. The
; harness supplies their base in DE.
; All main registers change.


lklink:
  ld hl,0
  ld (pending),hl
  xor a
  ld (pageNo),a

; Collect unresolved operands once.
; Each disposable address contains the
; next address field. The last is zero.
; Symbol words are never overwritten.

  ld hl,(Win)
collect:
  call lkheader
  jp z,walkEnd
  ld a,d
  inc a          ; raw row is FFFF
  jr nz,token
rawText:
  ld de,(after)
rawLoop:
  or a
  sbc hl,de
  add hl,de
  jr z,collect
  ld a,(hl)
  inc hl
  cp 32
  jr z,rawLoop
  cp 9
  jr z,rawLoop
  ld a,1         ; unfinished line
  jp fault

token:
  ld a,(hl)
  or a
  jr z,skipRow
  cp 13
  jr z,lkRef
  and $FE        ; 10 and 11 hex
  cp 16
  jr z,lkRef
  call tokSkip   ; REM stops at the end
  jr token

skipRow:
  ld hl,(after)
  jr collect

; 0D, 10 and 11 hex are references. Past
; the BASIC number is the address field.

lkRef:
  inc hl
  inc hl
  inc hl
  ld de,(pending)
  ld (pending),hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  jr token

; Index definitions one high byte at
; a time. Skip gaps between pages.
; Visit even unreferenced definitions.

walkEnd:
begin:
  ld a,$FF
  ld (nextPage),a
  ld hl,PkCanon
  ld (hl),0
  ld d,h
  ld e,l
  inc de
  ld bc,511
  ldir
  ld hl,(Win)
indexRow:
  call lkheader
  jr z,resolve
  ld a,(pageNo)
  cp d
  jr z,insert
  jr nc,other
  ld a,(nextPage)
  cp d
  jr c,other
  ld a,d
  ld (nextPage),a
other:
  ld hl,(after)
  jr indexRow

insert:
  call slot
  ld a,(hl)
  inc hl
  or (hl)
  jr nz,dupLine
  ld de,(current)
  ld (hl),d
  dec hl
  ld (hl),e
  jr other
dupLine:
  ld a,2
fault:
  ld hl,(current)
  ret

; DE has the label. HL returns a slot.

slot:
  ld d,0
  ld hl,PkCanon
  add hl,de
  add hl,de
  ret

; HL points to the previous lklink.
; Keep references for later pages.
; Splice matches out before caching
; the lkheader in their address field.

resolve:
  ld hl,pending
follow:
  ld e,(hl)
  inc hl
  ld d,(hl)
  dec hl
  ld a,d
  or e
  jr z,lkMore
  ex de,hl       ; HL at address field
  dec hl
  ld a,(pageNo)
  cp (hl)
  inc hl
  jr nz,follow
  push de        ; previous lklink
  push hl        ; current lklink
  dec hl
  dec hl
  ld e,(hl)
  call slot
  ld c,(hl)
  inc hl
  ld b,(hl)
  pop hl
  pop de
  ld a,b
  or c
  jr z,follow    ; absent, retain
  ld a,(hl)
  ld (de),a
  ld (hl),c
  inc hl
  inc de
  ld a,(hl)
  ld (de),a
  ld (hl),b
  dec de
  ex de,hl
  jr follow

lkMore:
  ld a,(nextPage)
  cp $FF
  jr z,lkFin
  ld (pageNo),a
  jp begin
lkFin:
  ld hl,(pending)
  ld a,h
  or l
  ret z

; The list is in reverse source order.
; Locate the first missing reference.

lastLink:
  ld e,(hl)
  inc hl
  ld d,(hl)
  dec hl
  ld a,d
  or e
  jr z,locate
  ex de,hl
  jr lastLink
locate:
  ld (pending),hl
  ld hl,(Win)
findRow:
  call lkheader
  ld hl,(after)
  ld de,(pending)
  or a
  sbc hl,de
  add hl,de
  jr c,findRow
  ld a,3         ; undefined label
  jr fault

; HL at lkheader. Return Z at EOF, else
; DE = number, HL at body, NZ.
; An extended length is relative to
; its low byte, two past the lkheader.

lkheader:
  ld (current),hl
  ld e,(hl)
  ld d,0
  ld a,e
  or a
  jr nz,gotSize
  inc hl
  ld d,(hl)
  ld a,d
  or a
  ret z
  inc hl
  ld e,(hl)
gotSize:
  push hl
  add hl,de
  ld (after),hl
  pop hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ret

