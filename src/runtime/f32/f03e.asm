; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Compare DEHL left with DE'HL' right.
; Return CF less, Z equal. Requires
; canonical finite normal/zero inputs.
; AF/BC/DE/HL/D' change. No scratch.
; Raw subnormals need adapter first.

FCMP:
  exx            ; Switch to the right
                 ; operand's registers.
  ld a,d         ; Copy the right
                 ; operand's high byte
                 ; into A.
  exx            ; Switch back to the
                 ; left operand's
                 ; registers.
  xor d          ; Set bit 7 of A when
                 ; the two signs differ.
  jp m,L3E00     ; Signs that differ are
                 ; settled by sign and
                 ; zero tests.
  bit 7,d        ; Test the shared sign
                 ; through the left
                 ; operand.
  jp z,CMP32U    ; Two non-negative
                 ; values order as
                 ; unsigned integers.
  call CMP32U    ; Compare two negative
                 ; values as unsigned
                 ; integers.
  ret z          ; Equal negatives
                 ; return ZF set and CF
                 ; clear.
  ccf            ; Negatives order in
                 ; reverse, so the
                 ; borrow is inverted.
  ret            ; Return with CF set
                 ; when the left operand
                 ; is smaller.

L3E00:
  ld a,d         ; Copy the left
                 ; operand's high byte
                 ; into A.
  add a,a        ; Drop the left
                 ; operand's sign bit.
  or e           ; Merge the left
                 ; operand's second
                 ; byte.
  or h           ; Merge the left
                 ; operand's third byte.
  or l           ; ZF is set when the
                 ; left magnitude is
                 ; zero.
  jr nz,L3E01    ; A nonzero left
                 ; operand is ordered by
                 ; its sign.
  exx            ; Switch to the right
                 ; operand's registers.
  ld a,d         ; Copy the right
                 ; operand's high byte
                 ; into A.
  add a,a        ; Drop the right
                 ; operand's sign bit.
  or e           ; Merge the right
                 ; operand's second
                 ; byte.
  or h           ; Merge the right
                 ; operand's third byte.
  or l           ; ZF is set when the
                 ; right magnitude is
                 ; zero.
  exx            ; Switch back to the
                 ; left operand's
                 ; registers.
  ret z          ; Two zeros are equal,
                 ; and OR has cleared
                 ; CF.

L3E01:
  ld a,d         ; Copy the left
                 ; operand's high byte
                 ; into A.
  rla            ; CF takes the left
                 ; sign, and ZF stays
                 ; clear.
  ret            ; Return with CF set
                 ; when the left operand
                 ; is negative.
