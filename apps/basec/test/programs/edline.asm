; Test driver for EDLINE, the editor's
; line-header parser in src/editor.asm.
; tools/qualify-editor-line.mjs runs it.
; The host writes a zero-ended line at
; INPUT, runs to CHECK and reads the
; results there: A is 0 to delete, 1 to
; insert or replace and 2 for a blank
; or refused line, carry is set only on
; refusal, DE is the line number and HL
; the first body byte. It also checks
; that SP is back at 3100h and INPUT is
; unchanged. The BZED record at FINISH
; gives the host the addresses it needs.

  ORG $0100
  jp MAIN
%include "EDITOR.ASM"

; Parse INPUT, stop at CHECK, then go
; round again for the next line. Never
; returns. Every register is scratch.

MAIN:
  ld sp,$3100    ; a stack of our own

TICK:
  ld hl,INPUT
  call EDLINE

CHECK:
  nop            ; host reads results
  jp TICK        ; next supplied line
INPUT:    DS    256

; Magic, then MAIN, TICK, CHECK, INPUT.

FINISH:
  DB "BZED"
  DW MAIN,TICK,CHECK,INPUT
