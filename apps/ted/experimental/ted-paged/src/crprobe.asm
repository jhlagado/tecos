; Native diagnostic reservation maker.

%INCLUDE "bdprobe.asm"
%INCLUDE "dirpage.asm"
%INCLUDE "crc32.asm"
%INCLUDE "dstream.asm"
%INCLUDE "dguard.asm"
%INCLUDE "dalloc.asm"
%INCLUDE "dcreate.asm"

DCENDASM:
  DS (STACK-512-$)>>15
