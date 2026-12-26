  DS ov3+13*256-$

ov4:
  DB 'D',4,0,1
  DW 0,0,0,0
  DB 0,0,0
  DW 0
  DB "LIVEOV4 "

ov4I:
  ld hl,0

ov4R:
  xor a
  ret
  DS 2

ov4B:
%INCLUDE "e4rows.asm"

ov4E:
  DS 31-((ov4E-ov4B+7)&31)
  DB "LIVE",1,4
  DW ov4E-ov4B

ov4X:
