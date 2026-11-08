; Error exits for the run-time decimal
; parser that VAL uses. The parser is
; the compiler's own, assembled into the
; library with these traps. An overflow
; is OVERFLOW at the current line; its
; impossible-state trap takes the same
; exit. The imports are the console
; context and the transfer module's
; error raise.

TRAP_FOV:
  ld hl,(RT_CTX)
  ld de,DVOVM    ; OVERFLOW
  ld b,DVOVN
  jp GORAIS      ; never returns

DVOVM:    DB    "?OVERFLOW ERROR IN "
DVOVN     EQU   $-DVOVM
TRAP_IQ   EQU   TRAP_FOV
