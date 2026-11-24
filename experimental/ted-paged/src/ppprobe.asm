; Native partial-partition inspection.

%INCLUDE "rbprobe.asm"
%INCLUDE "rrecord.asm"
%INCLUDE "ppart.asm"

PPENDASM:
  DS (STACK-512-$)>>15
