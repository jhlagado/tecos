; HL = cursor, DE = count and BC = top
; of IX's panel. Z, and A zero: no
; files. NC.

panLoad:
  ld l,(ix+PCUR)
  ld h,(ix+PCUR+1)
  ld e,(ix+PCNT)
  ld d,(ix+PCNT+1)
  ld c,(ix+PTOP)
  ld b,(ix+PTOP+1)
  ld a,d
  or e
  ret

; Moves. Each leaves the cursor in HL
; and a top row in BC for panFix.

upKey:
  rst panLd
  ld a,h
  or l
  ret z          ; at the first
  dec hl
  jr panFix

markKey:
  rst panLd
  ret z          ; no files
  call markAt
  xor (hl)       ; toggle it
  ld (hl),a

downKey:
  rst panLd
  inc hl
  rst subDE
  ret nc         ; at the last
  add hl,de
  jr panFix

pgUpKey:
  rst panLd
  call less4
  push hl
  ld h,b
  ld l,c
  call less4
  ld b,h
  ld c,l
  pop hl
  jr panFix

pgDnKey:
  rst panLd
  ret z          ; no files
  ld a,(Page)

.pg:
  inc hl
  inc bc
  dec a
  jr nz,.pg      ; a page on
  rst subDE
  add hl,de
  jr c,panFix
  jr endAt       ; the last file

homeKey:
  ld hl,0
  jr panAt

endKey:
  rst panLd
  ret z          ; no files

endAt:
  ex de,hl
  dec hl         ; the last file

; The same with the top row kept, or
; HL's when HL is out of view.

panTo:
  ld c,(ix+PTOP)
  ld b,(ix+PTOP+1)
  push hl
  or a
  sbc hl,bc
  call past
  pop hl
  jr nc,panFix

; The same with HL the top row too.

panAt:
  ld b,h
  ld c,l

; Store cursor HL with a top row that
; keeps it in view, the screen full
; where the files allow: at most the
; count less a page, then moved to the
; cursor.

panFix:
  push hl
  ld l,(ix+PCNT)
  ld h,(ix+PCNT+1)
  call less4     ; the highest top
  or a
  sbc hl,bc
  jr nc,.low     ; BC is no higher
  add hl,bc
  ld b,h
  ld c,l

.low:
  pop hl
  ld d,h
  ld e,l         ; DE: the cursor
  or a
  sbc hl,bc
  jr c,.up       ; above the top
  call past
  jr nc,.store   ; on the screen
  push de
  ex de,hl
  inc hl
  call less4
  pop de
  ld b,h
  ld c,l         ; on the last row
  jr .store

.up:
  ld b,d
  ld c,e         ; cursor on row 0

.store:
  ld (ix+PCUR),e
  ld (ix+PCUR+1),d
  ld (ix+PTOP),c
  ld (ix+PTOP+1),b
  ret

; CY: HL rows from the top is out of
; view.

past:
  ld a,h
  or a
  scf
  ret nz
  ld a,(Page)
  dec a
  cp l
  ret

; HL less a page, or zero. Changes A
; and DE.

less4:
  ld a,(Page)
  ld e,a
  ld d,0
  rst subDE
  ret nc
  ld hl,0
  ret

; Row DE for file HL of IX's panel, in
; blank cells: on the LCD one marker,
; NAME.EXT in twelve cells, a gap and
; the size in six. On a terminal the
; cursor and the mark have a cell each
; and the name's end meets the size. A
; row past the last file stays blank.

drawRow:
  ld (RowPtr),de
  call inCnt
  ret nc         ; past the last
  push hl
  push hl
  rst panLd     ; HL: the cursor, NC
  pop de
  rst subDE
  ld c,0
  jr nz,.mark
  ld c,4         ; the triangle

.mark:
  ex de,hl
  call markAt
  and (hl)
  jr z,.cell
  set 1,c        ; the small mark, or 6

.cell:
  ld hl,(RowPtr)
  rst isTerm
  jr z,.one      ; the LCD's one cell
  bit 2,c
  jr z,.star
  ld (hl),4      ; the cursor's cell
  res 2,c

.star:
  inc hl

.one:
  ld a,c
  or a
  jr z,.name     ; left a space
  ld (hl),a

.name:
  inc hl
  ex (sp),hl     ; keep the name cells
  call entAddr   ; HL: the file's entry
  pop de         ; DE: the name cells
  push hl
  call nameAt
  pop hl
  ld bc,11
  add hl,bc

; The size of the records at HL, three
; bytes, in the last cells of row
; (RowPtr). NC.

sizeOf:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  ld c,(hl)      ; CDE: records
  ld a,c
  or a
  jr nz,.kilo
  ld hl,-7813    ; a million bytes
  add hl,de
  jr c,.kilo
  ex de,hl
  ld b,7

.by2:
  add hl,hl
  rl c
  djnz .by2      ; times 128
  push hl
  ld hl,(RowPtr)
  ld de,20
  add hl,de
  ex de,hl
  pop hl
  jr putNum

; A million bytes or more: kilobytes,
; rounded up, and K.

.kilo:
  ld hl,7
  add hl,de
  jr nc,.k8
  inc c

.k8:
  ld b,3

.shr:
  srl c
  rr h
  rr l
  djnz .shr      ; records / 8
  push hl
  ld hl,(RowPtr)
  ld de,19
  add hl,de
  ld (hl),'K'
  ex de,hl
  pop hl

; CHL in decimal, its last digit in the
; cell before DE, which ends at the
; first. C and HL end 0. Changes A, B.
; Below 256, as the last two or three
; digits always are, the tens are
; counted off, which is quicker.

putNum:
  ld a,c
  or h
  jr nz,.long
  ld a,l
  ld l,$FF

.ten:
  inc l
  sub 10
  jr nc,.ten
  add a,10+'0'
  jr .digit

.long:
  xor a          ; the remainder
  ld b,24

.bit:
  add hl,hl
  rl c
  rla
  cp 10
  jr c,.next
  sub 10
  inc l          ; a quotient bit

.next:
  djnz .bit
  add a,'0'

.digit:
  dec de
  ld (de),a
  ld a,h
  or l
  or c
  jr nz,putNum
  ret

; Note A to DE, whose cells are blank.

note:
  ld hl,Notes
  jp textA

; (Src)'s NAME.EXT to DE.

srcAt:
  push de
  call srcEnt
  pop de

; NAME.EXT of the entry at HL to DE,
; DE left past it.

nameAt:
  ld b,8
  call copyNs    ; the name
  ld a,(hl)
  cp SPACE
  ret z          ; no type
  ld a,'.'
  ld (de),a
  inc de
  ld b,3

; B bytes from HL to DE, spaces left
; out. HL moves on B.

copyNs:
  ld a,(hl)
  inc hl
  cp SPACE
  jr z,.skip
  ld (de),a
  inc de

.skip:
  djnz copyNs
  ret
