  DS ov1+13*256-$

ov2:
  DB 'D',4,0,1
  DW 0,0,0,0
  DB 0,0,0
  DW 0
  DB "LIVEOV2 "

ov2I:
  ld hl,0

ov2R:
  xor a
  ret
  DS 2

ov2B:
%INCLUDE "e2proj.asm"
%INCLUDE "e2files.asm"

ov2E:
  DS 31-((ov2E-ov2B+7)&31)
  DB "LIVE",1,2
  DW ov2E-ov2B

ov2X:
