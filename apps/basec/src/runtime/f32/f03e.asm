; Part of the private f32 core, not a
; public interface.

; Compare f32 DEHL with DE'HL'. Returns
; CF set when DEHL is less and ZF set
; when they are equal, +0 equal to -0.
; Inputs must be finite normals or
; zeros: a raw subnormal compares by
; its bits, unlike arithmetic, which
; treats it as zero. AF, BC, DE and HL
; change. The alternates are preserved.
; No scratch is used.

FCMP:
  exx
  ld a,d         ; the right's sign byte
  exx
  xor d          ; S: the signs differ
  jp m,L3E00

; Like signs: magnitudes order as bit
; patterns, but in reverse for two
; negatives.

  bit 7,d
  jp z,CMP32U    ; both are positive
  call CMP32U
  ret z          ; equal negatives
  ccf            ; reversed order
  ret

; Unlike signs: the negative one is
; less, unless both are zeros.

L3E00:
  ld a,d         ; the left's magnitude
  add a,a        ; without its sign
  or e
  or h
  or l
  jr nz,L3E01    ; the left is not 0
  exx
  ld a,d         ; the right's magnitude
  add a,a        ; without its sign
  or e
  or h
  or l
  exx
  ret z          ; +0 = -0, OR clears CF

L3E01:
  ld a,d         ; the left's sign to
  rla            ; CF, ZF still clear
  ret            ; CF: the left is less
