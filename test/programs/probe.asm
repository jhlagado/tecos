; Native harness console probe. No input
; is required. BDOS prints MESSAGE and
; warm boot returns to the CCP. The
; process ends; no registers or flags
; are returned to a caller.

  ORG $0100
  ld de,MESSAGE  ; dollar-ended text
  ld c,9         ; BDOS string output
  call 5         ; real TEC-OS service
  jp 0           ; return by warm boot
MESSAGE:  DB    "BZ2 NATIVE",13,10,"$"
