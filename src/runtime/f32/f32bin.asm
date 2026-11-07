; Finite-f32 arithmetic adapter draft.
; Public operands are owned four-byte
; little-endian buffers. Core private
; scratch remains exclusive per call.

; A=0add,1sub,2mul,3div. HL=left/result,
; DE=right. Inputs may overlap; result
; writes follow both loads and success.
; Spans exclude code, FP_VAR and live
; CPU stack. Calls are nonreentrant.
; Preserve ix,iy and alternate regs.
; Main registers/flags are scratch.
; Trap hooks do not return.
; No allocation or extra static data.

F32BIN:
  cp 4           ; internal operation id
  jp nc,TRAP_IQ
  push iy        ; preserve public ABI
  exx            ; save caller alts
  push bc
  push de
  push hl
  exx
  push hl        ; result buffer address
  push af        ; keep operation id
  push de        ; right buffer address
  call F32LOAD   ; left value in DEHL
  exx            ; left to alternate set
  pop hl         ; right input pointer
  call F32LOAD   ; right value in DEHL
  exx            ; restore operand order
  pop af         ; selected operation
  or a           ; add is id0
  jr z,F32ADD
  dec a          ; subtract is id1
  jr z,F32SUB
  dec a          ; multiply is id2
  jr z,F32MUL
  call FDIV      ; id3, checked divisor
  jr F32DONE

F32ADD:
  call FADD      ; private rounded core
  jr F32DONE

F32SUB:
  call FSUB      ; may flip private D'
  jr F32DONE

F32MUL:
  call FMUL      ; private rounded core

F32DONE:
  call F32CAN    ; canonical result zero
  pop bc         ; destination only now
  ld a,l         ; low result byte
  ld (bc),a
  inc bc
  ld a,h         ; second result byte
  ld (bc),a
  inc bc
  ld a,e         ; exponent low/fraction
  ld (bc),a
  inc bc
  ld a,d         ; sign/exponent high
  ld (bc),a
  exx            ; restore caller alts
  pop hl
  pop de
  pop bc
  exx
  pop iy         ; restore public ABI
  ret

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

F32END:
