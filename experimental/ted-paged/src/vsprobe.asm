; Conservative spill-space preflight.

%INCLUDE "vtprobe.asm"
%INCLUDE "vsappend.asm"
%INCLUDE "vdadapt.asm"
%INCLUDE "window.asm"
%INCLUDE "vdiff.asm"
%INCLUDE "vspace.asm"

VSCODE:
  DS (STACK-512-$)>>15
