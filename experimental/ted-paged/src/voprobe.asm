; Localized map with original backing.
; Controlled source writes are tests.

%INCLUDE "vprobe.asm"
%INCLUDE "vtext.asm"
%INCLUDE "vofast.asm"
%INCLUDE "vhread.asm"
%INCLUDE "vappend.asm"
%INCLUDE "idcore.asm"
%INCLUDE "vobridge.asm"
%INCLUDE "orig.asm"

VOCODE:
  DS (STACK-512-$)>>15
