; Read-only creation allocation gate.

%INCLUDE "bdprobe.asm"
%INCLUDE "dirpage.asm"
%INCLUDE "crc32.asm"
%INCLUDE "dstream.asm"
%INCLUDE "dguard.asm"
%INCLUDE "dalloc.asm"

DAENDASM:
  DS (STACK-512-$)>>15
