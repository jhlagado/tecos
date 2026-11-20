; Isolated localized-index candidate.
; Not a complete editor or adoption.

%INCLUDE "bdprobe.asm"
%INCLUDE "v32.asm"
%INCLUDE "crc32.asm"
%INCLUDE "vcore.asm"
%INCLUDE "vnode.asm"
%INCLUDE "vbatch.asm"
%INCLUDE "vchunk.asm"
%INCLUDE "vpack.asm"
%INCLUDE "vsplice.asm"
%INCLUDE "vavl.asm"
%INCLUDE "vstruct.asm"
%INCLUDE "vsplit.asm"
%INCLUDE "vrange.asm"
%INCLUDE "vcoal.asm"

VCODE:
  DS (STACK-512-$)>>15
