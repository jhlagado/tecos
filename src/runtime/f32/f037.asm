; Part of the private f32 core, not a
; public interface.

; Unpack DEHL into M, XA and SA and
; DE'HL' into N, XB and SB (layout in
; f036.asm). Each mantissa gets its
; hidden bit back at bit 30, leaving
; bit 31 clear for an add's carry and
; bits 6..0 clear for rounding. An
; exponent of 0 unpacks as a zero
; mantissa, so zeros and subnormals act
; as 0. Exponent 255 is not checked.
; Returns IY = FP_VAR. Both operands
; are preserved. AF, B and B' change.

FP_UNPK:

; IY+0 is N for the first unpack, so its
; exponent and sign land at XB and SB.

  ld iy,FP_VAR+4
  exx            ; the right operand
  call L3700     ; N, A = its exponent
  ld (iy+5),a    ; XB
  ld a,d         ; its sign bit is all
  and $80        ; that SB keeps
  ld (iy+7),a    ; SB
  exx            ; the left operand
  ld iy,FP_VAR   ; IY+0 is now M
  call L3700     ; M, A = its exponent
  ld (iy+8),a    ; XA
  ld a,d         ; its sign bit
  and $80
  ld (iy+10),a   ; SA
  ret            ; IY = FP_VAR

; Unpack the f32 in DEHL to a mantissa
; at IY+0..3 and return its biased
; exponent in A. The exponent is D bits
; 6..0 above E bit 7. B changes.

L3700:
  ld a,e         ; exponent bit 0, at
  rla            ; E bit 7, into CF
  ld a,d         ; shifting the sign out
  adc a,a        ; A = biased exponent
  ld b,a
  jr z,L3701     ; zero or subnormal
  ld a,e         ; fraction bits 22..16
  or $80         ; the hidden bit, CF 0
  rra            ; hidden bit at bit 30
  ld (iy+3),a
  ld a,h         ; each byte moves down
  rra            ; a bit, taking in the
  ld (iy+2),a    ; bit dropped above it
  ld a,l
  rra
  ld (iy+1),a
  ld a,0         ; ld keeps CF
  rra            ; fraction bit 0 to
  ld (iy+0),a    ; bit 7, guard clear
  ld a,b         ; the biased exponent
  ret

L3701:
  ld (iy+0),a    ; A is 0 here
  ld (iy+1),a
  ld (iy+2),a
  ld (iy+3),a
  ret            ; exponent 0 in A
