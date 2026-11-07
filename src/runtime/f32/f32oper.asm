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

