; Conservative spill-space preflight.

%INCLUDE "vtprobe.asm"
%INCLUDE "vsappend.asm"
%INCLUDE "vdadapt.asm"
%INCLUDE "window.asm"
%INCLUDE "vdiff.asm"
%INCLUDE "vlspace.asm"

VLCODE:
  DS (STACK-512-$)>>15
