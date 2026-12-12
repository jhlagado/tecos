; Demo child built for each tool name.
; The managed record points directly
; to entry. No standalone EX command.

%INCLUDE "../src/abi.inc"
%INCLUDE "supv.inc"

          ORG   $0100

Hdr:      DB    'D',SVCFMT,0,1
          DW    0,0,0,0
          DB    0,0,0
          DW    0
          DB    "TOOLNAME"

; Publish the relocated entry.

init:
  ld hl,Record
  xor a          ; successful INIT
  ret

; No hooks survive a tool call.

remove:
  xor a          ; permit unload
  ret

Record:   DW    0
          DB    "HANDOFF ",1
          DW    entry

; IX addresses the caller's context.
; Save the supervisor's return stack,
; use our private stack during BDOS.

entry:
  ld (Saved),sp
  ld sp,StackTop
  ld a,(ix+VISITS)  ; previous tool's
                    ; shared digit
  inc a
  cp 10          ; modulo ten
  jr c,.show
  xor a

.show:
  ld (ix+VISITS),a
  add a,'0'      ; display this visit
  ld (Digit),a
  ld de,Prompt
  ld c,9         ; identify this tool
  call $0005

.key:
  ld c,1         ; echoed console input
  call $0005
  and $DF        ; accept lower case
  cp 'N'
  jr z,.exit     ; request the other
  cp 'Q'
  jr nz,.key     ; ignore other keys

.exit:
  di             ; foreground return
  ld sp,(Saved)  ; back to supervisor
  ret            ; A holds N or Q

Prompt:   DB    13,10,"TOOLNAME"
Digit:    DB    '0'
          DB    " N next  Q quit $"
Saved:    DW    0
StackLow: DS    64
StackTop:
