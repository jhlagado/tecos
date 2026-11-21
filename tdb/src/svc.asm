; The resident loader owns this
; allocation and the RST 30h slot.

hdr: DB 'D',0,0,$41
  DW 0,0,0,0
  DB 0,0,0
  DW 0
  DB "TBG     "
  DB "EX",1
ready: DB 2
  DW 41
  DB "TBG     ",0,1
  jp entry

init:
  call lcdAbi
  jr nz,.noAbi
  ld hl,idleRst
  ld ($0031),hl
  ld a,$C3
  ld ($0030),a
  ld hl,ready
  set 0,(hl)
  ld hl,comRec
  xor a
  ret
.noAbi:
  scf
  ret

remove:
  xor a
  ret

idleRst:
  ret

comRec:
  DW fileRec
  DB "COMSTART",1
  DW comStart
fileRec:
  DW keyRec
  DB "COMFILE ",1
  DW comFile
keyRec:
  DW 0
  DB "KEYBREAK",1
  DW keyBreak

svcArm: DB 0
svcEnd: DW 0
svcName: DW 0
svcUser: DB 0

; Leave a stack gap below the service when taking over an image.
SVCGAP EQU 128

; Take over the prepared launch once. The regular entry sets
; svcEnd to zero and uses TDB's own file loader.
comStart:
  ld bc,0
comFile:
  ld (svcName),bc
  ld (svcUser),a
  ld a,(svcArm)
  or a
  ret z
  ld hl,hdr-SVCGAP
  or a
  sbc hl,de
  ret c          ; No room for the target stack. Leave the arm set.
  xor a
  ld (svcArm),a
  ld (svcEnd),de
  jp svcBegin

; Claim a blocked read only while TBG owns the program's BDOS
; vector. The read and its stack stay live. Hardware I/O only.
keyBreak:
  ld hl,($0006)
  ld de,svcArena
  or a
  sbc hl,de
  jr z,.own
  or a
  ret
.own:
  ld (keySP),sp
  ld sp,keyTop
  ld hl,keyRows
  call lcdDraw
.wait:
  call lcdPoll
  cp $20
  jr nz,.wait
.release:
  call lcdPoll
  jr nz,.release
  ld sp,(keySP)
  scf
  ret

keyRows:
  DB "TBG: INPUT PAUSED   "
  DB "INPUT READ PENDING  "
  DB "R  Resume input     "
  DB "                    "
keySP: DW 0
       DS 64
keyTop:

; TDB's scratch offsets are relative
; to the body, so the arena is adjacent.
svcArena: DS ARENA
