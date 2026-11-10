; The arithmetic entry and its checked
; loader as one block, for builds that
; link them together. Others include
; the two files apart, as mathbody.asm
; does.

%include "F32OPER.ASM"
%include "F32LOAD.ASM"
F32END:
