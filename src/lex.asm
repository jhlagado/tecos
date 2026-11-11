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
  cp '0'         ; below the digits?
  jr nc,LXHIGH

; Of the bytes below the digits only
; the operators * + - and / are
; keywords. A bracket or a comma is
; copied without a search.

  cp '*'         ; below the four?
  jr c,LXCOPY
  cp ','         ; between them
  jr z,LXCOPY
  cp '.'         ; and again
  jr z,LXCOPY
  jr LXLOOK

; Digits, colon and semicolon begin no
; keyword.

LXHIGH:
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

; KEYWORDS is 26 words, the address of
; the list of spellings for each first
; letter, and KWOTHER is the list for
; those that start with anything else.
; A list's entry is a token, then its
; spelling with bit 7 set on the last
; byte, and a zero ends the list. A
; letter's list leaves the letter out.
; Entries are in token order, so the
; first that matches is the one a
; single list would give.

; Match a keyword at HL, folding the
; source's case. On a match, return
; carry clear and the token in A and
; KTOKEN, with HL past the spelling.
; Otherwise return carry set with HL
; unchanged. BC and DE change.

KWORD:
  push hl        ; to restore on a miss
  ld a,(hl)
  call UPPER
  ld de,KWOTHER  ; not a letter
  sub 'A'
  cp 26          ; a letter?
  jr nc,KWNEXT
  add a,a        ; two bytes a list
  ld e,a
  ld d,0
  ld hl,KEYWORDS
  add hl,de
  ld e,(hl)      ; DE = its list
  inc hl
  ld d,(hl)
  pop hl         ; the source again
  push hl
  inc hl         ; past the letter

KWNEXT:
  ld a,(de)
  or a           ; the list's end?
  jr z,KWNONE
  ld b,a         ; this entry's token
  inc de         ; its spelling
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
  pop hl         ; try the same source

KWSKIP:
  ld a,(de)      ; skip the rest of
  inc de         ; this spelling
  rla            ; its last byte?
  jr nc,KWSKIP
  jr KWNEXT      ; the next entry

KWNONE:
  pop hl         ; nothing consumed
  scf
  ret
KTOKEN:   DB    0
