; Part of the private f32 core, not a
; public interface.

; Convert the f32 DEHL to an unsigned
; 32-bit DEHL, truncating toward zero.
; -0 gives 0, but any other negative
; value, even one above -1, jumps to
; TRAP_NAR, as does 2^32 or more. The
; trap does not return. AF and B
; change. No scratch is used.

F2U:
  ld a,d         ; the sign to CF, and
  add a,a        ; A without it
  jr nc,L4200    ; not negative
  or e           ; A is 0 only for -0
  or h
  or l

; No negative value but -0 has an
; unsigned result.

  jp nz,TRAP_NAR

L4200:
  call FP_MAG    ; CF at 2^32 or more
  ret nc
  jp TRAP_NAR    ; out of range
