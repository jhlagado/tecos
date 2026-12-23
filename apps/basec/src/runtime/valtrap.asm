; The error exits of the decimal parser
; that VAL and INPUT use at run time.
; The parser is the compiler's own,
; assembled into the library with these
; traps. The imports are the console
; context and the transfer module's
; error raise.

; A value too large for f32: OVERFLOW
; at the line in context word 0. The
; parser's checks for a state that
; cannot happen, TRAP_IQ, take the same
; exit. Never returns.

TRAP_FOV:
  ld hl,(RT_CTX)
  ld de,DVOVM    ; OVERFLOW
  ld b,DVOVN     ; its length
  jp GORAIS      ; never returns

DVOVM:    DB    "?OVERFLOW ERROR IN "
DVOVN     EQU   $-DVOVM
TRAP_IQ   EQU   TRAP_FOV
