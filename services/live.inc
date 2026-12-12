; Optional foreground SHELL session.
; Reserve the page below the service
; floor while the prompt is suspended.

%INCLUDE "session.inc"

LIVEBASE  EQU   $7900
LIVEEND   EQU   $7A00
LIVEFCB   EQU   LIVEBASE+VISITS+1
ROUTE     EQU   LIVEFCB+36
ROUTEMAX  EQU   8
STACKLOW  EQU   ROUTE+8*ROUTEMAX+1

; Read and validate in the overlay
; before the protected session starts.

liveCmd:
  ld a,18        ; overlay slot 6
  jp OVLOAD

; Never resume an overlay or the old
; prompt stack from inside the loop.

liveRun:
  call supRun    ; return stays here

liveBack:
  ld sp,STKTOP   ; ordinary LINE again
  jp nc,BDONE    ; Q succeeds

; Report failure on the prompt stack.

liveBad:
  ld de,LiveErr
  jp ERRMSG      ; fail the command

LiveErr:  DB    "LIVE failed$"

%INCLUDE "supcore.inc"
%INCLUDE "handoff.inc"
