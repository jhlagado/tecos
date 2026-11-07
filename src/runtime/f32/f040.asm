; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Convert unsigned32 DEHL to f32 DEHL.
; Return nearest/ties-even result.
; AF/B/iy change; FP_VAR written.
; No external allocation or trap.

U2F:
  ld iy,FP_VAR   ; Point IY at FP_VAR
                 ; for the packer.
  xor a          ; Clear A to give a
                 ; positive sign.

; Store the positive sign in SR.

  ld (FP_VAR+12),a
  jp FP_INT      ; Pack DEHL as the
                 ; nearest f32 and
                 ; return.
