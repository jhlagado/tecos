; Test driver for the GOSUB and RETURN
; frame stack in the runtime's
; src/runtime/control.asm. Run by
; tools/qualify-control-frames.mjs.
; For each call the host sets MODE, the
; arena bounds, the continuation and
; the line, runs to CHECK and reads
; LASTERR, the carry, HL and DE there.
; It compares the arena, CTNEXT and the
; frame head at RT_CTX+6 with a model
; of seven-byte GOSUB frames. It also
; checks that IX, IY and the alternates
; are kept, SP is back at STKTOP and
; nothing outside the arena, the state,
; RT_CTX, LASTERR and the stack changed.

  ORG $0100
  jp MAIN
%include "CONTROL.ASM"

; Run the operation MODE selects: 0 is
; CTINIT on BASEARG..LIMITARG, 1 is
; GSUBPUSH of CONTARG for line LINEARG
; and 2 is RRETURN, which returns the
; continuation in HL. Stop at CHECK,
; then go round again. Never returns.
; Main registers and flags are scratch.

MAIN:
  ld sp,STKTOP   ; our own stack

TICK:
  xor a          ; 0 unless a stub runs
  ld (LASTERR),a
  ld a,(MODE)
  or a           ; 0: set the arena
  jr z,INIT
  cp 1           ; 1: GOSUB
  jr z,DOPUSH
  call RRETURN   ; 2: RETURN
  jr CHECK

INIT:
  ld hl,(BASEARG)
  ld de,(LIMITARG)
  call CTINIT    ; carry set: refused
  jr CHECK

DOPUSH:
  ld hl,(CONTARG)
  ld de,(LINEARG)
  call GSUBPUSH

CHECK:
  nop            ; host reads results
  jp TICK        ; the next call

; Stand-in for the runtime's BASIC error
; exit, which the component jumps to.
; The real one prints and ends the
; program. This one sets LASTERR to 1
; and returns to TICK's call, keeping
; HL (the line) and DE (the message)
; for the host to read.

CTERROR:
  ld a,1         ; a BASIC error
  ld (LASTERR),a
  scf            ; as a failed call
  ret

; Stand-in for the runtime's fatal exit
; on a corrupt frame chain. It sets
; LASTERR to 3 and returns to TICK's
; call in the same way.

RT_FAIL:
  ld a,3         ; corrupt state
  ld (LASTERR),a
  scf            ; as a failed call
  ret

; Two distinct continuations for GOSUB
; frames. RETURN hands them back in HL
; and they are never run.

TARGETA:
  nop            ; never run
  ret

TARGETB:
  nop            ; never run
  ret
MODE:     DB    0
LASTERR:  DB    0
BASEARG:  DW    0
LIMITARG: DW    0
CONTARG:  DW    0
LINEARG:  DW    0

; The runtime context. The line is at
; +0 and the frame head at +6.

RT_CTX:   DS    28

; Magic and the addresses the host
; reads.

RECEIPT:
  DB "BZCT"
  DW MAIN,TICK,CHECK,MODE,LASTERR
  DW BASEARG,LIMITARG,CONTARG,LINEARG
  DW RT_CTX,CTBASE,CTLIMIT,CTNEXT
  DW CTOOM,CTRETMSG,TARGETA,TARGETB
  DW STKBASE,STKTOP

; The stack. Its lowest 16 bytes are a
; guard, so a deep stack shows.

STKBASE:  DS    768

STKTOP:

COMEND:
