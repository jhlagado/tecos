; Part of the private f32 core, not a
; public interface.

; Shift N right by A places to align it
; with M. Every 1 shifted out is ORed
; into bit 0, the sticky bit, so that
; rounding still sees a nonzero tail.
; A count of 32 or more leaves only the
; sticky bit. A count of 0 returns at
; once. N is worked on in DEHL, a whole
; byte at a time while eight places or
; more remain. Requires IY = FP_VAR and
; writes only N. AF, BC, DE and HL
; change.

FP_SHR:
  or a           ; nothing to align
  ret z
  ld b,a         ; places to go
  ld l,(iy+4)    ; DEHL = N
  ld h,(iy+5)
  ld e,(iy+6)
  ld d,(iy+7)    ; its top byte
  ld c,0         ; no 1 lost yet

L3800:
  ld a,b
  sub 8          ; a whole byte left?
  jr c,L3801
  ld b,a         ; eight fewer
  ld a,l         ; the byte lost
  or c
  ld c,a         ; kept as sticky
  ld l,h         ; down one byte
  ld h,e
  ld e,d
  ld d,0         ; zeros come in
  jr L3800

L3801:
  inc b
  dec b          ; no single places?
  jr z,L3803

L3802:
  srl d          ; DEHL >> 1
  rr e
  rr h
  rr l           ; CF = the bit lost
  jr nc,L3804
  set 0,c        ; sticky: a 1 was lost

L3804:
  djnz L3802

L3803:
  ld a,c
  or a           ; anything lost?
  jr z,L3805
  set 0,l        ; the sticky bit

L3805:
  ld (iy+4),l    ; N again
  ld (iy+5),h
  ld (iy+6),e
  ld (iy+7),d    ; its top byte
  ret
