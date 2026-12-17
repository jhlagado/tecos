; TCEDIT.OVL for tests only: the editor
; with two keys that return what TC
; must refuse. ! gives a status beyond
; OSEDIT, # a save request one byte
; longer than the capacity.

%INCLUDE "../../src/abi.inc"
%INCLUDE "tcovl.inc"

  ORG $0100

%INCLUDE "tced.inc"

  DB "!"
  DW badSt
  DB "#"
  DW badLen
  DB 0           ; the key table's end

; Status OSEDIT+1, the length given.

badSt:
  ld bc,(Len0)
  ld a,OSEDIT+1
  jp back

; A save request of the capacity and
; one byte more.

badLen:
  ld hl,(Lim)
  ld de,(Buf)
  or a
  sbc hl,de
  inc hl
  ld b,h
  ld c,l
  ld a,OSEDIT
  jp back

End:
Size      EQU   End-Base
