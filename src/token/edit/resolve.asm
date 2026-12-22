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
  ld (UseMath),a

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
  inc hl
  or a
  jr z,skipRow
  cp 32
  jr c,operand
  cp $83         ; DATA
  jr z,counted
  cp $8F         ; REM owns the rest
  jr z,skipRow
  cp $96         ; DEF workspace
  jr nz,maths
  ld de,18
  jr advance

; Note a power or a maths function. BBh is
; RND, which the interpreter has.
maths:
  cp $AE
  jr z,needed
  cp $BA
  jr c,token
  cp $C2
  jr nc,token
  cp $BB
  jr z,token
needed:
  ld (UseMath),a
  jr token

skipRow:
  ld hl,(after)
  jr collect

operand:
  cp 8
  jr c,oneByte   ; name
  jr z,twoBytes
  cp 9           ; CALL register
  jr z,oneByte
  cp 10          ; literal
  jr z,counted
  cp 11          ; small integer
  jr z,oneByte
  cp 12          ; decimal
  jr z,decimal
  cp 14          ; cached decimal
  jr z,decimal
  cp 18          ; type declaration
  jr z,counted

; 0D, 10 and 11 hex are references.

  inc hl
  inc hl         ; past BASIC number
  ld de,(pending)
  ld (pending),hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  jp token

decimal:
  ld de,4        ; decimal value cache
  ld c,(hl)
  ld b,0
  add hl,bc
  inc hl
  jr advance
counted:
  ld e,(hl)
  ld d,0
  inc hl
advance:
  add hl,de
  jp token
twoBytes:
  inc hl
oneByte:
  inc hl
  jp token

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
  jr z,more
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

more:
  ld a,(nextPage)
  cp $FF
  jr z,finished
  ld (pageNo),a
  jp begin
finished:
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

