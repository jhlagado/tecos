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
  jp z,LXEND
  cp 34          ; a quote, even in DATA
  jp z,LXQUOTE
  bit 0,c        ; in DATA's items?
  jr nz,LXDATA
  cp 32          ; a space stays
  jr z,LXCOPY
  cp 9           ; and so does a tab
  jr z,LXCOPY
  cp '?'         ; short for PRINT
  jr z,LXQUERY
  cp '&'         ; a hex constant?
  jr z,LXHEX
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
  jp z,LXREM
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

; &H and up to four hex digits become
; the same number in decimal, as a
; signed word: &HFFFF is -1, as in
; Microsoft BASIC, so the bit operators
; take it. The digits are never longer
; than the constant, so they are
; written over it. A negative value is
; marked with D0h, which no keyword
; gives, and not the minus token: the
; constant stays one value, so &HFFFF^2
; is (-1)^2. An & without H is copied.

LXHEX:
  inc hl
  ld a,(hl)
  call UPPER
  cp 'H'         ; the H of &H?
  jr z,LXHVAL
  dec hl         ; no: the & alone
  ld a,'&'
  jr LXCOPY

LXHVAL:
  inc hl         ; the first digit
  push bc        ; the DATA flag
  push de        ; the writing cursor
  ld de,0        ; the value so far

LXHDIG:
  ld a,(hl)
  call UPPER
  sub '0'        ; below the digits?
  jr c,LXHDONE
  cp 10          ; 0 to 9?
  jr c,LXHADD
  sub 7          ; A follows 9
  cp 10          ; between 9 and A?
  jr c,LXHDONE
  cp 16          ; past F?
  jr nc,LXHDONE

LXHADD:
  ex de,hl       ; HL = the value
  add hl,hl
  add hl,hl
  add hl,hl
  add hl,hl      ; up four bits
  or l
  ld l,a         ; and the digit in
  ex de,hl
  inc hl         ; past the digit
  jr LXHDIG

LXHDONE:
  ex (sp),hl     ; HL writes from here
  bit 7,d        ; negative as a word?
  jr z,LXHPOS
  ld (hl),$D0    ; the negative mark
  inc hl
  xor a
  sub e          ; DE = its size
  ld e,a
  sbc a,a
  sub d
  ld d,a

LXHPOS:
  ex de,hl       ; HL = value, DE writes
  xor a
  ld (KTOKEN),a  ; no digit written yet
  ld bc,$D8F0    ; -10000
  call LXHPLACE  ; ten thousands
  ld bc,$FC18    ; -1000
  call LXHPLACE  ; thousands
  ld bc,$FF9C    ; -100
  call LXHPLACE  ; hundreds
  ld bc,$FFF6    ; -10
  call LXHPLACE  ; tens
  ld a,l
  add a,'0'      ; units always
  ld (de),a
  inc de
  pop hl         ; the source
  pop bc         ; the DATA flag
  jp LXMAIN

; Write one decimal digit of HL at DE,
; for the place whose negated value is
; BC, and leave the rest in HL. A zero
; before any other digit is skipped.
; KTOKEN is nonzero once a digit is
; written. AF and C change.

LXHPLACE:
  ld a,'0'-1     ; counts the place

LXHSUB:
  inc a
  add hl,bc      ; one less of it
  jr c,LXHSUB    ; until it goes under
  sbc hl,bc      ; put the last back
  cp '0'         ; a zero digit?
  jr nz,LXHPUT
  ld c,a
  ld a,(KTOKEN)
  or a           ; a leading zero?
  ld a,c
  ret z          ; skipped

LXHPUT:
  ld (de),a      ; the digit
  inc de
  ld (KTOKEN),a  ; digits have begun
  ret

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
  jp LXMAIN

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
