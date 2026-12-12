; A live target and its private stack
; remain below the protected limit.
; SUPV owns every child transition.

%INCLUDE "../src/abi.inc"
%INCLUDE "../services/supv.inc"

          ORG   $0100

; Use a protected stack for SUPV.

start:
  di             ; foreground session
  ld sp,StackTop    ; private stack
  ld bc,$0200+TN_FIND
  ld de,Name     ; require version two
  call TEC_SVC
  jr c,failed    ; no version 2 table
  ld de,SUP_RUN
  add hl,de      ; managed table word
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl       ; SUPV entry
  call invoke    ; one call per session
  jr c,failed
  ld de,Done     ; live target resumed
  jr finish

failed:
  ld de,Error    ; no further requests

finish:
  ld c,9         ; show outcome
  call $0005
  jp $0000       ; ordinary warm boot

; Enter SUPV with the COM return word
; already on the protected stack.

invoke:
  ld de,Context  ; caller-owned state
  ex de,hl
  push de        ; SUPV entry above PC
  ret            ; jump through DE

Name:     DB    "SUPV    "
Done:     DB    13,10,"COM resumed"
          DB    13,10,'$'
Error:    DB    13,10,"Handoff failed"
          DB    13,10,'$'
Context:  DW    StackTop
          DS    FIRST-2
          DB    0,"RED     SVC"
          DS    24
          DB    0,"BLUE    SVC"
          DS    24
StackLow: DS    128
StackTop:
