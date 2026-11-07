; Shared finite-f32 checked loader.
; No static work, allocation or core.

; Load four owned readable bytes at HL.
; Return canonical finite DEHL. AF/BC
; change; index/alternate regs stay.
; No source writes. Invalid exponent255
; jumps TRAP_IQ; no return.

F32LOAD:
  ld c,(hl)      ; low word, low byte
  inc hl
  ld b,(hl)
  inc hl
  ld e,(hl)      ; high word into DE
  inc hl
  ld d,(hl)
  ld h,b         ; low word into HL
  ld l,c

; Validate DEHL and normalize zero.
; Exponent0 becomes positive zero;
; exponent255 jumps TRAP_IQ. Normal
; finite values stay bit-identical.
; AF changes; no memory writes.

F32CAN:
  ld a,d         ; exponent high7bits
  and $7F        ; discard sign
  add a,a        ; make room for low bit
  bit 7,e
  jr z,F32EXP
  inc a          ; exponent low bit

F32EXP:
  or a           ; zero or subnormal
  jr z,F32ZERO
  cp $FF         ; invalid NaN/infinity
  jp z,TRAP_IQ
  ret

F32ZERO:
  ld de,0        ; canonical +zero
  ld hl,0
  ret

F32LEND:
