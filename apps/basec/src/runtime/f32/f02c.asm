; Part of the private f32 core, not a
; public interface.

; Negate DEHL as a 32-bit two's
; complement integer, forming 0 - DEHL
; from the low byte up so each borrow
; carries into the next. $80000000
; negates to itself, and F2I relies on
; that for -2^31. AF changes. Other
; registers are preserved.

NEG32:
  xor a          ; 0 - L starts the
  sub l          ; borrow chain
  ld l,a
  ld a,0         ; ld keeps the borrow
  sbc a,h        ; byte 1
  ld h,a
  ld a,0         ; ld keeps the borrow
  sbc a,e        ; byte 2
  ld e,a
  ld a,0         ; ld keeps the borrow
  sbc a,d        ; the top byte
  ld d,a
  ret
