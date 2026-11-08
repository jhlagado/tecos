; Selective control-runtime startup.
; Free memory is split as Microsoft
; BASIC splits it: control frames take a
; fixed arena after the image, arrays
; grow up from its end and strings grow
; down from the top, so arrays and
; strings meet in the middle.

CTSIZE    EQU   1024

; Enter after console startup validated
; the footer and initialized RT_CTX.
; Give control at most CTSIZE bytes of
; [imageEnd, string low), then start
; the array space at its end. Jump to
; the application after CTINIT or fail
; terminally. Main registers change; no
; BASIC frame used.

CTRLBOOT:
  ld hl,(RT_CTX+14)
  ld de,CTSIZE   ; the fixed arena
  add hl,de      ; its proposed end
  jr c,CTSMALL   ; past the top
  ex de,hl       ; DE = proposed end
  ld hl,(RT_CTX+12)
  or a           ; clear borrow
  sbc hl,de      ; room above it?
  jr nc,CTFITS

CTSMALL:
  ld de,(RT_CTX+12)

CTFITS:
  ld hl,(RT_CTX+14)
  push de        ; arena limit
  call CTINIT    ; checked owned arena
  pop de
  jp c,RT_FAIL   ; invalid owned extent
  ex de,hl       ; HL = arena limit
  ld (RT_CTX+10),hl
  ld (RT_CTX+20),hl
  jp CTAPP       ; first BASIC statement
%include "CONTROL.ASM"

CTAPP:
  DB "BZCT"
  DW CTRLBOOT,GSUBPUSH,RRETURN,CTAPP
  DW CTBASE,CTLIMIT,CTNEXT
