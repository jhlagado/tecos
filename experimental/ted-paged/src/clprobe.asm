; Classic Save over the export.
; No window or cold recovery here.

%INCLUDE "vjlayout.asm"
%INCLUDE "vprobe.asm"
%INCLUDE "vtext.asm"
%INCLUDE "vofast.asm"
%INCLUDE "vhread.asm"
%INCLUDE "vfappend.asm"
%INCLUDE "idcore.asm"
%INCLUDE "vjbridge.asm"
%INCLUDE "vjorig.asm"
%INCLUDE "vjsave.asm"
%INCLUDE "japply.asm"
%INCLUDE "jwcore.asm"

VJLOWEND:
  DS (STACK-512-$)>>15
  DS $5D00-$

%INCLUDE "xport.asm"
%INCLUDE "clsave.asm"
%INCLUDE "clagain.asm"

VXEND:
  DS ($6700-$)>>15
  DS $7400-$

%INCLUDE "vjio.asm"
%INCLUDE "jprep.asm"
%INCLUDE "jcheck.asm"

VJHIEND:
  DS ($8000-$)>>15
