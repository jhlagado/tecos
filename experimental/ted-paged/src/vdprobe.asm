; Whole-window/changed-range spill.
; Same code/RAM in both modes.

%INCLUDE "vaprobe.asm"
%INCLUDE "vdadapt.asm"
%INCLUDE "window.asm"
%INCLUDE "vdiff.asm"

VDCODE:
  DS (STACK-512-$)>>15
