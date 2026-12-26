; One line of source to a record. HL is
; the text, zero-ended and changed in
; place, and DE the line's address. The
; record is AsLen bytes at AsBytes with
; AsKind 0 code, 1 DB, 2 DW or 5 text.
; AsDefK is 0 none, 1 label or 2 equate,
; with AsDefN, AsDefV and AsDefS (1 if
; negative). AsRefN counts the
; references at AsRefs. Carry and A an
; error: 1 not understood, 2 out of
; range, 3 more than 15 names.

; Offset, field, 1 if fixed, then a name
; or the fixed address.

REFSZ     EQU   11
REFMAX    EQU   15

; A value. 1 if negative, 1 if too big,
; the number, the name.

VALSZ     EQU   13

strSkip:
  bit 7,(hl)
  inc hl
  jr z,strSkip
  ret
