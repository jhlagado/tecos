; Sizes kept for the arena layout, and
; the shared address helper.

; Comments held for one line, a slot
; size in the arena's layout.

NCMT      EQU   4

;@ROUTINE IN A,HL OUT HL PRESERVES BC,DE
; Add A to HL.
;
; Add.

addA:
  add a,l        ; Low.
  ld l,a         ; Kept.
  ret nc         ; No carry.
  inc h          ; Carry.
  ret            ; Return.
