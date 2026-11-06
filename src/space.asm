; Advance HL past spaces and tabs in the
; source line. Return the first other
; byte in A and leave HL on it. Only AF
; and HL change; no flags result is
; promised.

SPACES:
  ld a,(hl)
  cp 32          ; ordinary source space
  jr z,SPACEINC
  cp 9           ; source tab, not data
  ret nz

SPACEINC:
  inc hl
  jr SPACES      ; keep first other byte

