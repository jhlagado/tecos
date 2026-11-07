; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Pack unsigned DEHL using FP_VAR sign.
; Requires iy=FP_VAR and sign offset12.
; Return nearest/ties-even DEHL, CF0.
; AF/B change; FP_VAR written.

FP_INT:

; Store the low word of the magnitude in
; M.

  ld (FP_VAR),hl

; Store the high word of the magnitude
; in M.

  ld (FP_VAR+2),de
  ld hl,157      ; Bit 30 of M weighs
                 ; 2^30, so the biased
                 ; exponent is 157.

; Set the 16-bit result exponent XR to
; 157.

  ld (FP_VAR+13),hl
  jp FP_PACK     ; FP_PACK normalizes,
                 ; rounds and packs with
                 ; the sign at SR.
