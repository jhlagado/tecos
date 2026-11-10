; Console probe for the native harness.
; tools/probe-tec-os.mjs assembles this
; twice with TAS under TEC-OS, checks
; the two builds agree, then deletes the
; source and TAS.COM and runs NPROBE.
; It passes when the console shows the
; MESSAGE text and the BDOS trace holds
; a call to service 9. The text itself
; is matched, so it must not change.

  ORG $0100
  ld de,MESSAGE  ; dollar-ended text
  ld c,9         ; BDOS string output
  call 5         ; the real TEC-OS BDOS
  jp 0           ; warm boot to the CCP
MESSAGE:  DB    "BZ2 NATIVE",13,10,"$"
