; Native index qualification driver.
; The harness supplies input at TICK and
; inspects output at CHECK. All index
; instructions execute on the Z80 under
; the pinned TEC-OS machine. This driver
; is a component test, not Baza's native
; compilation acceptance path.

  ORG $0100
  jp MAIN
%include "NORMAL.ASM"

; Initialize the arena with its own
; stack. Call NEDIT repeatedly
; with externally supplied records and
; operation codes. No BDOS is replaced.
; Stop at explicit test checkpoints;
; no registers or flags are preserved.

MAIN:
  ld sp,$3100    ; separate stack window
  ld de,$4000    ; first arena address
  ld hl,(CAP)    ; exclusive arena limit
  call NINIT

TICK:
  ld hl,INPUT
  ld a,(MODE)    ; zero delete, one add
  call NEDIT

CHECK:
  nop            ; inspect native result
  jp TICK        ; next supplied edit
INPUT:    DS    8
MODE:     DB    0
CAP:      DW    $8000

FINISH:
  DB "BZNI"
  DW MAIN,TICK,CHECK,INPUT,MODE
  DW NBASE,NEND,NLIMIT,NENTRY,CAP
