; Native sorted compiler symbol driver.
; Host supplies mode, owned bounds and
; an eight-byte packet. Register result
; is observed after the native helper.

  ORG $0100
  jp MAIN
%include "SYMBOLS.ASM"

; Run one requested symbol operation on
; the included private CPU stack. Mode0
; initializes,1looks up,2gets/inserts.
; Main registers/flags are result; the
; host inspects CHECK before next call.

MAIN:
  ld sp,STKTOP   ; independent CPU stack

TICK:
  ld a,(MODE)
  or a           ; init owned arena
  jr z,DOINIT
  cp 1           ; find without mutation
  jr z,DOLOOK
  ld hl,(PACKPTR)

; caller input record

  call SENTER    ; get or insert record
  jr CHECK

DOLOOK:
  ld hl,(PACKPTR)

; caller input record

  call SLOOKUP   ; no arena mutation
  jr CHECK       ; inspect tuple/flags

DOINIT:
  ld hl,(BASEARG)
  ld de,(LIMITARG)
  call SINIT     ; bounds only, no rows

CHECK:
  nop            ; inspect native result
  jp TICK
MODE:     DB    0
BASEARG:  DW    0
LIMITARG: DW    0
PACKET:   DS    8
PACKPTR:  DW    PACKET

RECEIPT:
  DB "BZSY"
  DW MAIN,TICK,CHECK,MODE,BASEARG
  DW LIMITARG,PACKET,SBASE,SEND,SLIMIT
  DW SLO,SREC,SCMP,STKBASE,STKTOP
  DW PACKPTR,SCOPY,SRANGE
STKBASE:  DS    768

STKTOP:
