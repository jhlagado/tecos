  DS ov2+13*256-$

ov3:
  DB 'D',4,0,1
  DW 0,0,0,0
  DB 0,0,0
  DW 0
  DB "LIVEOV3 "

ov3I:
  ld hl,0

ov3R:
  xor a
  ret
  DS 2

ov3B:
%INCLUDE "e3lcd.asm"
%INCLUDE "e3clip.asm"
%INCLUDE "e3find.asm"

ov3E:
  DS 31-((ov3E-ov3B+7)&31)
  DB "LIVE",1,3
  DW ov3E-ov3B

ov3X:
