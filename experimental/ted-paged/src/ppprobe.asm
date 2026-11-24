; Native partial-partition inspection
; and prepared forward replacement.

%INCLUDE "rbprobe.asm"
%INCLUDE "rrecord.asm"
%INCLUDE "ppart.asm"
%INCLUDE "ppmove.asm"

PPENDASM:
  DS (STACK-512-$)>>15
