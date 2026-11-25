; Classic Save over the export.
; No original-record backup or journal.

%INCLUDE "vprobe.asm"
%INCLUDE "vtext.asm"
%INCLUDE "vofast.asm"
%INCLUDE "vhread.asm"
%INCLUDE "vfappend.asm"
%INCLUDE "idcore.asm"
%INCLUDE "clbridge.asm"

CLLOWEND:
  DS (STACK-512-$)>>15
  DS $5D00-$

%INCLUDE "xport.asm"
%INCLUDE "clsave.asm"
%INCLUDE "clagain.asm"

CLTOP:
  DS ($6700-$)>>15
