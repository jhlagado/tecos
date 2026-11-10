; The checked f32 load that the
; arithmetic, unary and comparison
; entries share, and the check on its
; own. No static work and no core call.

; Load the f32 at HL into DEHL. An
; exponent 0 value, -0 or a subnormal,
; loads as +0. An exponent 255 value,
; infinity or NaN, is no BASIC value
; and jumps to TRAP_IQ, which does not
; return. Nothing is written. AF, BC
; and HL change. IX, IY and the
; alternates are kept.

F32LOAD:
  ld c,(hl)      ; the low word
  inc hl
  ld b,(hl)
  inc hl
  ld e,(hl)      ; the high word
  inc hl
  ld d,(hl)      ; sign and exponent
  ld h,b
  ld l,c         ; DEHL = the value

; Check DEHL as F32LOAD does: an
; exponent 0 value becomes +0, an
; exponent 255 value jumps to TRAP_IQ
; and any other value is returned as
; it is. AF changes.

F32CAN:
  ld a,d
  and $7F        ; drop the sign
  add a,a        ; exponent bits 7..1
  bit 7,e        ; exponent bit 0
  jr z,F32EXP
  inc a

F32EXP:
  or a           ; zero or subnormal?
  jr z,F32ZERO
  cp $FF         ; infinity or NaN?
  jp z,TRAP_IQ
  ret

F32ZERO:
  ld de,0        ; +0
  ld hl,0
  ret

F32LEND:
