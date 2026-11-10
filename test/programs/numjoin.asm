; Assembly check for the numeric
; runtime as one image. The f32 core
; (FPCORE.INC), the binary, unary,
; decimal, formatter and integer
; modules are assembled together.
; tools/qualify-numeric-join.mjs builds
; it twice with TAS and never runs it.
; From the NJON record it checks that
; the names resolve without clashes,
; the code is the sum of the modules'
; known sizes and ends below the 6000h
; workspace and the formatter is 769
; bytes. Each module's behaviour has
; its own fixture.

  ORG $0100
  jp NJSTART

; The decimal workspace, 400 bytes. The
; formatter's workspace lies inside it.

DWORK     EQU   $6000
FWORK     EQU   DWORK
%include "FPCORE.INC"
%include "F32BIN.ASM"
%include "F32UNA.ASM"
%include "DECSTATE.ASM"
%include "DECWIDE.ASM"
%include "DECPARSE.ASM"
%include "DECF32.ASM"
%include "FMTSTATE.ASM"
%include "F32FMT.ASM"
%include "F32INT.ASM"

NJEND:

; The image is only assembled, so its
; entry just warm boots if it is run.

NJSTART:
  jp 0           ; back to TEC-OS

; The fatal hooks the modules jump to.
; Nothing here calls them.

TRAP_IQ:

TRAP_DIV:

TRAP_FOV:

TRAP_NAR:
  jp 0           ; never reached

; Magic, then the code end, FP_VAR,
; DWORK, F32BIN, F32DEC, F32FMT, FTABLE
; and FMTEND for the host to read.

  DB "NJON"
  DW NJEND,FP_VAR,DWORK,F32BIN
  DW F32DEC,F32FMT,FTABLE,FMTEND
