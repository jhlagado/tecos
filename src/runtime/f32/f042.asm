; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Convert f32 DEHL to unsigned32 DEHL.
; Truncates towardzero, not BASIC floor.
; AF/B change; TRAP_NAR on negative or
; range failure does not return.
; No scratch; signedzero allowed here.

F2U:
  ld a,d         ; Copy the sign and
                 ; high exponent byte
                 ; into A.
  add a,a        ; Move the sign into CF
                 ; and drop it from A.
  jr nc,L4200    ; A positive value goes
                 ; straight to
                 ; conversion.
  or e           ; Merge the exponent
                 ; low bit and mantissa
                 ; top into A.
  or h           ; Merge the middle
                 ; mantissa byte into A.
  or l           ; Merge the low
                 ; mantissa byte into A;
                 ; A is zero only for
                 ; -0.

; Any negative value other than -0 traps
; narrowing.

  jp nz,TRAP_NAR

L4200:
  call FP_MAG    ; Truncate the
                 ; magnitude into DEHL,
                 ; setting CF at 2^32 or
                 ; more.
  ret nc         ; Return the u32 in
                 ; DEHL when it fits.
  jp TRAP_NAR    ; A magnitude of 2^32
                 ; or more traps
                 ; narrowing.
