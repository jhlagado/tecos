; TBG: the TEC-OS debugger service. It
; shows the stopped program on the
; character LCD and takes keys from the
; matrix, leaving the console and the
; 9918 to the program. From the CCP:
; TBG.SVC NAME [tail], or TBG.SVC ARM to
; stop the next COM launched.

; The origin, which tools/build-tdb.mjs
; writes: 0100h, and 0200h to find the
; bytes the service loader relocates.

%INCLUDE "bodyorg.asm"
ARENA EQU 2304
%INCLUDE "svc.asm"
%INCLUDE "main.asm"
%INCLUDE "con.asm"
%INCLUDE "run.asm"
%INCLUDE "cmds.asm"
%INCLUDE "file.asm"
%INCLUDE "syms.asm"
%INCLUDE "list.asm"
%INCLUDE "oper.asm"
%INCLUDE "decode.asm"
%INCLUDE "succ.asm"
%INCLUDE "lcdstop.asm"
%INCLUDE "data.asm"

entry:
  ld hl,DEFTAIL
  ld b,(hl)
  inc hl
.skip:
  ld a,b
  or a
  jr z,.direct
  ld a,(hl)
  cp ' '
  jr nz,.word
  inc hl
  djnz .skip
  jr .direct
.word:
  ld de,armWord
  ld c,3
.match:
  ld a,b
  or a
  jr z,.direct
  ld a,(hl)
  and $DF
  ex de,hl
  cp (hl)
  ex de,hl
  jr nz,.direct
  inc hl
  inc de
  dec b
  dec c
  jr nz,.match
.rest:
  ld a,b
  or a
  jr z,.arm
  ld a,(hl)
  cp ' '
  jr nz,.direct
  inc hl
  djnz .rest
.arm:
  ld a,1
  ld (svcArm),a
  ret
.direct:
  ld hl,0
  ld (svcEnd),hl
  xor a
  ld (svcArm),a
svcBegin:
  ld hl,varBase
  ld de,varBase+1
  ld bc,varEnd-varBase-1
  ld (hl),0
  ldir
  ld hl,svcArena
  jp tdbBody

armWord: DB "ARM"
