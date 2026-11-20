; Byte-backed diagnostic, not editor.

%INCLUDE "vprobe.asm"
%INCLUDE "vtext.asm"

VTCODE:
  DS (STACK-512-$)>>15
