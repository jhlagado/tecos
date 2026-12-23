; Test driver for NAMEKEY, the variable
; name scanner in src/names.asm. Run by
; tools/qualify-name-identities.mjs.
; The host writes zero-ended text at
; INPUT, sets BC, IX, IY and the
; alternates to known values and runs
; to CHECK. There it reads A (the kind,
; 3 with carry for no name), the key in
; E and D and HL past the name, and
; checks those registers are kept. The
; text, the guards and SP must be
; unchanged, and only the stack may be
; written.

  ORG $0100
  jp MAIN
%include "NAMES.ASM"
%include "SPACE.ASM"
%include "UPPER.ASM"

; Scan INPUT, stop at CHECK, then go
; round again for the next text. Never
; returns. NAMEKEY's results are in A,
; DE, HL and the carry at CHECK.

MAIN:
  ld sp,STKTOP   ; our own stack

TICK:
  ld hl,INPUT    ; the text to scan
  call NAMEKEY

CHECK:
  nop            ; host reads results
  jp TICK        ; the next text

; INPUT has guard bytes on each side,
; which the host fills and checks.

GUARDLO:  DS    16
INPUT:    DS    256
GUARDHI:  DS    16

; Magic and the addresses the host
; reads.

RECEIPT:
  DB "BZNM"
  DW MAIN,TICK,CHECK,INPUT
  DW GUARDLO,GUARDHI,STKBASE,STKTOP
  DW NAMEKEY,SPACES,UPPER

; The stack. Its lowest 16 bytes are a
; guard too, so a deep stack shows.

STKBASE:  DS    768

STKTOP:
