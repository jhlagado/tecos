; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Subtract DE'HL' right from DEHL.
; Return nearest/ties-even DEHL.
; AF/BC/BC'/iy change; flips D' sign.
; FP_VAR written; overflow jumps
; TRAP_FOV without returning.

FSUB:
  exx            ; Switch to the right
                 ; operand's registers.
  ld a,d         ; Fetch the right
                 ; operand's sign byte.
  xor $80        ; Flip its sign.
  ld d,a         ; Store the negated
                 ; sign.
  exx            ; Switch back to the
                 ; left operand.
  jp FADD        ; Add the negated right
                 ; operand.
