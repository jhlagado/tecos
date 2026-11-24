; Cold inspection diagnostic, no repair.

%INCLUDE "jsprobe.asm"
%INCLUDE "rcparse.asm"
%INCLUDE "rcsource.asm"
%INCLUDE "rcrepair.asm"
%INCLUDE "jwcold.asm"

RCCODE:
  DS (STACK-256-$)>>15
