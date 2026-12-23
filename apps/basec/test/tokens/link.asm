; Link validated packed rows. HL points
; at the first header. Return A zero
; only on success. On error HL points
; to the offending editor row.
; Scratch is two unaligned pages. The
; harness supplies their base in DE.
; All main registers change.

  ORG $0100
link:
  ld (table),de
  ld (first),hl
  ld hl,0
  ld (pending),hl
  xor a
  ld (pageNo),a
  ld (renMode),a

; Collect unresolved operands once.
; Each disposable address contains the
; next address field. The last is zero.
; Symbol words are never overwritten.

  ld hl,(first)
collect:
  call header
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
  jr z,collect
  cp 32
  jr c,operand
  cp $83         ; DATA
  jr z,counted
  cp $8F         ; REM owns the rest
  jr z,skipRow
  cp $96         ; DEF workspace
  jr nz,token
  ld de,18
  jr advance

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

  ld a,(renMode)
  or a
  jp nz,copyNo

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
  ld a,(renMode)
  or a
  ret nz
begin:
  ld a,$FF
  ld (nextPage),a
  ld hl,(table)
  ld (hl),0
  ld d,h
  ld e,l
  inc de
  ld bc,511
  ldir
  ld hl,(first)
indexRow:
  call header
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
  ld hl,(table)
  add hl,de
  add hl,de
  ret

; HL points to the previous link.
; Keep references for later pages.
; Splice matches out before caching
; the header in their address field.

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
  push de        ; previous link
  push hl        ; current link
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
  ld hl,(first)
findRow:
  call header
  ld hl,(after)
  ld de,(pending)
  or a
  sbc hl,de
  add hl,de
  jr c,findRow
  ld a,3         ; undefined label
  jp fault

; HL at header. Return Z at EOF, else
; DE = number, HL at body, NZ.
; An extended length is relative to
; its low byte, two past the header.

header:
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

; Commit only after successful linking
; and editor checks for range, disarm,
; spelling space and line length.
; HL first header, DE start, BC step.
; First rewrite definitions. Addresses
; stay valid until all uses are copied.

renum:
  ld (first),hl
  ld (newNo),de
  ld (stride),bc
  ld a,1
  ld (renMode),a
renRow:
  call header
  jr z,renUses
  ld a,d
  inc a
  jr z,renNext    ; blank
  ld de,(newNo)
  dec hl
  ld (hl),d
  dec hl
  ld (hl),e
  ld hl,(stride)
  add hl,de
  ld (newNo),hl
renNext:
  ld hl,(after)
  jr renRow
renUses:
  ld hl,(first)
  jp collect

; HL at the old symbolic word.
; The cache points at the target header.

copyNo:
  push hl
  inc hl
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  ld a,(hl)
  inc hl
  or a
  jr nz,renShort
  inc hl
  inc hl
renShort:
  ld e,(hl)
  inc hl
  ld d,(hl)
  pop hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  inc hl
  inc hl
  jp token

newNo:    DW    0
stride:   DW    0
renMode:  DB    0
first:    DW    0
current:  DW    0
after:    DW    0
table:    DW    0
pending:  DW    0
pageNo:   DB    0
nextPage: DB    0
