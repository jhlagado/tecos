; Both shells use this lookup, of the
; piece at PIECE in upper case. SHTAB
; holds each keyword, its last byte
; with bit 7 set, and its handler,
; entered with HL after the word, and
; ends with a zero. Any other word goes to the
; ROM, which runs its own commands,
; programs and scripts.

BUILTIN:
  ld de,SHTAB

BI1:
  ld hl,(PIECE)  ; this piece's word

BI2:
  ld a,(de)      ; the keyword's byte
  and $7F        ; without its end mark
  cp (hl)
  jr nz,BI3      ; another word
  inc hl
  ld a,(de)
  inc de
  rla            ; carry: its last byte
  jr nc,BI2      ; more of the keyword
  ld a,(hl)
  cp SPACE+1     ; the word ends too?
  jr nc,BI4      ; no: a longer word
  ld a,(de)      ; the handler, low
  ld c,a
  inc de
  ld a,(de)      ; the handler, high
  ld b,a         ; BC = the handler
  push bc        ; run by the RET
  ret            ; HL after the word

BI3:
  ld a,(de)      ; past the keyword
  inc de
  rla            ; to its last byte
  jr nc,BI3

BI4:
  inc de         ; past its handler
  inc de         ; the next keyword
  ld a,(de)
  or a
  jr nz,BI1      ; the next keyword
  jr HAND        ; the table's end: ROM
