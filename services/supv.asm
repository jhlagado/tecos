; Cooperative resident-service session.
; One quiescent foreground caller with
; interrupts disabled owns each context.
; The context protects its starting
; residents, tracks the accepted head
; and generation, and retains program
; restart vectors across each operation.

%INCLUDE "../src/abi.inc"
%INCLUDE "supv.inc"

          ORG   $0100

Hdr:      DB    'D',SVCFMT,0,1
          DW    0,0,0,0
          DB    0,0,0
          DW    0
          DB    "SUPV    "

; Publish only on ABI 6.8 or later.

init:
  ld a,(ABIMAJ)  ; major must match
  cp 6           ; current major
  scf            ; refusal or carry
                 ; result
  ret nz         ; major mismatch
  ld a,(ABIMIN)  ; bridge is minor 8
  cp 8           ; require resident API
  ret c          ; propagate refusal
  ld hl,Record   ; publish SUPV record
  xor a          ; A=0, no carry
  ret            ; ordinary return

; LIFO already requires all children
; removed before this service can go.

remove:
  xor a          ; A=0, no carry
  ret            ; ordinary return

Record:   DW    0
%IF typeof MANAGED == "undefined"
          DB    "SUPV    ",1
%ENDIF
%IF typeof MANAGED != "undefined"
          DB    "SUPV    ",2
%ENDIF
          DW    Table
Table:    DW    supBegin,supLoad
          DW    supPop
%IF typeof MANAGED != "undefined"
          DW    supRun
%ENDIF

%INCLUDE "supcore.inc"
%IF typeof MANAGED != "undefined"
%INCLUDE "handoff.inc"
%ENDIF
