; Part of the private f32 core, not a
; public interface.

; Shift N right by A places to align it
; with M. Every 1 shifted out is ORed
; into bit 0, the sticky bit, so that
; rounding still sees a nonzero tail.
; A count of 32 or more leaves only the
; sticky bit. A count of 0 returns at
; once. Requires IY = FP_VAR and writes
; only N. AF and B change.

FP_SHR:
  or a           ; nothing to align
  ret z
  cp 32          ; 32 places empty N, so
  jr c,L3800     ; more would change
  ld a,32        ; nothing

L3800:
  ld b,a         ; places to go

L3801:
  srl (iy+7)     ; N >> 1 from the top
  rr (iy+6)      ; byte down
  rr (iy+5)
  rr (iy+4)      ; CF = the bit lost
  jr nc,L3802
  set 0,(iy+4)   ; sticky: a 1 was lost

L3802:
  djnz L3801
  ret
