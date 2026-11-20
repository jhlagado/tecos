; Byte-backed diagnostic, not editor.

%INCLUDE "vprobe.asm"
%INCLUDE "vtext.asm"
%INCLUDE "vtfast.asm"

VTCODE:
  DS (STACK-512-$)>>15
