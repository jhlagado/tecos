; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Convert signed32 DEHL to f32 DEHL.
; Return nearest/ties-even result.
; AF/B/iy change; FP_VAR written.
; No external allocation or trap.

I2F:
  ld iy,FP_VAR   ; Point IY at the
                 ; working region for
                 ; the packing routine.
  ld a,d         ; Fetch the top byte of
                 ; the signed input.
  and $80        ; Keep only the sign
                 ; bit and set Z for a
                 ; non-negative input.

; Store the result sign in bit 7 of SR.

  ld (FP_VAR+12),a
  call nz,NEG32  ; Negate a negative
                 ; input to give its
                 ; unsigned magnitude.
  jp FP_INT      ; Pack the magnitude
                 ; and sign into an f32
                 ; and return to the
                 ; caller.
