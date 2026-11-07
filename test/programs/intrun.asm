; Native floor/conversion fixture.
; Raw input and operation are seeded
; by observer, never result bytes.

  ORG $0100
  jp QISTART
%include "F32INT.ASM"
%include "ICOUNT.INC"

; Exercise each operation with native
; index/alternate register sentinels.
; Reset stack after fatal hooks, then
; terminate through real OS warm boot.

QISTART:
  ld hl,NCASES   ; bounded vector count
  ld (QICOUNT),hl

QINEXT:
  ld sp,QITOP    ; discard fatal frames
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
  ld a,(QIOP)    ; vector operation

; owned input view may be unaligned

  ld hl,(QISRC)

; output view may overlap input

  ld de,(QIDEST)
  or a           ; operation0 is floor
  jr z,QIFLOOR
  dec a
  jr z,QITOINT   ; operation1 narrows

QICALL:
  call I16F32    ; exact promotion
  jr QIRET

QIFLOOR:
  call F32FLO    ; in-place floor
  jr QIRET

QITOINT:
  call F32I16    ; checked narrowing

QIRET:
  xor a          ; success status0

QISTORE:
  ld hl,(QICOUNT)
  dec hl         ; complete one vector
  ld (QICOUNT),hl
  ld a,h
  or l
  jp nz,QINEXT
  ld c,26        ; restore default DMA
  ld de,$0080
  call 5
  jp 0           ; real OS warm boot

; Nonreturning quantity hook. Observer
; checks atomic output before nextcase.

TRAP_IQ:
  ld a,1
  jp QISTORE

QICOUNT:
  DW 0
QIOP:
  DB 0
QIDEST:
  DW 0
QISRC:
  DW 0
QIVALUE:
  DS 8
QIGUARD:
  DS 16
QIPAD:
  DS 16
QISTACK:
  DS 768
QITOP:
  DB "INTC"
  DW QINEXT,QICALL,QIFLOOR,QITOINT
  DW QIRET,QISTORE,QICOUNT,QIOP
  DW QIDEST,QISRC,QIVALUE,QISTACK
  DW QITOP
  DW QISTART,F32FLO,INTEND,TRAP_IQ
