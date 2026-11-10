; Test driver for CRUNCH, the keyword
; tokenizer in src/lex.asm. Run by
; tools/qualify-tokenizer.mjs. The host
; writes a zero-ended source line at
; INPUT, runs to CHECK and compares the
; tokens left in place there with bytes
; stored by the reference BASIC. It
; checks that HL is back at INPUT, SP
; at STKTOP, the guard bytes and the
; tail of INPUT unchanged, and that
; nothing was written outside INPUT,
; KTOKEN and the stack.

  ORG $0100
  jp MAIN
%include "LEX.ASM"
%include "UPPER.ASM"
%include "KEYWORDS.INC"

; Crunch INPUT, stop at CHECK, then go
; round again for the next line. Never
; returns. AF, BC and DE change. HL is
; INPUT at CHECK.

MAIN:
  ld sp,STKTOP   ; our own stack

TICK:
  ld hl,INPUT    ; crunched in place
  call CRUNCH

CHECK:
  nop            ; host reads tokens
  jp TICK        ; the next line

; INPUT has guard bytes on each side,
; which the host fills and checks.

GUARDLO:  DS    16
INPUT:    DS    256
GUARDHI:  DS    16

; Magic and the addresses the host
; reads.

RECEIPT:
  DB "BZLX"
  DW MAIN,TICK,CHECK,INPUT,KTOKEN
  DW GUARDLO,GUARDHI,STKBASE,STKTOP
  DW UPPER,KEYWORDS

; The stack. Its lowest 16 bytes are a
; guard too, so a deep stack shows.

STKBASE:  DS    768

STKTOP:
