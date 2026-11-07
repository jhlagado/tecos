; Adapted from jhlagado/vea, GPLv3.
; Pin1ad187c; see docs/f32-source.md.
; Private core; no public Baza ABI.

; Compare unsigned32 DEHL and DE'HL'.
; Return CF for less, Z for equality.
; Main AF/BC/DE/HL change; alternates
; preserved. Uses four CPU stack bytes.

CMP32U:
  exx            ; Switch to the right
                 ; operand in the
                 ; alternate set.
  push hl        ; Save the right
                 ; operand's low word.
  push de        ; Save the right
                 ; operand's high word.
  exx            ; Switch back to the
                 ; left operand.
  pop bc         ; BC holds the right
                 ; operand's high word.
  ex de,hl       ; HL holds the left
                 ; high word and DE the
                 ; left low word.
  or a           ; Clear carry for a
                 ; plain subtraction.
  sbc hl,bc      ; Compare the high
                 ; words, setting carry
                 ; and zero.
  pop bc         ; BC holds the right
                 ; low word, and the
                 ; flags stay intact.
  ret nz         ; Return on unequal
                 ; high words, carry
                 ; giving the order.
  ex de,hl       ; HL holds the left low
                 ; word.
  sbc hl,bc      ; Compare the low
                 ; words, carry being
                 ; clear after equal
                 ; highs.
  ret            ; Return with carry and
                 ; zero describing the
                 ; full comparison.
