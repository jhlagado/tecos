; Part of the private f32 core, not a
; public interface.

; Truncate the magnitude of the f32
; DEHL toward zero to an unsigned 32-bit
; DEHL, ignoring the sign. Anything
; below 1 gives 0. CF set means 2^32 or
; more, infinity or NaN, with DEHL
; still the input. Otherwise CF is
; clear. AF and B change. No scratch is
; used. BASIC INT floors, so this is
; not INT for negative values.

FP_MAG:
  ld a,e         ; exponent bit 0, at
  rla            ; E bit 7, into CF
  ld a,d         ; shifting the sign out
  rla            ; A = biased exponent
  sub 127        ; the unbiased exponent
  jr c,L4400     ; below 1
  cp 32          ; 2^32 or more is out
  ccf            ; of range
  ret c

; The 24-bit mantissa with its hidden
; bit is the value times 2^23. Shift it
; left or right to the power of two.

  set 7,e        ; the hidden bit
  ld d,0         ; above the mantissa
  sub 23         ; places left, or right
  jr c,L4401     ; when negative
  ret z          ; already in place
  ld b,a

L4402:
  add hl,hl      ; at most 8 places, so
  rl e           ; nothing passes bit 31
  rl d           ; and CF ends clear
  djnz L4402
  ret

L4401:
  neg            ; places right
  ld b,a

L4403:
  srl e          ; each place drops a
  rr h           ; fraction bit
  rr l
  djnz L4403
  or a           ; CF held a dropped bit
  ret

L4400:
  xor a          ; 0, CF clear
  ld d,a
  ld e,a
  ld h,a
  ld l,a
  ret            ; zero
