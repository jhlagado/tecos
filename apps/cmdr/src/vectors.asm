; The restart vectors, included by
; cmdr.asm. A program has RST 1 to RST 5
; from the warm boot that starts it to
; the one that ends it, and the start
; copies RST 1 and then RST 3 to RST 5
; from here. RST 2 is MON3's, and not a
; byte of 0010h to 0017h is written.
; Every return to Commander is a new
; start. An RST takes one byte where a
; call takes three. The slots are 8
; bytes, and what is left of one holds
; code that is called here, in the
; image.

VecTab:

; Z on the LCD, NZ on a terminal.

  ld a,(Term)
  or a
  ret

VECLEN    EQU   $-VecTab
Vec3Tab:

; HL less DE. Keeps A.

  or a
  sbc hl,de
  ret

; CY and A NBAD: the copy differs.

badCpy:
  ld a,NBAD
  scf
  ret

; IX's cursor, count and top.

  jp panLoad

; IX's rows on the screen are not its
; own: the next draw sends them all.

stale:
  ld (ix+PBND),$FF
  ret

; Eleven bytes from HL to DE. BC ends
; 0, the flags are kept.

  ld bc,11
  ldir
  ret

VEC3LEN   EQU   $-Vec3Tab

; Z when record BC is the last, (Recs).
; Keeps A.

last:
  ld hl,(Recs)
  or a
  sbc hl,bc
  ret

; HL less the gap's end, left in DE.

subTail:
  ld de,(Tail)
  rst subDE
  ret
