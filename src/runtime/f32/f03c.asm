; Part of the private f32 core, not a
; public interface.

; Multiply DEHL by DE'HL', both finite
; normals or zeros, rounding to nearest
; with ties to even. Either factor 0
; gives a zero signed by the signs'
; XOR. The 24-bit mantissas multiply to
; 48 bits by shift and add, and the top
; 32 go to FP_PACK with the rest as a
; sticky bit. Returns DEHL. DE'HL' is
; preserved. AF, BC, B' and IY change
; and FP_VAR is written. Overflow jumps
; to TRAP_FOV. Underflow gives zero.

FMUL:
  call FP_UNPK   ; for exponents, signs
  ld a,(iy+10)   ; SR = SA xor SB
  xor (iy+11)
  ld (iy+12),a
  ld a,(iy+9)    ; XB
  or a           ; the right is 0
  jr z,L3C00
  ld c,a
  ld a,(iy+8)    ; XA
  or a           ; the left is 0
  jr z,L3C00

; XR = XA + XB - 127 as a 16-bit value
; in B and A. It names a leading
; product bit at M bit 30, which is
; 1.0 times 1.0.

  ld b,0
  add a,c        ; XA + XB
  jr nc,L3C01
  inc b          ; the carry

L3C01:
  sub 127        ; less one bias
  jr nc,L3C02
  dec b          ; the borrow

L3C02:
  ld (iy+13),a   ; XR
  ld (iy+14),b

; The multiplicand is the left's 24-bit
; mantissa, read from the packed value
; with its hidden bit, in C, D and E.
; The product's high 24 bits build in
; A, H and L.

  ld a,e         ; fraction 22..16
  or $80         ; and the hidden bit
  ld c,a
  ex de,hl       ; the low 16 bits
  xor a          ; product high 24 = 0
  ld h,a
  ld l,a

; The multiplier is the right's mantissa
; in E', H' and L'. A copy is worked on
; so the caller's DE'HL' can be put
; back. Its bits leave at the bottom as
; the product's low 24 bits come in at
; the top.

  exx
  push de        ; the caller's DE'HL'
  push hl
  set 7,e        ; the hidden bit
  ld b,24        ; one step a bit

; A multiplier whose low byte is zero,
; as a small whole number's is, would
; only move the empty product down
; eight places. Its bytes move down at
; once instead, twice at most, as the
; hidden bit ends it.

L3C06:
  ld a,l
  or a           ; eight 0 bits next?
  jr nz,L3C07
  ld l,h         ; the multiplier down
  ld h,e         ; a byte
  ld e,a         ; zeros come in
  ld a,b
  sub 8
  ld b,a         ; eight fewer steps
  jr L3C06

L3C07:
  xor a          ; product high 24 = 0

; Each step adds the multiplicand when
; the multiplier's low bit is 1, then
; shifts the 49-bit CF, A, H, L, E', H'
; and L' right one place.

L3C03:
  or a           ; CF 0 if no add
  bit 0,l        ; the multiplier bit
  exx
  jr z,L3C04
  add hl,de      ; product high 24 +=
  adc a,c        ; the multiplicand

L3C04:
  rra            ; CF in at the top
  rr h
  rr l
  exx
  rr e           ; the low 24, pushing
  rr h           ; a multiplier bit out
  rr l
  djnz L3C03

; The 48-bit product is in A, H, L, E',
; H' and L'. M takes bits 47..16, with
; bit 0 set when bits 15..0 hold a 1.

  ld (iy+3),a    ; bits 47..40
  ld a,h         ; bits 15..0 are
  or l           ; sticky
  jr z,L3C05
  set 0,e        ; a nonzero tail

L3C05:
  ld (iy+0),e    ; bits 23..16
  pop hl         ; the caller's DE'HL'
  pop de
  exx
  ld (iy+1),l    ; bits 31..24
  ld (iy+2),h    ; bits 39..32
  call FP_PACK   ; CF on overflow
  ret nc
  jp TRAP_FOV    ; does not return

L3C00:
  ld a,(iy+12)   ; zero with SR's sign
  and $80
  ld d,a         ; the sign alone
  ld e,0
  ld h,e
  ld l,e
  ret            ; a signed zero
