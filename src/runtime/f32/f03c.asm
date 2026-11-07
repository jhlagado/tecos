; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Multiply DEHL by DE'HL'.
; Return nearest/ties-even DEHL.
; AF/BC/BC'/iy change; FP_VAR written.
; Right operand preserved. Overflow
; jumps TRAP_FOV and does not return.

FMUL:
  call FP_UNPK   ; Unpack both operands
                 ; into FP_VAR with IY
                 ; addressing it.
  ld a,(iy+10)   ; Fetch the left
                 ; operand's sign.
  xor (iy+11)    ; Combine it with the
                 ; right operand's sign.
  ld (iy+12),a   ; Store the result's
                 ; sign in SR.
  ld a,(iy+9)    ; Fetch the right
                 ; operand's biased
                 ; exponent.
  or a           ; Test the right
                 ; exponent for zero.
  jr z,L3C00     ; Give a signed zero
                 ; for a zero right
                 ; operand.
  ld c,a         ; Keep the right
                 ; exponent in C.
  ld a,(iy+8)    ; Fetch the left
                 ; operand's biased
                 ; exponent.
  or a           ; Test the left
                 ; exponent for zero.
  jr z,L3C00     ; Give a signed zero
                 ; for a zero left
                 ; operand.
  ld b,0         ; Clear the high byte
                 ; of the exponent sum.
  add a,c        ; Add the two biased
                 ; exponents.
  jr nc,L3C01    ; Skip the carry when
                 ; the sum fits in a
                 ; byte.
  inc b          ; Carry the exponent
                 ; sum into its high
                 ; byte.

L3C01:
  sub 127        ; Remove one bias from
                 ; the exponent sum.
  jr nc,L3C02    ; Skip the borrow when
                 ; the low byte did not
                 ; wrap.
  dec b          ; Borrow from the high
                 ; byte of the exponent.

L3C02:
  ld (iy+13),a   ; Store the low byte of
                 ; the result exponent
                 ; in XR.
  ld (iy+14),b   ; Store the high byte
                 ; of the result
                 ; exponent in XR.
  ld a,e         ; Fetch the top byte of
                 ; the left mantissa.
  or $80         ; Restore the left
                 ; operand's hidden bit.
  ld c,a         ; Hold the
                 ; multiplicand's top
                 ; byte in C.
  ex de,hl       ; Hold the
                 ; multiplicand's low 16
                 ; bits in DE.
  xor a          ; Clear the top byte of
                 ; the product's high
                 ; half.
  ld h,a         ; Clear the middle byte
                 ; of the product's high
                 ; half.
  ld l,a         ; Clear the low byte of
                 ; the product's high
                 ; half.
  exx            ; Switch to the right
                 ; operand in the
                 ; alternate set.
  push de        ; Save DE' for the
                 ; caller.
  push hl        ; Save HL' for the
                 ; caller.
  set 7,e        ; Restore the right
                 ; operand's hidden bit.
  ld b,24        ; Count the 24
                 ; multiplier bits in
                 ; B'.

L3C03:
  or a           ; Clear the carry ahead
                 ; of the shift.
  bit 0,l        ; Test the lowest
                 ; remaining multiplier
                 ; bit.
  exx            ; Switch to the
                 ; product's high half.
  jr z,L3C04     ; Skip the add when the
                 ; multiplier bit is
                 ; clear.
  add hl,de      ; Add the
                 ; multiplicand's low 16
                 ; bits to the high
                 ; half.
  adc a,c        ; Add the
                 ; multiplicand's top
                 ; byte with the carry.

L3C04:
  rra            ; Shift the carry into
                 ; the product's top
                 ; byte.
  rr h           ; Shift the high half's
                 ; middle byte right.
  rr l           ; Shift the high half's
                 ; low byte right.
  exx            ; Switch to the
                 ; product's low half.
  rr e           ; Shift the low half's
                 ; top byte right.
  rr h           ; Shift the low half's
                 ; middle byte right.
  rr l           ; Shift the low half's
                 ; bottom byte right.
  djnz L3C03     ; Repeat for each
                 ; multiplier bit.
  ld (iy+3),a    ; Store product bits
                 ; 47..40 as M's top
                 ; byte.
  ld a,h         ; Fetch product bits
                 ; 15..8.
  or l           ; Merge product bits
                 ; 7..0 into A.
  jr z,L3C05     ; Leave the sticky bit
                 ; clear when bits 15..0
                 ; are zero.
  set 0,e        ; Set the sticky bit
                 ; for nonzero bits
                 ; 15..0.

L3C05:
  ld (iy+0),e    ; Store product bits
                 ; 23..16 with the
                 ; sticky bit in M.
  pop hl         ; Restore HL' for the
                 ; caller.
  pop de         ; Restore DE' for the
                 ; caller.
  exx            ; Switch back to the
                 ; product's high half.
  ld (iy+1),l    ; Store product bits
                 ; 31..24 in M.
  ld (iy+2),h    ; Store product bits
                 ; 39..32 in M.
  call FP_PACK   ; Normalize, round and
                 ; pack M into DEHL.
  ret nc         ; Return the product
                 ; when its exponent is
                 ; in range.
  jp TRAP_FOV    ; Report the overflow
                 ; at the caller's site.

L3C00:
  ld a,(iy+12)   ; Fetch the result's
                 ; sign from SR.
  and $80        ; Keep only the sign
                 ; bit.
  ld d,a         ; Place the sign in the
                 ; result's top byte.
  ld e,0         ; Clear the result's
                 ; second byte.
  ld h,e         ; Clear the result's
                 ; third byte.
  ld l,e         ; Clear the result's
                 ; low byte.
  ret            ; Return the signed
                 ; zero.
