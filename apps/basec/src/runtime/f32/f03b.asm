; Part of the private f32 core, not a
; public interface.

; Subtract DE'HL' from DEHL by flipping
; the sign of DE'HL' and adding, with
; FADD's contract otherwise: AF, BC and
; the alternates change, so DE'HL' is
; not kept. Overflow jumps to TRAP_FOV.

FSUB:
  exx
  ld a,d         ; the right's sign byte
  xor $80        ; negated
  ld d,a
  exx
  jp FADD        ; left + (-right)
