; Part of the private f32 core, not a
; public interface.

; Pack the unsigned 32-bit magnitude
; DEHL as an f32 with SR's sign. Needs
; IY = FP_VAR and SR set. Rounds to
; nearest, ties to even. The largest
; result is 2^32, so CF is returned
; clear. AF and B change. M and XR are
; written.

FP_INT:

; M takes the magnitude as it is. Its
; bit 30 weighs 2^30, so XR is 127 + 30,
; and FP_PACK normalises from there.

  ld (FP_VAR),hl
  ld (FP_VAR+2),de
  ld hl,157      ; XR = 127 + 30
  ld (FP_VAR+13),hl
  jp FP_PACK     ; round and pack
