; Part of the private f32 core, not a
; public interface.

; Compare DEHL with DE'HL' as unsigned
; 32-bit integers. Returns CF set when
; DEHL is lower and ZF set when the two
; are equal. The high words decide
; unless they are equal. FCMP orders
; finite f32 bit patterns through here.
; AF, BC, DE and HL change. The
; alternates are preserved. Uses four
; stack bytes.

CMP32U:
  exx            ; the right operand
  push hl        ; crosses to the main
  push de        ; set by the stack
  exx
  pop bc         ; BC = its high word
  ex de,hl       ; HL = left high word
  or a           ; no borrow in
  sbc hl,bc      ; high words first
  pop bc         ; BC = right low word
  ret nz         ; unequal: decided
  ex de,hl       ; HL = left low word
  sbc hl,bc      ; CF is clear here
  ret            ; CF and ZF for all 32
