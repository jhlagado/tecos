; Immutable arithmetic source groups.
; The compiler only copies these bytes;
; it never executes these helpers.
; Thus the source scratch binding may
; alias decimal work. Output scratch is
; separately bound and zero-emitted.

FP_VAR    EQU   NUMWORK
NACBASE:
%include "F037.ASM"
%include "F038.ASM"
%include "F039.ASM"
%include "F03A.ASM"
%include "F03B.ASM"
%include "F03C.ASM"
%include "F03D.ASM"
NALBASE:
%include "F32LOAD.ASM"
NABBASE:
%include "F32OPER.ASM"
NAUBASE:
%include "F32UNA.ASM"
NAFBASE:
%include "F32FLOOR.ASM"
NAMFIX:
%include "ARFIX.INC"
NIFIX:
%include "IFBASE.INC"
NAMEND:
