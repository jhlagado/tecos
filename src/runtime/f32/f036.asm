; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Private24-byte numerical work area.
; Owned exclusively by a core operation;
; no callback or interrupt reentry.
; Public Baza ABI adapters are separate.

FP_VAR:
  ds 24          ; The floating-point
                 ; helpers' 24-byte
                 ; scratch area.
