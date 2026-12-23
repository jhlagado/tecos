; Part of the private f32 core, not a
; public interface.

; Normalise, round and pack M as the
; f32 DEHL. XR is the biased exponent
; for a leading bit at M bit 30, kept in
; -32000..32000, and SR is the sign in
; bit 7 (layout in f036.asm). Rounds to
; nearest, ties to even, at 24 bits.
; A final exponent of 255 or more sets
; CF, DEHL undefined. One below 1 gives
; zero with SR's sign, except that 0
; with all 24 bits set gives 2^-126.
; Otherwise CF is clear. Needs IY =
; FP_VAR. AF and B change. A rounding
; carry out raises XR in place.

FP_PACK:
  ld l,(iy+0)    ; DEHL = M
  ld h,(iy+1)
  ld e,(iy+2)
  ld d,(iy+3)
  ld a,d         ; a zero M has no
  or e           ; leading bit to find
  or h
  or l
  jr z,L3900     ; and packs as zero
  ld b,0         ; places shifted left
  bit 7,d        ; an add's carry may
  jr nz,L3901    ; reach bit 31 already

L3902:
  inc b
  add hl,hl      ; DEHL << 1
  rl e
  rl d
  jp p,L3902     ; until bit 31 is set

; D, E and H hold the 24 kept bits and L
; the rest: bit 7 is the half and bits
; 6..0 are sticky. Round up above half,
; and at exactly half only when the kept
; value is odd, to make it even.

L3901:
  bit 7,l        ; below half: keep
  jr z,L3903
  ld a,l         ; above half when any
  and $7F        ; sticky bit is set
  jr nz,L3904
  bit 0,h        ; a tie: an even value
  jr z,L3903     ; stays as it is

L3904:
  inc h          ; add one unit in the
  jr nz,L3903    ; last place, carrying
  inc e          ; up as far as needed
  jr nz,L3903
  inc d
  jr nz,L3903

; All 24 bits carried out, leaving 1.0
; at the next exponent up.

  ld d,$80       ; the leading bit alone
  inc (iy+13)    ; XR + 1
  jr nz,L3903
  inc (iy+14)

; The final exponent is XR + 1 - B: one
; up as the leading bit is at bit 31,
; not 30, and one down for each place
; shifted. L takes its high byte.

L3903:
  ld a,(iy+13)
  ld l,(iy+14)
  sub b          ; less the shifts
  jr nc,L3905
  dec l          ; the borrow

L3905:
  add a,1        ; not inc: CF is needed
  jr nc,L3906
  inc l          ; the carry

L3906:
  ld b,a         ; B = the low byte
  ld a,l
  or a           ; a negative exponent
  jp m,L3900     ; is far too small
  jr nz,L3907    ; 256 or more overflows
  ld a,b
  cp 255         ; 255 means infinity or
  jr z,L3907     ; NaN, so it overflows
  or a           ; 1..254: a normal
  jr nz,L3908

; Exponent 0 is the subnormal range,
; which flushes to zero. The exception
; is a value rounding up to 2^-126, the
; smallest normal, taken here as the
; case where all 24 kept bits are set.

  ld a,d         ; A = $FF only when all
  and e          ; 24 kept bits are set
  and h
  inc a          ; and then A = 0
  jr nz,L3900    ; otherwise flush
  ld d,a         ; fraction 0
  ld e,a
  ld h,a
  inc a          ; exponent 1

; Drop the hidden bit and move the
; exponent's low bit above the fraction,
; then the sign and the exponent's top
; seven bits go in D.

L3908:
  sla d          ; drop the hidden bit
  srl a          ; exponent bit 0 to CF
  rr d           ; above the fraction
  or (iy+12)     ; the sign, CF clear
  ld l,h         ; bytes up one place
  ld h,e         ; into f32 order, the
  ld e,d         ; round byte dropped
  ld d,a
  ret            ; CF clear: in range

L3907:
  scf            ; overflow
  ret

L3900:
  xor a          ; zero with SR's sign
  ld e,a
  ld h,a
  ld l,a
  or (iy+12)     ; CF clear
  ld d,a
  ret
