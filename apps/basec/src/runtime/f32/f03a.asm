; Part of the private f32 core, not a
; public interface.

; Addition works in the registers. The
; larger magnitude, a, is put in DEHL
; and the smaller, b, in DE'HL'. b's
; 24-bit significand is shifted down to
; line up with a's, the bits that fall
; off going into a guard byte whose
; lowest bit is sticky: it is set if
; any 1 went past it. The significands
; are added, or subtracted when the
; signs differ, and the guard byte
; rounds the result.

; Add DE'HL' to DEHL, both finite
; normals or zeros, rounding to nearest
; with ties to even. The sum takes the
; sign of the larger magnitude, but an
; exact cancellation gives +0, and a
; difference too small for a normal
; gives +0 as well. Returns DEHL. AF,
; BC and the alternates change.
; Overflow jumps to TRAP_FOV.

FADD:

; Compare the magnitudes as integers,
; sign bits masked off: finite f32 bit
; patterns order as their magnitudes
; do. C and C' take the masked top
; bytes.

  ld a,d         ; left top byte
  and $7F        ; without its sign
  ld c,a
  exx
  ld a,d         ; right top byte
  and $7F        ; without its sign
  ld c,a
  exx
  ld a,l         ; left - right, from
  exx            ; the low byte up
  sub l
  exx
  ld a,h
  exx
  sbc a,h        ; byte 1
  exx
  ld a,e
  exx
  sbc a,e        ; byte 2
  exx
  ld a,c         ; the masked top bytes,
  exx            ; ending in the right's
  sbc a,c        ; set, CF: left smaller
  exx
  jr nc,L3A00

; The left is the smaller: exchange the
; two through the stack, so that DEHL
; is a.

  push de        ; the left's high
  push hl        ; and low words
  exx
  ex (sp),hl     ; its low word across
  ex de,hl
  pop bc         ; BC = the right's low
  ex (sp),hl     ; its high word across
  ex de,hl       ; DE'HL' = the left
  push bc        ; the right's low
  exx
  pop hl
  pop de         ; DEHL = the right

; C = b's exponent. A zero b leaves a
; as the sum.

L3A00:
  exx
  ld a,e         ; b's middle byte
  add a,a        ; exponent bit 0
  ld a,d
  adc a,a        ; A = b's exponent
  exx
  ret z          ; b is zero
  ld c,a         ; kept for the shift

; B = a's exponent. When b is 26 or
; more places below, it cannot change
; a, even by rounding.

  ld a,e         ; a's middle byte
  add a,a        ; exponent bit 0
  ld a,d
  adc a,a        ; A = a's exponent
  ld b,a         ; kept to the end
  sub c          ; places to shift b
  cp 26          ; too small to count?
  ret nc
  ld c,a         ; C = the places

; D' bit 7 is set when the signs
; differ, and D keeps a's sign alone.

  ld a,d
  exx
  xor d          ; unlike signs?
  and $80
  ld d,a         ; D': bit 7 if unlike
  exx
  ld a,d
  and $80        ; a's sign
  ld d,a         ; D: the sum's sign

; b's significand is E'H'L' with the
; hidden bit set, and B' its guard
; byte. C' collects the sticky bits. A
; byte at a time first, then singly.

  ld a,c         ; the places
  exx
  set 7,e        ; b's hidden bit
  ld bc,0        ; guard and sticky

L3A01:
  cp 8           ; a whole byte to go?
  jr c,L3A02
  push af        ; the places
  ld a,c
  or b           ; the old guard byte
  ld c,a         ; is sticky now
  pop af
  ld b,l         ; down one byte
  ld l,h
  ld h,e
  ld e,0         ; zeros come in
  sub 8          ; eight fewer places
  jr L3A01

L3A02:
  or a           ; no single places?
  jr z,L3A05

L3A03:
  srl e          ; down one place
  rr h
  rr l
  rr b           ; CF = the bit lost
  jr nc,L3A04
  set 0,c        ; sticky

L3A04:
  dec a          ; one place fewer
  jr nz,L3A03

; Any sticky bit goes into the guard
; byte's lowest bit.

L3A05:
  ld a,c
  or a           ; anything lost?
  jr z,L3A06
  set 0,b        ; sticky in the guard

L3A06:
  bit 7,d        ; unlike signs?
  exx
  set 7,e        ; a's hidden bit
  jr nz,L3A09

; Like signs: a + b. A carry out of
; bit 23 moves the sum down a place
; and the exponent up one.

  ld a,l
  exx
  add a,l        ; the low bytes
  exx
  ld l,a         ; the sum's low byte
  ld a,h
  exx
  adc a,h        ; the middle bytes
  exx
  ld h,a
  ld a,e
  exx
  adc a,e        ; the top bytes
  exx
  ld e,a         ; CF: past bit 23
  jr nc,L3A0C
  rr e           ; the carry comes in
  rr h
  rr l           ; CF = the bit lost
  exx
  rr b           ; the guard byte too
  jr nc,L3A07
  set 0,b        ; the lost bit: sticky

L3A07:
  exx
  inc b          ; the exponent
  ld a,b
  inc a          ; 255 is too large
  jr nz,L3A0C

L3A08:
  jp TRAP_FOV    ; does not return

; Unlike signs: a - b, from the guard
; byte up. a is the larger, so no
; borrow leaves the top.

L3A09:
  exx
  xor a
  sub b          ; 0 - the guard byte
  ld b,a         ; CF: a borrow up
  exx
  ld a,l
  exx
  sbc a,l        ; the low bytes
  exx
  ld l,a         ; the low byte
  ld a,h
  exx
  sbc a,h        ; the middle bytes
  exx
  ld h,a
  ld a,e
  exx
  sbc a,e        ; the top bytes
  exx
  ld e,a         ; A = the top byte
  or h
  or l
  exx
  or b           ; all 32 bits zero?
  exx
  jr z,L3A0F     ; exact cancellation

; Bring the leading 1 back to bit 23,
; a place at a time, the guard byte's
; bits coming up behind.

L3A0A:
  bit 7,e        ; there already?
  jr nz,L3A0C
  exx
  sla b          ; the guard byte's top
  exx
  adc hl,hl      ; comes into the low
  rl e           ; and on to the top
  dec b          ; the exponent
  jr nz,L3A0A
  jr L3A0F       ; too small: +0

; Round on the guard byte: below 80h
; down, above it up, and exactly 80h
; to the even significand.

L3A0C:
  exx
  ld a,b         ; the guard byte
  exx
  cp $80
  jr c,L3A0E     ; below half
  jr nz,L3A0D    ; above half
  bit 0,l        ; a tie: even stays
  jr z,L3A0E

L3A0D:
  inc l          ; one unit in the last
  jr nz,L3A0E    ; place, carried up
  inc h
  jr nz,L3A0E
  inc e          ; past all 24 bits?
  jr nz,L3A0E
  ld e,$80       ; 2^24: the leading bit
  inc b          ; and the exponent up
  ld a,b
  inc a          ; 255 is too large
  jr z,L3A08

; Pack: the exponent's bit 0 over the
; hidden bit, the rest under the sign.

L3A0E:
  res 7,e        ; drop the hidden bit
  srl b          ; exponent bit 0 to CF
  jr nc,L3A10
  set 7,e        ; into E's top bit

L3A10:
  ld a,b         ; exponent bits 7..1
  or d           ; and the sign
  ld d,a
  ret

L3A0F:
  ld de,0        ; +0
  ld h,d
  ld l,d         ; all four bytes
  ret
