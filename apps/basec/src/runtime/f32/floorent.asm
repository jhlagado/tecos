; The INT entry, shared by the INT-only
; closure and the integer conversions.
; It uses no static work.

; Floor the f32 at HL in place, as INT
; does. Exponent 0 values, -0 and
; subnormals among them, become +0. An
; exponent 255 value jumps to TRAP_IQ,
; which does not return, before
; anything is written. The four bytes
; must not wrap, and must be clear of
; code and the live stack. IX, IY and
; the alternates are kept. Other
; registers and flags change.

F32FLO:
  push hl        ; the destination
  call FLCALC    ; DEHL = the floor
  pop bc
  jp FLSTORE     ; store it, and return
