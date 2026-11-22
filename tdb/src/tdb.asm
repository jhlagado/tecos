; TDB: a debugger for TEC-OS programs,
; from the CCP: TDB NAME [tail].
;
; This is the body, assembled at 0200h
; and moved by the loader to the top of
; the TPA below the BDOS, under its
; debug arena. docs/tdb.md describes it.

; The origin, which tools/build-tdb.mjs
; writes: 0200h; 0300h for the bitmap;
; the loader's base, to check
; the relocation.

%INCLUDE "bodyorg.asm"
%IF TBGSVC
ARENA EQU 2304
%ELSE
ARENA EQU 4096
%ENDIF
%IF TBGSVC
%INCLUDE "svc.asm"
%ENDIF
%INCLUDE "main.asm"
%INCLUDE "con.asm"
%INCLUDE "expr.asm"
%INCLUDE "run.asm"
%INCLUDE "cmds.asm"
%INCLUDE "file.asm"
%INCLUDE "syms.asm"
%INCLUDE "list.asm"
%INCLUDE "oper.asm"
%INCLUDE "decode.asm"
%INCLUDE "succ.asm"
%IF LCDPROT
%INCLUDE "lcdstop.asm"
%ENDIF
%INCLUDE "data.asm"

%IF TBGSVC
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
%ENDIF
