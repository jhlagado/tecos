; Part of the private f32 core, not a
; public interface.

; Convert the unsigned 32-bit integer
; DEHL to the nearest f32 DEHL, ties to
; even, through FP_INT. 0 gives +0.
; Returns CF clear. AF, B and IY change
; and FP_VAR is written. No trap.

U2F:
  ld iy,FP_VAR   ; for FP_PACK
  xor a          ; positive

; SR takes the sign.

  ld (FP_VAR+12),a
  jp FP_INT
