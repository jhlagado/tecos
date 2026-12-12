; Load SUPV.SVC first. The demo keeps
; its image live while two subordinate
; services, ONE.SVC and TWO.SVC, load
; and unload in reverse order. It then
; waits for a key before warm boot.

%INCLUDE "../src/abi.inc"
%INCLUDE "../services/supv.inc"

          ORG   $0100

; The target owns its private stack.

start:
  di             ; foreground contract
  ld sp,$7000    ; private protected
                 ; stack
  ld bc,$0100+TN_FIND
  ld de,Name     ; registered service
                 ; name
  call TEC_SVC   ; locate callable table
  jr c,failed    ; refusal stops the
                 ; demo
  ld (Table),hl  ; keep the exported
                 ; table
  ld hl,Context  ; caller-owned session
  ld c,SUP_INIT  ; establish root token
  call invoke    ; return into this
                 ; target
  jr c,failed    ; refusal stops the
                 ; demo
  ld hl,Context  ; caller-owned session
  ld de,One      ; first unchanged
                 ; service
  ld c,SUP_LOAD  ; load beneath the
                 ; target
  call invoke    ; return into this
                 ; target
  jr c,failed    ; refusal stops the
                 ; demo
  call resumed   ; record continuation
  ld hl,Context  ; caller-owned session
  ld de,Two      ; second unchanged
                 ; service
  ld c,SUP_LOAD  ; load beneath the
                 ; target
  call invoke    ; return into this
                 ; target
  jr c,failed    ; refusal stops the
                 ; demo
  call resumed   ; record continuation
  ld hl,Context  ; caller-owned session
  ld c,SUP_POP   ; remove newest child
  call invoke    ; return into this
                 ; target
  jr c,failed    ; refusal stops the
                 ; demo
  call resumed   ; record continuation
  ld hl,Context  ; caller-owned session
  ld c,SUP_POP   ; remove newest child
  call invoke    ; return into this
                 ; target
  jr c,failed    ; refusal stops the
                 ; demo
  call resumed   ; record continuation
  ld de,Passed   ; observable success
  ld c,9         ; BDOS string output
  call $0005     ; ordinary CP/M
                 ; operation

; Stop here with all children removed.

waitKey:
  ld c,1         ; BDOS console input
  call $0005     ; ordinary CP/M
                 ; operation
  jp $0000       ; ordinary warm boot

; Report refusal and leave by warm boot.

failed:
  ld a,$FF       ; failure marker
  ld (Progress),a   ; publish progress
  ld de,Refused  ; observable refusal
  ld c,9         ; BDOS string output
  call $0005     ; ordinary CP/M
                 ; operation
  jp $0000       ; ordinary warm boot

; A visible continuation in the same
; target after each supervisor return.

resumed:
  ld a,(Progress)   ; existing progress
  inc a          ; next continuation
  ld (Progress),a   ; publish progress
  ret            ; return to live code

; Tail-call the chosen registered word.
; HL=context, DE=FCB, C=word offset.

invoke:
  push hl        ; preserve context
  push de        ; preserve FCB or entry
  ld hl,(Table)  ; registered word table
  ld b,0         ; unsigned table offset
  add hl,bc      ; chosen callable word
  ld e,(hl)      ; entry low byte
  inc hl         ; entry high byte next
  ld d,(hl)      ; entry high byte
  push de        ; preserve FCB or entry
  pop ix         ; chosen code address
  pop de         ; recover source FCB
  pop hl         ; recover context
  jp (ix)        ; tail-call registered
                 ; code

Name:     DB    "SUPV    "
Passed:   DB    "Supervisor OK"
          DB    13,10,'$'
Refused:  DB    "Supervisor refused"
          DB    13,10,'$'
Table:    DW    0
Progress: DB    0
Context:  DW    $8100
          DS    SUP_SIZE-2
One:      DB    0,"ONE     SVC"
          DS    24
Two:      DB    0,"TWO     SVC"
          DS    24
