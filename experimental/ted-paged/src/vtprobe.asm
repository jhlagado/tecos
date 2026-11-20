; Byte-backed diagnostic, not editor.

%INCLUDE "vprobe.asm"
%INCLUDE "vtext.asm"
%INCLUDE "vtfast.asm"
%INCLUDE "vhread.asm"

VTCODE:
  DS (STACK-512-$)>>15
