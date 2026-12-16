; Both shells use this lookup. SHTAB
; holds each keyword, zero-ended, and
; its handler, entered with HL after
; the word. Any other word goes to the
; ROM, which runs its own commands,
; programs and scripts. Only the first
; word is folded to match them: the ROM
; folds the rest of a piece it is
; handed, save ECHO's and PAUSE's text,
; and a handler folds what it reads.

BUILTIN:
  ld hl,(PIECE)
  call FOLDW     ; the word, upper case
  ld de,SHTAB

BI1:
  ld hl,(PIECE)  ; this piece's word

BI2:
  ld a,(de)      ; the keyword's byte
  or a
  jr z,BI4       ; the keyword's end
  cp (hl)
  jr nz,BI3      ; another word
  inc de         ; both match
  inc hl
  jr BI2

BI3:
  ld a,(de)      ; past the keyword
  inc de         ; the next byte
  or a
  jr nz,BI3
  inc de         ; past its handler
  inc de         ; the next keyword
  ld a,(de)
  or a
  jr nz,BI1      ; the next keyword
  jp HAND        ; the table's end: ROM

BI4:
  ld a,(hl)
  or a           ; zero: the word ends
  jr z,BI5       ; the word ends here
  cp SPACE+1
  jr nc,BI3      ; a longer word

BI5:
  inc de
  ld a,(de)      ; the handler, low
  ld c,a
  inc de
  ld a,(de)      ; the handler, high
  ld b,a         ; BC = the handler
  push bc        ; run by the RET
  ret            ; HL after the word

; Fold a..z to upper case from HL to
; the zero, or with FOLDW to the first
; blank. Changes AF, C and HL.

FOLD:
  ld c,1         ; stop at the zero
  jr FD0

FOLDW:
  ld c,SPACE+1   ; stop at a blank

FD0:
  ld a,(hl)
  cp c
  ret c          ; the end
  cp 'a'
  jr c,FD1       ; below 'a'
  cp 'z'+1
  jr nc,FD1      ; above 'z'
  and $DF        ; fold to upper case
  ld (hl),a

FD1:
  inc hl
  jr FD0
