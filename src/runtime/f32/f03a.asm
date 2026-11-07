; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Add DEHL left and DE'HL' right.
; Return nearest/ties-even DEHL.
; AF/BC/BC'/iy change; FP_VAR written.
; Right operand preserved. Overflow
; jumps TRAP_FOV and does not return.

FADD:
  ld a,d         ; Copy the left
                 ; operand's top byte
                 ; into A.
  and $7F        ; Drop the sign from
                 ; the left operand's
                 ; top byte.
  ld c,a         ; Keep the left
                 ; operand's top
                 ; magnitude byte in C.
  exx            ; Select the register
                 ; set that holds the
                 ; right operand.
  ld a,d         ; Copy the right
                 ; operand's top byte
                 ; into A.
  and $7F        ; Drop the sign from
                 ; the right operand's
                 ; top byte.
  ld c,a         ; Keep the right
                 ; operand's top
                 ; magnitude byte in C'.
  exx            ; Select the register
                 ; set that holds the
                 ; left operand.
  ld a,l         ; Fetch the left
                 ; operand's lowest
                 ; byte.
  exx            ; Select the right
                 ; operand's registers
                 ; for the subtraction.
  sub l          ; Subtract the right
                 ; operand's lowest byte
                 ; to start the
                 ; magnitude comparison.
  exx            ; Select the left
                 ; operand's registers
                 ; again.
  ld a,h         ; Fetch the left
                 ; operand's second
                 ; byte.
  exx            ; Select the right
                 ; operand's registers
                 ; for the subtraction.
  sbc a,h        ; Subtract the right
                 ; operand's second byte
                 ; with the borrow.
  exx            ; Select the left
                 ; operand's registers
                 ; again.
  ld a,e         ; Fetch the left
                 ; operand's third byte.
  exx            ; Select the right
                 ; operand's registers
                 ; for the subtraction.
  sbc a,e        ; Subtract the right
                 ; operand's third byte
                 ; with the borrow.
  exx            ; Select the left
                 ; operand's registers
                 ; again.
  ld a,c         ; Fetch the left
                 ; operand's top
                 ; magnitude byte.
  exx            ; Select the right
                 ; operand's registers,
                 ; so the main set holds
                 ; the right operand.
  sbc a,c        ; Carry now means the
                 ; left magnitude is
                 ; below the right
                 ; magnitude.
  jr nc,L3A00    ; Keep the operand
                 ; order when the left
                 ; magnitude is not
                 ; smaller.
  call FP_UNPK   ; Unpack with the right
                 ; operand as M and the
                 ; left operand as N.
  exx            ; Restore the caller's
                 ; register sets with
                 ; the left operand in
                 ; DEHL.
  jr L3A01       ; Continue with the
                 ; larger magnitude in
                 ; M.

L3A00:
  exx            ; Restore the caller's
                 ; register sets with
                 ; the left operand in
                 ; DEHL.
  call FP_UNPK   ; Unpack the left
                 ; operand as M and the
                 ; right operand as N.

L3A01:

; Load the larger exponent into C and
; the smaller exponent into B.

  ld bc,(FP_VAR+8)
  ld a,c         ; Copy the larger
                 ; exponent into A.
  sub b          ; Form the exponent
                 ; difference, which is
                 ; never negative.
  cp 26          ; Test whether the
                 ; smaller operand is
                 ; too small to change
                 ; the result.
  jr nc,L3A02    ; Return the larger
                 ; operand unchanged
                 ; when the difference
                 ; is 26 or more.
  ld l,c         ; Take the larger
                 ; exponent as the
                 ; result exponent's low
                 ; byte.
  ld h,0         ; Clear the result
                 ; exponent's high byte.

; Store the result exponent in XR.

  ld (FP_VAR+13),hl
  or a           ; Set the zero flag
                 ; when the exponents
                 ; are equal.

; Align N to M's exponent when the
; exponents differ.

  call nz,FP_SHR

; Load the larger operand's sign into C
; and the other sign into B.

  ld bc,(FP_VAR+10)
  ld a,c         ; Copy the larger
                 ; operand's sign into
                 ; A.

; Give the result the larger operand's
; sign.

  ld (FP_VAR+12),a
  xor b          ; Set the sign flag
                 ; when the operands'
                 ; signs differ,
                 ; clearing carry.

; Load the low word of M.

  ld hl,(FP_VAR)

; Load the low word of N.

  ld de,(FP_VAR+4)
  jp m,L3A03     ; Subtract the
                 ; magnitudes when the
                 ; signs differ.
  add hl,de      ; Add the low words of
                 ; the magnitudes.

; Store the low word of the sum in M.

  ld (FP_VAR),hl

; Load the high word of M.

  ld hl,(FP_VAR+2)

; Load the high word of N.

  ld de,(FP_VAR+6)
  adc hl,de      ; Add the high words
                 ; with the carry from
                 ; the low words.
  jr L3A04       ; Store the sum's high
                 ; word and pack the
                 ; result.

L3A03:
  sbc hl,de      ; Subtract the low word
                 ; of N from the low
                 ; word of M.

; Store the low word of the difference
; in M.

  ld (FP_VAR),hl
  ld b,h         ; Keep the high byte of
                 ; the low difference in
                 ; B.
  ld c,l         ; Keep the low byte of
                 ; the low difference in
                 ; C.

; Load the high word of M.

  ld hl,(FP_VAR+2)

; Load the high word of N.

  ld de,(FP_VAR+6)
  sbc hl,de      ; Subtract the high
                 ; words with the
                 ; borrow, which never
                 ; goes negative.
  jr nz,L3A04    ; Pack a difference
                 ; whose high word is
                 ; not zero.
  ld a,b         ; Fetch the high byte
                 ; of the low
                 ; difference.
  or c           ; Test whether the
                 ; whole difference is
                 ; zero.
  jr nz,L3A04    ; Pack a difference
                 ; that is not zero.

; Make an exact cancellation a positive
; zero.

  ld (FP_VAR+12),a

L3A04:

; Store the high word of the result in
; M.

  ld (FP_VAR+2),hl
  call FP_PACK   ; Normalize, round and
                 ; pack M into DEHL.
  ret nc         ; Return the packed sum
                 ; when the exponent
                 ; fits.
  jp TRAP_FOV    ; Report the overflow
                 ; as a trap at this
                 ; call's site.

L3A02:
  ld a,e         ; Fetch the left
                 ; operand's third byte
                 ; for its exponent bit.
  rla            ; Move the exponent's
                 ; low bit into carry.
  ld a,d         ; Fetch the left
                 ; operand's top byte.
  rla            ; Form the left
                 ; operand's biased
                 ; exponent in A.
  cp c           ; Test whether the left
                 ; operand has the
                 ; larger exponent.
  ret z          ; Return the left
                 ; operand, which is
                 ; already in DEHL.
  exx            ; Select the register
                 ; set that holds the
                 ; right operand.
  push de        ; Save the right
                 ; operand's high word.
  push hl        ; Save the right
                 ; operand's low word.
  exx            ; Select the main
                 ; register set again.
  pop hl         ; Return the right
                 ; operand's low word in
                 ; HL.
  pop de         ; Return the right
                 ; operand's high word
                 ; in DE.
  ret            ; Return the right
                 ; operand as the sum.
