; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Truncate f32 DEHL absolute magnitude.
; Return unsigned32 DEHL; CF if >=2^32
; with undefined DEHL on that failure.
; AF/B change; no scratch writes.
; Shared private helper, not BASIC INT.

FP_MAG:
  ld a,e         ; Copy the byte holding
                 ; the exponent's low
                 ; bit.
  rla            ; Move the exponent's
                 ; low bit into CF.
  ld a,d         ; Copy the sign and the
                 ; exponent's high bits.
  rla            ; Form the biased
                 ; exponent in A,
                 ; dropping the sign.
  sub 127        ; Unbias the exponent,
                 ; setting CF for a
                 ; magnitude below 1.
  jr c,L4400     ; Return zero for a
                 ; magnitude below 1.
  cp 32          ; Set CF when the
                 ; magnitude is below
                 ; 2^32.
  ccf            ; Set CF instead when
                 ; the magnitude is 2^32
                 ; or more.
  ret c          ; Report an overflow
                 ; with CF set.
  set 7,e        ; Restore the
                 ; mantissa's hidden
                 ; leading bit.
  ld d,0         ; Clear the top byte of
                 ; the integer.
  sub 23         ; Find the shift that
                 ; places the binary
                 ; point, CF meaning
                 ; right.
  jr c,L4401     ; Shift right when the
                 ; exponent is below 23.
  ret z          ; Return the mantissa
                 ; as it stands, CF
                 ; clear, at exponent
                 ; 23.
  ld b,a         ; Count the left shifts
                 ; in B.

L4402:
  add hl,hl      ; Shift the low word
                 ; left one bit.
  rl e           ; Shift the carry into
                 ; the third byte.
  rl d           ; Shift the carry into
                 ; the top byte, leaving
                 ; CF clear.
  djnz L4402     ; Repeat for every left
                 ; shift.
  ret            ; Return the integer
                 ; with CF clear.

L4401:
  neg            ; Turn the shift into a
                 ; positive right shift
                 ; count.
  ld b,a         ; Count the right
                 ; shifts in B.

L4403:
  srl e          ; Shift the third byte
                 ; right one bit.
  rr h           ; Shift the carry into
                 ; the second byte.
  rr l           ; Shift the carry into
                 ; the low byte,
                 ; dropping a fraction
                 ; bit.
  djnz L4403     ; Repeat for every
                 ; right shift.
  or a           ; Clear CF, which held
                 ; a dropped fraction
                 ; bit.
  ret            ; Return the truncated
                 ; integer.

L4400:
  xor a          ; Make A zero and clear
                 ; CF.
  ld d,a         ; Clear the top byte of
                 ; the result.
  ld e,a         ; Clear the third byte
                 ; of the result.
  ld h,a         ; Clear the second byte
                 ; of the result.
  ld l,a         ; Clear the low byte of
                 ; the result.
  ret            ; Return zero with CF
                 ; clear.
