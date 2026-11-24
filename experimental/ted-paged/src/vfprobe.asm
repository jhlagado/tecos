; Localized map with original backing.
; Controlled source writes are tests.

%INCLUDE "vprobe.asm"
%INCLUDE "vtext.asm"
%INCLUDE "vofast.asm"
%INCLUDE "vhread.asm"
%INCLUDE "vfappend.asm"
%INCLUDE "idcore.asm"
%INCLUDE "vffused.asm"
%INCLUDE "orig.asm"

VFCODE:
  DS (STACK-512-$)>>15
