; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Divide DEHL by DE'HL'.
; Return nearest/ties-even DEHL.
; AF/BC/BC'/iy change; FP_VAR written.
; Right operand preserved. TRAP_DIV on
; zero divisor, TRAP_FOV on overflow;
; trap paths do not return.

FDIV:
  call FP_UNPK   ; Unpack both operands
                 ; into FP_VAR, leaving
                 ; IY at FP_VAR.
  ld a,(iy+9)    ; Fetch the divisor's
                 ; biased exponent.
  or a           ; Test whether the
                 ; divisor is zero.
  jp z,TRAP_DIV  ; Trap a zero divisor
                 ; as a division by
                 ; zero.
  ld a,(iy+10)   ; Fetch the dividend's
                 ; sign.
  xor (iy+11)    ; Combine it with the
                 ; divisor's sign.
  ld (iy+12),a   ; Store the quotient's
                 ; sign in SR.
  ld a,(iy+8)    ; Fetch the dividend's
                 ; biased exponent.
  sub (iy+9)     ; Subtract the
                 ; divisor's biased
                 ; exponent.
  ld l,a         ; Keep the difference's
                 ; low byte in L.
  sbc a,a        ; Make A the
                 ; difference's sign
                 ; extension.
  ld h,a         ; Keep the difference's
                 ; high byte in H.
  ld de,127      ; Load the exponent
                 ; bias.
  add hl,de      ; Add the bias to form
                 ; the quotient's
                 ; exponent.
  ld (iy+13),l   ; Store the low byte of
                 ; XR.
  ld (iy+14),h   ; Store the high byte
                 ; of XR.
  ld l,(iy+2)    ; Load byte 2 of the
                 ; dividend's mantissa.
  ld h,(iy+3)    ; Load byte 3 of the
                 ; dividend's mantissa.
  ld e,(iy+6)    ; Load byte 2 of the
                 ; divisor's mantissa.
  ld d,(iy+7)    ; Load byte 3 of the
                 ; divisor's mantissa.
  exx            ; Select the low words
                 ; in the alternate set.
  push de        ; Save the caller's
                 ; DE'.
  push hl        ; Save the caller's
                 ; HL'.
  ld l,(iy+0)    ; Load byte 0 of the
                 ; dividend's mantissa.
  ld h,(iy+1)    ; Load byte 1 of the
                 ; dividend's mantissa.
  ld e,(iy+4)    ; Load byte 0 of the
                 ; divisor's mantissa.
  ld d,(iy+5)    ; Load byte 1 of the
                 ; divisor's mantissa.
  exx            ; Select the high words
                 ; in the main set.
  ld a,31        ; Count 31 quotient
                 ; bits, from bit 30 to
                 ; bit 0.
  or a           ; Clear carry before
                 ; the first trial
                 ; subtraction.

L3D00:
  exx            ; Select the low words
                 ; of remainder and
                 ; divisor.
  sbc hl,de      ; Subtract the
                 ; divisor's low word
                 ; from the remainder's.
  exx            ; Select the high words
                 ; of remainder and
                 ; divisor.
  sbc hl,de      ; Subtract the high
                 ; word, leaving carry
                 ; on a borrow.
  jr nc,L3D01    ; Keep the difference
                 ; when the divisor
                 ; fits.
  exx            ; Select the low words
                 ; to restore the
                 ; remainder.
  add hl,de      ; Add the divisor's low
                 ; word back.
  exx            ; Select the high words
                 ; to finish the
                 ; restore.
  adc hl,de      ; Add the high word
                 ; back, which leaves
                 ; carry set.

L3D01:
  ccf            ; Turn carry into this
                 ; step's quotient bit.
  exx            ; Select the quotient's
                 ; low word in BC'.
  rl c           ; Shift the quotient
                 ; bit into byte 0 of
                 ; the quotient.
  rl b           ; Shift byte 0's top
                 ; bit into byte 1.
  exx            ; Select the quotient's
                 ; high word in BC.
  rl c           ; Shift byte 1's top
                 ; bit into byte 2.
  rl b           ; Shift byte 2's top
                 ; bit into byte 3.
  exx            ; Select the
                 ; remainder's low word.
  add hl,hl      ; Double the
                 ; remainder's low word.
  exx            ; Select the
                 ; remainder's high
                 ; word.
  adc hl,hl      ; Double the high word,
                 ; which leaves carry
                 ; clear.
  dec a          ; Count off one
                 ; quotient bit.
  jr nz,L3D00    ; Repeat until all 31
                 ; bits are formed.
  ld a,h         ; Fetch the remainder's
                 ; top byte.
  or l           ; Merge in the
                 ; remainder's byte 2.
  exx            ; Select the
                 ; remainder's low word
                 ; and quotient's low
                 ; word.
  or h           ; Merge in the
                 ; remainder's byte 1.
  or l           ; Merge in the
                 ; remainder's byte 0,
                 ; setting ZF for an
                 ; exact quotient.
  jr z,L3D02     ; Skip the sticky bit
                 ; when the division is
                 ; exact.
  set 0,c        ; Set the sticky bit
                 ; for a nonzero
                 ; remainder.

L3D02:
  ld (iy+0),c    ; Store byte 0 of the
                 ; quotient in M.
  ld (iy+1),b    ; Store byte 1 of the
                 ; quotient in M.
  pop hl         ; Restore the caller's
                 ; HL'.
  pop de         ; Restore the caller's
                 ; DE'.
  exx            ; Select the quotient's
                 ; high word in BC.
  ld (iy+2),c    ; Store byte 2 of the
                 ; quotient in M.
  ld a,b         ; Fetch byte 3 of the
                 ; quotient.
  and $7F        ; Clear bit 31, which
                 ; holds a stale bit
                 ; from BC'.
  ld (iy+3),a    ; Store byte 3 of the
                 ; quotient in M.
  call FP_PACK   ; Normalize, round and
                 ; pack the quotient
                 ; into DEHL.
  ret nc         ; Return the quotient
                 ; when it is in range.
  jp TRAP_FOV    ; Trap an exponent too
                 ; large as a float
                 ; overflow.
