; The restart vectors, included by
; tc.asm. A program has RST 1 to RST 5
; from the warm boot that starts it to
; the one that ends it, and the start
; copies these 38 bytes to 0008h. Every
; return to Commander is a new start.
; An RST takes one byte where a call
; takes three. The slots are 8 bytes,
; and what is left of one holds code
; that is called here, in the image,
; or runs on into the next slot's.

VecTab:

; Z on the LCD, NZ on a terminal.

  ld a,(Term)
  or a
  ret

; Z when record BC is the last, (Recs).
; Keeps A.

last:
  ld hl,(Recs)

; HL less BC. Keeps A.

  or a
  sbc hl,bc
  ret

; HL less the gap's end, left in DE.

subTail:
  ld de,(Tail)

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

VECLEN    EQU   $-VecTab
