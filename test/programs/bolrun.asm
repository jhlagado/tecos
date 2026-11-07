; Native comparison/Boolean fixture.
; Raw operands/operation are seeded
; by observer, never result bytes.

  ORG $0100
  jp QBSTART
QBKERNEL:
%include "F32LOAD.ASM"
%include "F32INT.ASM"
%include "F32CMP.ASM"
%include "F32LOG.ASM"
QBEND:
%include "BCOUNT.INC"

; Exercise public operations with
; index/alternate register sentinels.
; Reset stack after fatal hooks, then
; terminate through real OS warm boot.

QBSTART:
  ld hl,NCASES   ; bounded vector count
  ld (QBCOUNT),hl

QBNEXT:
  ld sp,QBTOP    ; discard fatal frames
  exx            ; caller alternate regs
  ld bc,$2345
  ld de,$6789
  ld hl,$ABCD
  exx
  ld hl,$A5D7    ; exact caller AF'
  push hl
  pop af         ; seed exact caller AF
  ex af,af'
  ld ix,$1357    ; index sentinels
  ld iy,$2468
  ld hl,(QBSRC)  ; owned left/result
  ld de,(QBRIGHT)
  ld a,(QBMODE)  ; compare0 or logic1
  or a
  ld a,(QBOP)    ; operation/mask
  jr nz,QBLOGIC

QBCALL:
  call F32CMP    ; numeric relation
  jr QBRET

QBLOGIC:
  call F32LOG    ; checked bitwise op

QBRET:
  xor a          ; success status0

QBSTORE:
  ld hl,(QBCOUNT)
  dec hl         ; complete one vector
  ld (QBCOUNT),hl
  ld a,h
  or l
  jp nz,QBNEXT
  ld c,26        ; restore default DMA
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Nonreturning quantity hook. Observer
; checks atomic output before nextcase.

TRAP_IQ:
  ld a,1
  jp QBSTORE

QBCOUNT:
  DW 0
QBOP:
  DB 0
QBMODE:
  DB 0
QBRIGHT:
  DW 0
QBSRC:
  DW 0
QBVALUE:
  DS 12
QBGUARD:
  DS 16
QBWPRE:
  DS 16
LOGWORK:
  DS 4
QBWPOST:
  DS 16
QBPAD:
  DS 16
QBSTACK:
  DS 768
QBTOP:
  DB "LOGC"
  DW QBNEXT,QBCALL,QBLOGIC,QBRET
  DW QBSTORE,QBCOUNT,QBOP,QBMODE
  DW QBRIGHT,QBSRC,QBVALUE,QBSTACK
  DW QBTOP,QBSTART,QBKERNEL,QBEND
  DW TRAP_IQ,LOGWORK,F32CMP,CMPEND
  DW F32LOG,LOGEND,F32I16,I16F32
  DW F32LOAD,F32FLO,INTEND
