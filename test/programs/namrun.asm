; Native name scanner component driver.
; The host supplies bounded transient
; text and inspects register results.
; No variable allocation or BASIC runs.

  ORG $0100
  jp MAIN
%include "NAMES.ASM"
%include "SPACE.ASM"
%include "UPPER.ASM"

; Use the private CPU stack and scan
; INPUT repeatedly. Host observes CHECK
; after CALL/RET, before JP TICK. Main
; are results; no caller state needed.

MAIN:
  ld sp,STKTOP   ; private bounded stack

TICK:
  ld hl,INPUT
  call NAMEKEY   ; native identity scan

CHECK:
  nop            ; inspect result tuple
  jp TICK
GUARDLO:  DS    16
INPUT:    DS    256
GUARDHI:  DS    16

RECEIPT:
  DB "BZNM"
  DW MAIN,TICK,CHECK,INPUT
  DW GUARDLO,GUARDHI,STKBASE,STKTOP
  DW NAMEKEY,SPACES,UPPER
STKBASE:  DS    768

STKTOP:
