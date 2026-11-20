; Guarded diagnostic catalog capture.

%INCLUDE "bdprobe.asm"
%INCLUDE "dirpage.asm"
%INCLUDE "crc32.asm"
%INCLUDE "dstream.asm"
%INCLUDE "dguard.asm"

DGENDASM:
  DS (STACK-512-$)>>15
