; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Unpack DEHL and DE'HL' into FP_VAR.
; Return iy=FP_VAR; operands unchanged.
; AF/BC/BC' change. Writes offsets0..11.
; Exponent-zero payloads unpack as zero.

FP_UNPK:

; Point IY at N so the right mantissa
; lands at IY+0.

  ld iy,FP_VAR+4
  exx            ; Bring the right
                 ; operand into DE and
                 ; HL.
  call L3700     ; Unpack the right
                 ; mantissa into N and
                 ; get its exponent in
                 ; A.
  ld (iy+5),a    ; Store the right
                 ; exponent in XB.
  ld a,d         ; Fetch the right
                 ; operand's sign byte.
  and $80        ; Keep only the right
                 ; operand's sign bit.
  ld (iy+7),a    ; Store the right sign
                 ; in SB.
  exx            ; Bring the left
                 ; operand back into DE
                 ; and HL.
  ld iy,FP_VAR   ; Point IY at M, which
                 ; is also the address
                 ; returned.
  call L3700     ; Unpack the left
                 ; mantissa into M and
                 ; get its exponent in
                 ; A.
  ld (iy+8),a    ; Store the left
                 ; exponent in XA.
  ld a,d         ; Fetch the left
                 ; operand's sign byte.
  and $80        ; Keep only the left
                 ; operand's sign bit.
  ld (iy+10),a   ; Store the left sign
                 ; in SA.
  ret            ; Return with IY
                 ; addressing FP_VAR.

L3700:
  ld a,e         ; Fetch the byte
                 ; holding the
                 ; exponent's low bit.
  rla            ; Move the exponent's
                 ; low bit into carry.
  ld a,d         ; Fetch the sign and
                 ; the exponent's high
                 ; seven bits.
  adc a,a        ; Form the biased
                 ; exponent in A and set
                 ; Z when it is zero.
  ld b,a         ; Keep the biased
                 ; exponent in B.
  jr z,L3701     ; Unpack a zero
                 ; exponent as a zero
                 ; mantissa.
  ld a,e         ; Fetch the top seven
                 ; mantissa bits.
  or $80         ; Restore the hidden
                 ; bit and clear carry.
  rra            ; Shift the hidden bit
                 ; to bit 30 and the
                 ; next bit into carry.
  ld (iy+3),a    ; Store the mantissa's
                 ; top byte.
  ld a,h         ; Fetch the middle
                 ; mantissa byte.
  rra            ; Shift it right with
                 ; the carried bit
                 ; entering bit 7.
  ld (iy+2),a    ; Store the mantissa's
                 ; third byte.
  ld a,l         ; Fetch the low
                 ; mantissa byte.
  rra            ; Shift it right with
                 ; the carried bit
                 ; entering bit 7.
  ld (iy+1),a    ; Store the mantissa's
                 ; second byte.
  ld a,0         ; Clear A without
                 ; disturbing carry.
  rra            ; Move the last
                 ; mantissa bit into bit
                 ; 7 above clear guard
                 ; bits.
  ld (iy+0),a    ; Store the mantissa's
                 ; low byte.
  ld a,b         ; Return the biased
                 ; exponent in A.
  ret            ; Return to the
                 ; operand's unpacking
                 ; step.

L3701:
  ld (iy+0),a    ; Clear the mantissa's
                 ; low byte from the
                 ; zero in A.
  ld (iy+1),a    ; Clear the mantissa's
                 ; second byte.
  ld (iy+2),a    ; Clear the mantissa's
                 ; third byte.
  ld (iy+3),a    ; Clear the mantissa's
                 ; top byte.
  ret            ; Return with a zero
                 ; exponent in A.
