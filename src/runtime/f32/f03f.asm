; Part of the private f32 core, not a
; public interface.

; Convert the signed 32-bit integer
; DEHL to the nearest f32 DEHL, ties to
; even, through FP_INT. 0 gives +0.
; Returns CF clear. AF, B and IY change
; and FP_VAR is written. No trap.

I2F:
  ld iy,FP_VAR   ; for FP_PACK
  ld a,d         ; the sign bit, ZF
  and $80        ; when not negative

; SR takes the sign.

  ld (FP_VAR+12),a
  call nz,NEG32  ; the magnitude, which
  jp FP_INT      ; is 2^31 for -2^31
