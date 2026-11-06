; Selective control-runtime startup.
; This current module set has no dynamic
; strings, heap or evaluation consumers.
; Reserve otherwise unused free TPA for
; checked upward-growing control frames.
; Mixed allocator partition stays open.

; Enter after console startup validated
; the footer and initialized RT_CTX.
; Transfer ownership of [imageEnd,
; cpuStackLow) from empty string space
; to control, preserving the fixed CPU
; stack reservation. Jump to application
; after CTINIT or fail terminally. Main
; registers change; no BASIC frame used.

CTRLBOOT:

; old string high is arena limit

  ld de,(RT_CTX+12)

; image end is control base

  ld hl,(RT_CTX+14)

; no strings own the arena

  ld (RT_CTX+12),hl
  call CTINIT    ; checked owned arena
  jp c,RT_FAIL   ; invalid owned extent
  jp CTAPP       ; first BASIC statement
%include "CONTROL.ASM"

CTAPP:
  DB "BZCT"
  DW CTRLBOOT,GSUBPUSH,RRETURN,CTAPP
  DW CTBASE,CTLIMIT,CTNEXT
