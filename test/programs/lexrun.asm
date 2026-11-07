; Native tokenizer component driver.
; The host supplies validated body text
; and observes the resulting token bytes
; in place. No statement executes here.

  ORG $0100
  jp MAIN
%include "LEX.ASM"
%include "UPPER.ASM"
%include "KEYWORDS.INC"

; Use a private included CPU stack and
; repeatedly crunch INPUT. The host
; inspects CHECK after the native call.
; AF/BC/DE change; HL returns INPUT.

MAIN:
  ld sp,STKTOP   ; bounded CPU workspace

TICK:
  ld hl,INPUT
  call CRUNCH    ; native keyword crunch

CHECK:
  nop            ; inspect token bytes
  jp TICK
GUARDLO:  DS    16
INPUT:    DS    256
GUARDHI:  DS    16

RECEIPT:
  DB "BZLX"
  DW MAIN,TICK,CHECK,INPUT,KTOKEN
  DW GUARDLO,GUARDHI,STKBASE,STKTOP
  DW UPPER,KEYWORDS
STKBASE:  DS    768

STKTOP:
