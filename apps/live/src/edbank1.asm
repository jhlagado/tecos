  ALIGN 256

ov1:
  DB 'D',4,0,1
  DW 0,0,0,0
  DB 0,0,0
  DW 0
  DB "LIVEOV1 "

ov1I:
  ld hl,0

ov1R:
  xor a
  ret
  DS 2

ov1B:
%INCLUDE "e1main.asm"
%INCLUDE "e1asm.asm"
%INCLUDE "e1clip.asm"

ov1E:
  DS 31-((ov1E-ov1B+7)&31)
  DB "LIVE",1,1
  DW ov1E-ov1B

ov1X:
