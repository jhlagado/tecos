; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Shift right mantissa N by A places.
; Requires iy=FP_VAR; gathers stickybit.
; AF/B change; writes FP_VAR+4..7.
; Counts at least32 retain sticky only.

FP_SHR:
  or a           ; Test whether the
                 ; shift count is zero.
  ret z          ; Return with N
                 ; unchanged for a shift
                 ; of zero.
  cp 32          ; Compare the shift
                 ; count with 32.
  jr c,L3800     ; Keep a shift count
                 ; below 32 as it is.
  ld a,32        ; Cap the shift count
                 ; at 32, which leaves
                 ; only the sticky bit.

L3800:
  ld b,a         ; Hold the shift count
                 ; in B.

L3801:
  srl (iy+7)     ; Shift the top byte of
                 ; N right by one bit.
  rr (iy+6)      ; Rotate the carry into
                 ; the third byte of N.
  rr (iy+5)      ; Rotate the carry into
                 ; the second byte of N.
  rr (iy+4)      ; Rotate the carry into
                 ; the low byte of N.
  jr nc,L3802    ; Skip the sticky
                 ; update when a zero
                 ; bit was shifted out.
  set 0,(iy+4)   ; OR the shifted-out
                 ; one bit into the
                 ; sticky bit 0 of N.

L3802:
  djnz L3801     ; Repeat until every
                 ; place has been
                 ; shifted.
  ret            ; Return with N shifted
                 ; right.
