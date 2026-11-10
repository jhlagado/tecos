; Test driver for the compiler's symbol
; table in src/symbols.asm. Run by
; tools/qualify-symbols.mjs, which sets
; MODE, the bounds and an eight-byte
; record for each call and runs to
; CHECK. There it reads A, the carry
; and HL and compares the table rows
; with a model sorted on the four key
; bytes. It also checks that IX, IY and
; the alternates are kept, SP is back
; at STKTOP and nothing outside the
; table, its state and the stack was
; written.

  ORG $0100
  jp MAIN
%include "SYMBOLS.ASM"

; Run the operation MODE selects: 0 is
; SINIT on BASEARG..LIMITARG, 1 SLOOKUP
; and 2 SENTER on the record at PACKPTR.
; Stop at CHECK, then go round again.
; Never returns. The operation's
; results are in A, HL and the carry at
; CHECK.

MAIN:
  ld sp,STKTOP   ; our own stack

TICK:
  ld a,(MODE)    ; the operation
  or a           ; 0: set the bounds
  jr z,DOINIT
  cp 1           ; 1: find only
  jr z,DOLOOK

; PACKPTR is normally PACKET, but the
; host may aim it at a live row to test
; a record that overlaps the table.

  ld hl,(PACKPTR)
  call SENTER    ; find or insert
  jr CHECK

DOLOOK:
  ld hl,(PACKPTR)
  call SLOOKUP   ; never changes rows
  jr CHECK

DOINIT:
  ld hl,(BASEARG)
  ld de,(LIMITARG)
  call SINIT     ; an empty table

CHECK:
  nop            ; host reads results
  jp TICK        ; the next call
MODE:     DB    0
BASEARG:  DW    0
LIMITARG: DW    0
PACKET:   DS    8
PACKPTR:  DW    PACKET

; Magic and the addresses the host
; reads.

RECEIPT:
  DB "BZSY"
  DW MAIN,TICK,CHECK,MODE,BASEARG
  DW LIMITARG,PACKET,SBASE,SEND,SLIMIT
  DW SLO,SREC,SCMP,STKBASE,STKTOP
  DW PACKPTR,SCOPY,SRANGE

; The stack. Its lowest 16 bytes are a
; guard, so a deep stack shows.

STKBASE:  DS    768

STKTOP:
