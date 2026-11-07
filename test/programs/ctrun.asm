; Native control-frame component driver.
; Errors are observed through returning
; test stubs. Production CTERROR and
; RT_FAIL terminate; they never return.

  ORG $0100
  jp MAIN
%include "CONTROL.ASM"

; Use an included private CPU stack and
; invoke the selected component entry.
; The host supplies owned arena bounds,
; continuation and current source line.
; Checkpoint output is native state;
; no BASIC program is interpreted here.
; Main registers and flags are scratch.

MAIN:
  ld sp,STKTOP   ; private CPU stack

TICK:
  xor a          ; reset error receipt

; component error status

  ld (LASTERR),a
  ld a,(MODE)    ; supplied operation
  or a           ; zero selects init
  jr z,INIT
  cp 1           ; one selects PUSH
  jr z,DOPUSH
  call RRETURN   ; nearest GOSUB frame
  jr CHECK

INIT:
  ld hl,(BASEARG)
  ld de,(LIMITARG)
  call CTINIT    ; caller-owned interval
  jr CHECK

DOPUSH:
  ld hl,(CONTARG)
  ld de,(LINEARG)
  call GSUBPUSH  ; frozen PUSH interface

CHECK:
  nop            ; observe native result
  jp TICK

; Record the terminal BASIC-error call
; and return for component inspection.
; Keep its source HL and message DE.
; This is a test stub, never production.

CTERROR:
  ld a,1

; component error status

  ld (LASTERR),a
  scf            ; test callback failed
  ret

; Record invalid internal control state.
; Return is a test-only protocol.
; No arena or context mutation occurs.

RT_FAIL:
  ld a,3

; component error status

  ld (LASTERR),a
  scf            ; test callback failed
  ret

TARGETA:
  nop            ; owned code target
  ret

TARGETB:
  nop            ; second code target
  ret
MODE:     DB    0
LASTERR:  DB    0
BASEARG:  DW    0
LIMITARG: DW    0
CONTARG:  DW    0
LINEARG:  DW    0
RT_CTX:   DS    28

RECEIPT:
  DB "BZCT"
  DW MAIN,TICK,CHECK,MODE,LASTERR
  DW BASEARG,LIMITARG,CONTARG,LINEARG
  DW RT_CTX,CTBASE,CTLIMIT,CTNEXT
  DW CTOOM,CTRETMSG,TARGETA,TARGETB
  DW STKBASE,STKTOP
STKBASE:  DS    768

STKTOP:

COMEND:
