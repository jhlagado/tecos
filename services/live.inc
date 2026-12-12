; Optional foreground SHELL session.
; The development profile reserves a
; lower page for external tool work.

%INCLUDE "session.inc"

%IF typeof V_DEV == "undefined"
LIVEBASE  EQU   $7900
LIVEEND   EQU   $7A00
ROUTE     EQU   LIVEBASE+92
%ENDIF
%IF typeof V_DEV != "undefined"
LIVEBASE  EQU   $6000
LIVEEND   EQU   $6100
PROJECT   EQU   LIVEBASE+92
ROUTE     EQU   PROJECT+10
%ENDIF

LIVEFCB   EQU   LIVEBASE+VISITS+1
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
