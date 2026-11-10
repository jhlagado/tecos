; The arithmetic modules as one source
; group, with a base label for each. No
; source includes this file now: the
; compiler takes these modules from
; BAZA.RTL, as MODTAB in data.asm lists
; them, and never runs them itself.

; Their scratch, FP_VAR, would alias the
; decimal kernel's work, which is safe
; only because these bytes are copied
; and never run. A program gets its own
; zeroed scratch.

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
