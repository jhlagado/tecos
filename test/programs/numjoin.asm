; Combined numerical assembly check.
; No BASIC integration claim: ensure
; selected routines share a namespace.

  ORG $0100
  jp NJSTART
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

; This fixture only checks native TAS
; symbol resolution and image bounds.
; Numerical execution has dedicated
; fixtures with memory/ABI observers.

NJSTART:
  jp 0           ; real OS warm boot

; Fatal fixture hooks share a return
; path. This image does not invoke them
; or assert generated error behavior.

TRAP_IQ:

TRAP_DIV:

TRAP_FOV:

TRAP_NAR:
  jp 0           ; nonreturning hooks
  DB "NJON"
  DW NJEND,FP_VAR,DWORK,F32BIN
  DW F32DEC,F32FMT,FTABLE,FMTEND
