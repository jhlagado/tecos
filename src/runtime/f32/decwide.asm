; Unsigned integer helpers for the
; decimal converter and the formatter.
; A number is a little-endian byte span:
; a whole 128-byte buffer, 1024 bits,
; for the 128 entries, or its low A or
; B bytes for the SPAN and COUNT ones.
; Bytes above a span are neither read
; nor written. None of them allocates,
; and none touches IY or the alternate
; registers.

; Zero the 128 bytes at HL. HL ends
; after them. AF and B change.

DZ128:
  xor a          ; the fill byte
  ld b,128

DZLOOP:
  ld (hl),a
  inc hl         ; HL ends past them
  djnz DZLOOP
  ret

; Copy the 128 bytes at HL to DE. The
; two must not overlap. BC, DE, HL and
; the flags change.

DC128:
  ld bc,128      ; the whole buffer
  ldir
  ret

; Multiply the number at HL by 10 and
; add A, 0 to 9, over the whole buffer.
; CF on return means the result passed
; 1024 bits, its low bits kept. AF, BC,
; DE, HL and IX change.

DM128:
  ld b,128       ; the whole buffer

; As DM128, over the B bytes at HL, B
; from 1 to 128. CF means a carry out
; of the span. AF, BC, DE, HL and IX
; change. Two bytes of stack.

DMCOUNT:
  push hl
  pop ix         ; IX walks the span
  ld c,a         ; the first carry is A

DMLOOP:
  ld l,(ix+0)    ; HL = 10 x the byte
  ld h,0
  add hl,hl
  ld e,l
  ld d,h         ; DE = 2 x the byte
  add hl,hl
  add hl,hl
  add hl,de
  ld e,c         ; plus the carry in
  ld d,0
  add hl,de
  ld (ix+0),l    ; the new byte
  ld c,h         ; the carry out, 0..9
  inc ix
  djnz DMLOOP
  ld a,c         ; a carry out of
  or a           ; the top byte?
  ret z
  scf
  ret

; Shift the number at HL left B bits, B
; from 0 to 255, over the whole buffer.
; CF on return means a 1 bit left the
; top, and the shift stopped there. AF
; and BC change. DE and HL are kept.
; Two bytes of stack.

DL128:
  ld a,128       ; the whole buffer

; As DL128, over the A bytes at HL, A
; from 1 to 128.

DLSPAN:
  or a           ; CF clear for B = 0
  inc b
  dec b          ; B = 0?
  ret z

DLBIT:
  push hl        ; from the low byte
  ld c,a         ; the span's length
  or a           ; a 0 shifts in

DLLOOP:
  rl (hl)        ; the carry moves up
  inc hl
  dec c          ; keeps CF
  jr nz,DLLOOP
  pop hl         ; keeps CF
  ret c          ; a 1 fell off the top
  djnz DLBIT
  ret

; Shift the number at HL right one bit,
; over the whole buffer. CF is the bit
; shifted out. AF, B, DE and HL change.
; C is kept.

DR128:
  ld a,128       ; the whole buffer

; As DR128, over the A bytes at HL, A
; from 1 to 128.

DRSPAN:
  ld b,a         ; the byte count
  ld e,a
  dec e
  ld d,0
  add hl,de      ; HL = the top byte
  or a           ; a 0 shifts in

DRLOOP:
  rr (hl)        ; the carry moves down
  dec hl
  djnz DRLOOP
  ret

; Compare the number at HL with the one
; at DE over the whole buffer. CF means
; HL's is less, Z that they are equal.
; Nothing is written. AF, BC, DE and HL
; change.

DG128:
  ld a,128       ; the whole buffer

; As DG128, over the A bytes at each, A
; from 1 to 128.

DGSPAN:
  ld c,a
  ld b,0
  dec bc         ; BC = A - 1
  add hl,bc      ; HL's top byte
  ex de,hl
  add hl,bc      ; DE's top byte
  ex de,hl
  ld b,a         ; the byte count

DGLOOP:
  ld a,(de)
  ld c,a
  ld a,(hl)
  cp c           ; against DE's byte
  ret nz         ; the first difference
  dec hl
  dec de
  djnz DGLOOP
  ret            ; Z: equal

; Subtract the number at DE from the
; one at HL, in place, over the whole
; buffer. CF means a borrow out of the
; top, the result having wrapped. The
; two must not overlap. AF, BC, DE and
; HL change.

DS128:
  ld a,128       ; the whole buffer

; As DS128, over the A bytes at each, A
; from 1 to 128.

DSSPAN:
  ld b,a         ; the byte count
  or a           ; no borrow in

DSLOOP:
  ld a,(de)
  ld c,a         ; DE's byte
  ld a,(hl)
  sbc a,c        ; with the borrow
  ld (hl),a      ; the difference
  inc hl
  inc de
  djnz DSLOOP
  ret

; Count the significant bits of the
; number at HL: BC is 0 for zero, and
; at most 1024. Nothing is written. AF,
; DE and HL change.

DB128:
  ld de,127      ; the top byte's offset
  add hl,de
  ld bc,1024     ; if its top bit is set

DBSEEK:
  ld a,(hl)
  or a           ; a zero byte?
  jr nz,DBBYTE
  dec hl
  ld a,c         ; eight bits fewer
  sub 8
  ld c,a
  jr nc,DBTEST
  dec b

DBTEST:
  ld a,b         ; all bytes zero?
  or c
  ret z
  jr DBSEEK

DBBYTE:
  add a,a        ; its top 1 bit?
  ret c          ; BC = the length
  dec bc         ; a leading 0 bit
  jr DBBYTE
