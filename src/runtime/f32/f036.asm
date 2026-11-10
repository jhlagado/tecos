; Part of the private f32 core, not a
; public interface.

; FP_VAR, the core's 24-byte work area.
; One operation owns it from entry to
; return, so no interrupt or callback
; may enter the core meanwhile.
;  +0..3   M: left or larger mantissa,
;          then the result's
;  +4..7   N: right or smaller mantissa
;  +8 +9   XA XB: biased exponents
;  +10 +11 SA SB: signs, in bit 7
;  +12     SR: the result's sign
;  +13..14 XR: signed result exponent
;  +15..23 not used by these routines
; Mantissas are 32-bit little-endian.
; mathbody.asm binds FP_VAR to NUMWORK.

FP_VAR:
  ds 24          ; offsets as above
