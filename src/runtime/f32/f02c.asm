; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Negate DEHL as a32-bit integer.
; Return two's complement in DEHL.
; AF changes; other registers preserved.
; No scratch writes or failure path.

NEG32:
  xor a          ; Zero less the lowest
                 ; byte.
  sub l          ; A is the low byte
                 ; negated, with a
                 ; borrow.
  ld l,a         ; Store the lowest
                 ; byte.
  ld a,0         ; Zero, keeping the
                 ; borrow.
  sbc a,h        ; Less the next byte
                 ; and the borrow.
  ld h,a         ; Store the second
                 ; byte.
  ld a,0         ; Zero, keeping the
                 ; borrow.
  sbc a,e        ; Less the third byte
                 ; and the borrow.
  ld e,a         ; Store the third byte.
  ld a,0         ; Zero, keeping the
                 ; borrow.
  sbc a,d        ; Less the top byte and
                 ; the borrow.
  ld d,a         ; Store the top byte.
  ret            ; DEHL is negated.
