; Native line/address-table driver. Host
; supplied records are processed by the
; Z80 routines under pinned TEC-OS.
; Explicit checkpoints expose results.

  ORG $0100
  jp MAIN
%include "NORMAL.ASM"
%include "LINES.ASM"

; Initialize the reusable arena and own
; CPU stack. Zero notes a line;
; operation one looks up NUMBER. Return
; to CHECK for native state inspection.
; Main registers and flags are scratch.

MAIN:
  ld sp,STKTOP   ; private CPU stack
  call LINIT     ; table after COMEND

TICK:
  ld a,(MODE)
  cp 3           ; reset starts a scan
  jr z,RESET
  cp 2           ; close validates end
  jr z,CLOSE
  or a           ; select note or search
  jr nz,LOOK     ; one requests lookup
  call LNOTE
  jr CHECK

RESET:
  call LRESET    ; new scan cursor
  jr CHECK

CLOSE:
  call LCLOSE    ; end-of-scan invariant
  jr CHECK

LOOK:
  ld de,(NUMBER)
  call LLOOKUP   ; native address search

CHECK:
  nop            ; inspect actual result
  jp TICK

; Model the compiler's terminal capacity
; error as a returning test checkpoint.
; Return A one/carry set to the driver.

CAPACITY:
  ld a,1
  scf            ; refused growth
  ret

; Model the compiler's terminal changed
; layout failure for inspection.
; Return A two/carry set to the driver.

CHANGED:
  ld a,2
  scf            ; changed key/address
  ret
PASS:     DB    1
MODE:     DB    0
NPHASE:   DB    0
NUMBER:   DW    0
POS:      DW    0
LCURSOR:  DW    0
LTARGET:  DW    0

RECEIPT:
  DB "BZLT"
  DW MAIN,TICK,CHECK,PASS,MODE
  DW NUMBER,POS,LCURSOR,NEND
  DW NBASE,NLIMIT,NPHASE,LTARGET
  DW STKBASE,STKTOP
STKBASE:  DS    768

STKTOP:

COMEND:
