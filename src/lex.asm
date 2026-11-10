; Crunching a line's keywords into the
; reference's token bytes, in place, as
; its interpreter does when a line is
; entered. The statement compilers then
; read tokens, not spellings. The
; source reader has already refused any
; byte that is not ASCII, so every byte
; from 80h up is a token. A string
; literal, the rest of a line after REM
; and DATA's items keep their bytes.

; Crunch the zero-ended line body at HL,
; at most 255 bytes. Each keyword
; becomes its token and ? becomes
; PRINT's. The result is never longer,
; so it is written over the source
; behind the reading cursor. Elsewhere
; than in quotes, REM and DATA, letters
; fold to upper case. Spaces and tabs
; stay for the statement compilers.
; Returns HL at the start. AF, BC and
; DE change, and KTOKEN.

CRUNCH:
  push hl        ; the start, returned
  ld d,h         ; DE writes, HL reads
  ld e,l
  ld c,0         ; bit 0: in DATA

LXMAIN:
  ld a,(hl)
  or a           ; the line's end
  jr z,LXEND
  cp 34          ; a quote, even in DATA
  jr z,LXQUOTE
  bit 0,c        ; in DATA's items?
  jr nz,LXDATA
  cp 32          ; a space stays
  jr z,LXCOPY
  cp 9           ; and so does a tab
  jr z,LXCOPY
  cp '?'         ; short for PRINT
  jr z,LXQUERY
  call UPPER
  cp '0'         ; an operator?
  jr c,LXLOOK

; Digits, colon and semicolon begin no
; keyword.

  cp 60          ; below <
  jr c,LXCOPY

LXLOOK:
  push bc        ; the DATA flag
  push de        ; the writing cursor
  call KWORD
  pop de
  pop bc
  jr c,LXOTHER   ; not a keyword

; DATA keeps its items' bytes up to the
; next colon.

  cp $83         ; DATA?
  jr nz,LXNOTDAT
  ld c,1         ; its items follow

LXNOTDAT:
  cp $8F         ; REM: the rest stays
  jr z,LXREM
  jr LXPUT       ; HL is past the word

LXOTHER:
  ld a,(hl)      ; KWORD lost the byte
  call UPPER     ; part of a name

LXCOPY:
  inc hl         ; one byte as it is

LXPUT:
  ld (de),a
  inc de
  jr LXMAIN

LXQUERY:
  inc hl         ; past the ?
  ld a,$99       ; the PRINT token
  jr LXPUT

LXDATA:
  cp ':'         ; DATA ends at a colon
  jr nz,LXCOPY
  ld c,0         ; keywords again
  jr LXCOPY

; Copy a string literal and its quotes.
; One left open ends with the line.

LXQUOTE:
  ld (de),a      ; the opening quote
  inc de
  inc hl

LXQLOOP:
  ld a,(hl)
  or a           ; open to the end
  jr z,LXEND
  ld (de),a
  inc de
  inc hl
  cp 34          ; the closing quote?
  jr nz,LXQLOOP
  jr LXMAIN

LXREM:
  ld (de),a      ; the REM token
  inc de

LXRAW:
  ld a,(hl)
  or a           ; the line's end
  jr z,LXEND
  ld (de),a      ; REM's text unchanged
  inc de
  inc hl
  jr LXRAW

LXEND:
  xor a          ; the new end
  ld (de),a
  pop hl         ; the start
  ret

; Match a keyword at HL, folding the
; source's case. KEYWORDS holds the
; spellings in token order, the last
; byte of each with bit 7 set, and ends
; with a zero. Tokens count from 80h,
; but D0h is skipped, since the parser
; uses it for negation. On a match,
; return carry clear and the token in A
; and KTOKEN, with HL past the spelling.
; Otherwise return carry set with HL
; unchanged. A line's zero matches no
; spelling byte. BC and DE change.

KWORD:
  push hl        ; to restore on a miss
  ld de,KEYWORDS
  ld b,$80       ; the first token

KWNEXT:
  ld a,(de)
  or a           ; the table's end
  jr z,KWNONE
  push hl        ; this try's start

KWCHAR:
  ld a,(hl)
  call UPPER     ; the source's byte,
  ld c,a         ; folded
  ld a,(de)
  and $7F        ; less the end mark
  cp c           ; the same?
  jr nz,KWFAIL
  inc hl
  ld a,(de)
  inc de
  rla            ; the last byte?
  jr nc,KWCHAR
  pop af         ; drop this try's start
  pop af         ; and the original
  ld a,b         ; the token
  ld (KTOKEN),a
  or a           ; matched: carry clear
  ret

KWFAIL:
  ld a,(de)      ; skip the rest of
  inc de         ; this spelling
  rla            ; its last byte?
  jr nc,KWFAIL
  pop hl         ; try the same source
  inc b          ; with the next token
  ld a,b
  cp $D0         ; the negation byte?
  jr nz,KWNEXT
  inc b          ; is no keyword
  jr KWNEXT

KWNONE:
  pop hl         ; nothing consumed
  scf
  ret
KTOKEN:   DB    0
