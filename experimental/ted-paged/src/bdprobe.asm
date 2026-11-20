; Native file-service capability probe.
; Host supplies function/parameter RAM;
; CALL 5 executes the unmodified ROM.

BDOS      EQU   5
STACK     EQU   $3F00

  ORG $100
  ld sp,STACK

PARK:
  jp PARK

INVOKE:
  ld a,(FN)
  ld c,a
  ld de,(PARAM)
  call BDOS
  ld (RESULT),a
  ld (WORDRES),hl
  ld (BCRES),bc
  push af
  pop hl
  ld (FLAGS),hl
  ret

FN:       DB    0
PARAM:    DW    0
RESULT:   DB    0
WORDRES:  DW    0
BCRES:    DW    0
FLAGS:    DW    0
