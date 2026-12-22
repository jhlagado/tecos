; The f32 load, unary and binary entries
; and the core below them.

FP_VAR    EQU   FWORK
TRAP_IQ   EQU   QHOOK
TRAP_DIV  EQU   DHOOK
TRAP_FOV  EQU   OHOOK

%include "F32LOAD.ASM"
%include "F32UNA.ASM"
%include "F037.ASM"
%include "F039.ASM"
%include "F03A.ASM"
%include "F03B.ASM"
%include "F03C.ASM"
%include "F03D.ASM"
%include "F32OPER.ASM"

MFBINARY  EQU   F32BIN
