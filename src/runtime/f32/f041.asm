; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Convert f32 DEHL to signed32 DEHL.
; Truncates towardzero, not BASIC floor.
; AF/BC change; TRAP_NAR on range
; failure does not return. No scratch.

F2I:
  ld c,d         ; Keep the operand's
                 ; sign byte in C.
  call FP_MAG    ; Truncate the
                 ; magnitude to a u32 in
                 ; DEHL.
  jr c,L4100     ; A magnitude of 2^32
                 ; or more does not fit.
  bit 7,c        ; Test the operand's
                 ; sign bit.
  jr z,L4101     ; A positive operand
                 ; takes the positive
                 ; check.
  call NEG32     ; Negate the magnitude
                 ; to give the result.
  bit 7,d        ; Test the sign of the
                 ; negated result.
  ret nz         ; A negative result is
                 ; in range and is
                 ; returned.
  ld a,d         ; Start merging the
                 ; result's bytes in A.
  or e           ; Merge the second byte
                 ; into A.
  or h           ; Merge the third byte
                 ; into A.
  or l           ; Merge the low byte
                 ; into A.
  ret z          ; A zero result is in
                 ; range and is
                 ; returned.
  jr L4100       ; A nonnegative nonzero
                 ; result means the
                 ; magnitude passed
                 ; 2^31.

L4101:
  bit 7,d        ; Test bit 31 of the
                 ; positive result.
  ret z          ; A result below 2^31
                 ; is in range and is
                 ; returned.

L4100:
  jp TRAP_NAR    ; Report the narrowing
                 ; trap at the caller's
                 ; site.
