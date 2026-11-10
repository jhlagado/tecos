; The binary arithmetic entry, on f32
; values in memory, through the private
; arithmetic core. The core takes its
; operands in DEHL and DE'HL', uses
; FP_VAR as scratch and changes IY and
; BC', so this entry saves IY and the
; alternates for its caller.

; Apply operation A to the f32 values at
; HL and DE, leaving the result at HL:
; 0 adds, 1 subtracts DE's value, 2
; multiplies and 3 divides by it. Both
; are loaded before the write, so they
; may overlap, but not FP_VAR, code or
; the stack. The result rounds to
; nearest, ties to even. TRAP_IQ takes
; an A above 3 or an exponent 255
; operand, TRAP_FOV an overflow and
; TRAP_DIV a zero divisor. None return,
; and HL's bytes are left unchanged.
; Only AF, BC, DE and HL change. Not
; reentrant.

F32BIN:
  cp 4           ; an operation 0..3?
  jp nc,TRAP_IQ
  push iy        ; the core changes IY,
  exx            ; and the loads and
  push bc        ; the core use the
  push de        ; alternates
  push hl
  exx
  push hl        ; the destination
  push af        ; the operation
  push de        ; the right operand
  call F32LOAD   ; DEHL = the left
  exx            ; parked in the alts
  pop hl
  call F32LOAD   ; DEHL = the right
  exx            ; left DEHL, right alts
  pop af         ; the operation
  or a           ; 0 adds
  jr z,F32ADD
  dec a          ; 1 subtracts
  jr z,F32SUB
  dec a          ; 2 multiplies
  jr z,F32MUL
  call FDIV      ; 3 divides
  jr F32DONE

F32ADD:
  call FADD
  jr F32DONE

F32SUB:
  call FSUB      ; flips the sign in D'
  jr F32DONE

F32MUL:
  call FMUL

F32DONE:
  call F32CAN    ; any zero becomes +0
  pop bc         ; the destination
  ld a,l
  ld (bc),a      ; byte 0, the lowest
  inc bc
  ld a,h
  ld (bc),a      ; byte 1
  inc bc
  ld a,e
  ld (bc),a      ; byte 2
  inc bc
  ld a,d
  ld (bc),a      ; sign and exponent
  exx            ; the caller's
  pop hl         ; alternates back
  pop de
  pop bc
  exx
  pop iy         ; and IY
  ret
