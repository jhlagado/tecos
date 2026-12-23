; Diagnostic catalog body producer.

%INCLUDE "bdprobe.asm"
%INCLUDE "dirpage.asm"
%INCLUDE "crc32.asm"
%INCLUDE "dstream.asm"

DSENDASM:
  DS (STACK-512-$)>>15
