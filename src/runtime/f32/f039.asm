; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Pack M/sign/exponent from iy=FP_VAR.
; Input exponent must be -32000..32000.
; Return rounded DEHL; CF on overflow.
; AF/B change; rounding carry may update
; exponent scratch at offsets13..14.
; Ties-even; subnormal precision then
; flush, retaining smallestnormal carry.
; Zero may be signed; adapter canonical.

FP_PACK:
  ld l,(iy+0)    ; Load the low byte of
                 ; M into L.
  ld h,(iy+1)    ; Load the second byte
                 ; of M into H.
  ld e,(iy+2)    ; Load the third byte
                 ; of M into E.
  ld d,(iy+3)    ; Load the top byte of
                 ; M into D.
  ld a,d         ; Copy the top byte of
                 ; M into A.
  or e           ; Merge the third byte
                 ; of M into A.
  or h           ; Merge the second byte
                 ; of M into A.
  or l           ; Merge the low byte of
                 ; M into A.
  jr z,L3900     ; A zero M gives a
                 ; signed zero.
  ld b,0         ; Start the count of
                 ; left shifts at zero.
  bit 7,d        ; Test whether bit 31
                 ; of M is already set.
  jr nz,L3901    ; A set bit 31 needs no
                 ; left shift.

L3902:
  inc b          ; Count one more left
                 ; shift.
  add hl,hl      ; Shift the low half of
                 ; M left one bit.
  rl e           ; Carry the shifted bit
                 ; into the third byte.
  rl d           ; Carry the shifted bit
                 ; into the top byte.
  jp p,L3902     ; Repeat until the
                 ; leading bit reaches
                 ; bit 31.

L3901:
  bit 7,l        ; Test the half bit
                 ; below the 24 kept
                 ; bits.
  jr z,L3903     ; A clear half bit
                 ; keeps the mantissa as
                 ; it is.
  ld a,l         ; Copy the round byte
                 ; into A.
  and $7F        ; Keep the sticky bits
                 ; below the half bit.
  jr nz,L3904    ; Any sticky bit means
                 ; the value is above
                 ; half.
  bit 0,h        ; Test the lowest kept
                 ; bit for a tie.
  jr z,L3903     ; A tie with an even
                 ; mantissa rounds down.

L3904:
  inc h          ; Add one to the low
                 ; byte of the kept
                 ; bits.
  jr nz,L3903    ; No carry out of the
                 ; low byte ends the
                 ; increment.
  inc e          ; Carry one into the
                 ; middle byte of the
                 ; kept bits.
  jr nz,L3903    ; No carry out of the
                 ; middle byte ends the
                 ; increment.
  inc d          ; Carry one into the
                 ; top byte of the kept
                 ; bits.
  jr nz,L3903    ; No carry out of the
                 ; top byte ends the
                 ; increment.
  ld d,$80       ; The carry out leaves
                 ; a mantissa of one at
                 ; the hidden bit.
  inc (iy+13)    ; Raise the low byte of
                 ; the exponent for the
                 ; carry out.
  jr nz,L3903    ; No wrap of the low
                 ; exponent byte ends
                 ; the raise.
  inc (iy+14)    ; Carry the raise into
                 ; the high byte of the
                 ; exponent.

L3903:
  ld a,(iy+13)   ; Load the low byte of
                 ; the exponent into A.
  ld l,(iy+14)   ; Load the high byte of
                 ; the exponent into L.
  sub b          ; Subtract the left
                 ; shift count from the
                 ; low byte.
  jr nc,L3905    ; No borrow leaves the
                 ; high byte as it is.
  dec l          ; Take the borrow from
                 ; the high byte.

L3905:
  add a,1        ; Add one because the
                 ; leading bit sits at
                 ; bit 31, not 30.
  jr nc,L3906    ; No carry leaves the
                 ; high byte as it is.
  inc l          ; Carry into the high
                 ; byte of the exponent.

L3906:
  ld b,a         ; Keep the low byte of
                 ; the final exponent in
                 ; B.
  ld a,l         ; Copy the high byte of
                 ; the final exponent
                 ; into A.
  or a           ; Set the flags from
                 ; the high byte of the
                 ; exponent.
  jp m,L3900     ; A negative exponent
                 ; flushes to a signed
                 ; zero.
  jr nz,L3907    ; An exponent of 256 or
                 ; more overflows.
  ld a,b         ; Recover the low byte
                 ; of the final
                 ; exponent.
  cp 255         ; Compare the exponent
                 ; with 255.
  jr z,L3907     ; An exponent of 255
                 ; overflows.
  or a           ; Test whether the
                 ; exponent is zero.
  jr nz,L3908    ; An exponent from 1 to
                 ; 254 packs as a
                 ; normal.
  ld a,d         ; Copy the top kept
                 ; byte into A.
  and e          ; Merge the middle kept
                 ; byte into A.
  and h          ; Merge the low kept
                 ; byte into A.
  inc a          ; A becomes zero only
                 ; when all 24 kept bits
                 ; are set.
  jr nz,L3900    ; An exponent of zero
                 ; otherwise flushes to
                 ; a signed zero.
  ld d,a         ; Clear the top byte of
                 ; the smallest normal's
                 ; mantissa.
  ld e,a         ; Clear the middle byte
                 ; of the smallest
                 ; normal's mantissa.
  ld h,a         ; Clear the low byte of
                 ; the smallest normal's
                 ; mantissa.
  inc a          ; The smallest normal
                 ; has an exponent of
                 ; one.

L3908:
  sla d          ; Drop the hidden bit
                 ; from the top kept
                 ; byte.
  srl a          ; Halve the exponent
                 ; and move its low bit
                 ; into CF.
  rr d           ; Put the exponent's
                 ; low bit above the top
                 ; seven fraction bits.
  or (iy+12)     ; Merge the sign into
                 ; the top byte and
                 ; clear CF.
  ld l,h         ; Move the low fraction
                 ; byte into L.
  ld h,e         ; Move the middle
                 ; fraction byte into H.
  ld e,d         ; Move the exponent bit
                 ; and top fraction bits
                 ; into E.
  ld d,a         ; Move the sign and
                 ; high exponent bits
                 ; into D.
  ret            ; Return the packed
                 ; value with CF clear.

L3907:
  scf            ; Set CF to report an
                 ; exponent of 255 or
                 ; more.
  ret            ; Return the overflow
                 ; to the caller.

L3900:
  xor a          ; Clear A for the zero
                 ; result.
  ld e,a         ; Clear the second byte
                 ; of the result.
  ld h,a         ; Clear the third byte
                 ; of the result.
  ld l,a         ; Clear the low byte of
                 ; the result.
  or (iy+12)     ; Take the sign byte
                 ; and clear CF.
  ld d,a         ; Put the sign alone in
                 ; the top byte of the
                 ; result.
  ret            ; Return the signed
                 ; zero with CF clear.
