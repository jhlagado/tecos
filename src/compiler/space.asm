; Skip the spaces and tabs at HL, for
; RST 4 (rst $20) and direct calls.
; Return HL at the first other byte and
; A holding it. Only AF and HL change,
; and the flags are not a result. No
; caller uses it inside a literal, so a
; tab there is never skipped.

spaces:
  ld a,(hl)
  cp 32          ; a space?
  jr z,spaceInc
  cp 9           ; a tab?
  ret nz

spaceInc:
  inc hl
  jr spaces      ; test the next byte
