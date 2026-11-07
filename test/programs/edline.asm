; Native editor-header parser driver.
; The host supplies a bounded input and
; checks the native result at CHECK.
; No BASIC statement is evaluated by the
; host or by this component driver.

  ORG $0100
  jp MAIN
%include "EDITOR.ASM"

; Call EDLINE on externally supplied
; INPUT bytes with a private stack.
; Stop after each call for inspection.
; All registers and flags are scratch.

MAIN:
  ld sp,$3100    ; independent CPU stack

TICK:
  ld hl,INPUT
  call EDLINE    ; actual native parser

CHECK:
  nop            ; inspect parser result
  jp TICK        ; next supplied input
INPUT:    DS    256

FINISH:
  DB "BZED"
  DW MAIN,TICK,CHECK,INPUT
