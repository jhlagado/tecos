; Native transaction integration probe.

%INCLUDE "ovprobe.asm"
%INCLUDE "jio.asm"
%INCLUDE "jprep.asm"
%INCLUDE "jcheck.asm"
%INCLUDE "japply.asm"

JCODE:
  DS (STACK-256-$)>>15
