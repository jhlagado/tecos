; Isolated localized-index candidate.
; Not a complete editor or adoption.

%INCLUDE "bdprobe.asm"
%INCLUDE "v32.asm"
%INCLUDE "crc32.asm"
%INCLUDE "vcore.asm"
%INCLUDE "vnode.asm"
%INCLUDE "vbatch.asm"
%INCLUDE "vpack.asm"

VCODE:
  DS (STACK-256-$)>>15
