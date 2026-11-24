; BAZ's line store: a source line
; becomes a program line of tokens. A
; line is a word, its length in bytes
; with this header, a word, its number,
; then its tokens. Keywords and
; operators are the compiler's tokens,
; 80h and up. Bytes below 20h mark the
; rest:

;   01h to 07h and a slot: a name, by
;     kind: f32, integer, string, the
;     three arrays in that order, FN
;   08h and a word: a whole number up to
;     32767
;   0Ah, a length and bytes: a string
;   0Bh, a length and bytes: DATA's
;     items as written
;   0Ch, a length and bytes: any other
;     number as written, read when run

; Spaces go, and so does a REM and the
; rest of its line.

BZVAR     EQU   $01
BZINT     EQU   $08
BZSTR     EQU   $0A
BZDATA    EQU   $0B
BZNUM     EQU   $0C

; Set up the name tables below the
; stack: 768 bytes of stack under the
; ceiling, then a 256-byte hash page of
; slot numbers, page aligned, then four
; bytes a name for up to 255 names. Main
; registers change.

BZTINIT:
  ld hl,(6)      ; the ceiling
  ld de,768      ; the stack's share
  or a           ; clear borrow
  sbc hl,de      ; stack below
  ld l,0         ; down to a page
  dec h          ; the hash page
  ld a,h         ; the page
  ld (HASHPG),a  ; kept
  ld b,0         ; 256 bytes

BZTCLR:
  ld (hl),0      ; no slot yet
  inc hl         ; next entry
  djnz BZTCLR    ; all 256
  dec h          ; back to the page
  ld de,1020     ; 255 names below it
  or a           ; clear borrow
  sbc hl,de      ; names below
  ld (NAMEBASE),hl
  ld (MEMTOP),hl
  xor a          ; no names yet
  ld (NSLOTS),a
  ret            ; done

; Store the zero-ended line at HL. Its
; number must be above the last one's. A
; blank line is skipped. The body is
; crunched, then its tokens written at
; PEND, which moves past them. Main
; registers change.

BZLINE:
  call EDLINE    ; DE = the number
  jp c,NONUMBER  ; no number
  cp 2           ; only blanks?
  ret z          ; skip it
  push hl        ; the body
  ld hl,(LASTNO)
  ld a,(NLINES)
  ld b,a         ; count low
  ld a,(NLINES+1)
  or b           ; a line before it?
  jr z,BZFIRST   ; the first line
  or a           ; clear borrow
  sbc hl,de      ; last minus this
  jp nc,ORDER    ; this is not above

BZFIRST:
  ld (LASTNO),de
  ld hl,(PEND)   ; the next line
  ld bc,516      ; the worst line, and
  add hl,bc      ; its header
  ld bc,(MEMTOP)
  or a           ; clear borrow
  sbc hl,bc      ; still below?
  jp nc,NOMEM    ; no room
  ld hl,(PEND)   ; the line again
  inc hl         ; past the length
  inc hl         ; past the length
  ld (hl),e      ; the line number
  inc hl         ; the number
  ld (hl),d
  inc hl         ; the first token
  ex de,hl       ; DE writes tokens
  pop hl         ; the body
  push de        ; the writer
  call CRUNCH    ; HL = the body again
  pop de         ; the writer

; Walk the crunched body, writing each
; token at DE.

CVLOOP:
  ld a,(hl)      ; the next byte
  or a           ; the line's end
  jr z,CVEND     ; the end
  cp 32          ; spaces go
  jr z,CVSKIP    ; a space goes
  cp 9           ; and tabs
  jr z,CVSKIP    ; a tab goes
  cp 34          ; a string
  jp z,CVSTR     ; a string
  cp $8F         ; REM
  jr z,CVEND     ; REM: done
  cp $83         ; DATA
  jp z,CVDATA    ; DATA
  cp $A5         ; FN
  jp z,CVFN      ; FN
  cp '.'         ; a number with no
  jp z,CVNUM     ; whole part
  cp '0'         ; below digits
  jr c,CVCOPY    ; copy it
  cp '9'+1       ; a digit
  jp c,CVNUM     ; a number
  cp 'A'         ; below letters
  jr c,CVCOPY    ; copy it
  cp 'Z'+1       ; a letter: a name
  jp c,CVNAME    ; a name

; Any other byte, a token or an
; operator, is copied.

CVCOPY:
  ld (de),a      ; the byte
  inc de         ; written

CVSKIP:
  inc hl         ; the next
  jr CVLOOP      ; and on

; The line is done: put its length in
; its header and move PEND past it.

CVEND:
  ld hl,(PEND)   ; its start
  ex de,hl       ; HL = the end
  push hl        ; the end
  or a           ; clear borrow
  sbc hl,de      ; the length
  ex de,hl       ; DE = it, HL = PEND
  ld (hl),e      ; the length
  inc hl
  ld (hl),d      ; high byte
  pop hl         ; the end
  ld (PEND),hl   ; the next line's
  ld hl,(NLINES)
  inc hl         ; one more line
  ld (NLINES),hl
  ret            ; done

; A string: 0Ah, its length and its
; bytes, without the quotes. One with no
; closing quote ends at the line's end.

CVSTR:
  inc hl         ; past the quote
  ld a,BZSTR     ; the marker
  ld (de),a
  inc de         ; written
  push de        ; its length's place
  inc de         ; past the length
  ld c,0         ; the length so far

CVSLOOP:
  ld a,(hl)      ; a byte
  or a           ; the line's end
  jr z,CVSDONE   ; end: unclosed
  inc hl         ; past it
  cp 34          ; the closing quote
  jr z,CVSDONE   ; closed
  ld (de),a      ; a string byte
  inc de         ; written
  inc c          ; one more byte
  jr CVSLOOP     ; the next

CVSDONE:
  ex (sp),hl     ; HL = the place
  ld (hl),c      ; the length
  pop hl         ; the source again
  jr CVLOOP      ; the next token

; DATA: its token, then 0Bh, a length
; and its items as written, up to a
; colon outside quotes or the line's
; end. READ takes the items apart.

CVDATA:
  ld (de),a      ; the DATA token
  inc de         ; written
  inc hl         ; past DATA
  ld a,BZDATA    ; the marker
  ld (de),a
  inc de         ; written
  push de        ; its length's place
  inc de         ; past the length
  ld bc,0        ; C length, B quotes

CVDLOOP:
  ld a,(hl)      ; a byte
  or a           ; the line's end
  jr z,CVDDONE   ; the line ends
  cp 34          ; a quote flips
  jr nz,CVDCOLON
  ld a,b         ; the quote flag
  xor 1          ; turned
  ld b,a         ; kept
  ld a,34        ; the quote
  jr CVDKEEP     ; keep it

CVDCOLON:
  cp ':'         ; a colon outside
  jr nz,CVDKEEP  ; quotes ends DATA
  bit 0,b        ; in quotes?
  jr z,CVDDONE   ; no: DATA ends

CVDKEEP:
  ld (de),a      ; an item byte
  inc de         ; written
  inc hl         ; the next
  inc c          ; one more byte
  jr CVDLOOP     ; and on

CVDDONE:
  ex (sp),hl     ; HL = the place
  ld (hl),c      ; the length
  pop hl         ; the source again
  jp CVLOOP      ; the next token

; FN and its name: the token, then the
; name as kind 6.

CVFN:
  ld (de),a      ; the FN token
  inc de         ; written
  inc hl         ; past FN
  ld (CVOUT),de  ; the writer
  call NAMEKEY   ; E, D its key
  jp c,CVBAD     ; no name
  ld c,6         ; a function
  jr CVSLOT      ; its slot

; A name: its kind, from NAMEKEY, is an
; array's when a ( follows.

CVNAME:
  ld (CVOUT),de  ; NAMEKEY uses DE
  call NAMEKEY   ; E, D its key, A kind
  ld c,a         ; the kind
  ld a,(hl)      ; the next byte
  cp '('         ; an array?
  jr nz,CVSLOT   ; a scalar
  inc c          ; kinds 3 to 5
  inc c          ; an array
  inc c          ; kind plus 3

; Write the marker for kind C and the
; name's slot.

CVSLOT:
  push hl        ; the source
  ld a,c         ; the kind
  ld (FKIND),a   ; kept
  call BZTFIND   ; A = its slot
  ld b,a         ; the slot
  ld a,(FKIND)   ; the kind
  inc a          ; the marker, 1 to 7
  ld de,(CVOUT)  ; the writer
  ld (de),a
  inc de         ; written
  ld a,b         ; the slot
  ld (de),a      ; the slot
  inc de         ; written
  pop hl         ; the source
  jp CVLOOP      ; the next token

; A number. A whole one up to 32767
; becomes 08h and a word. Any other, one
; with a point or an exponent or a
; larger one, is kept as written after
; 0Ch and a length. Spaces among the
; digits are skipped, as BASIC does.

CVNUM:
  push de        ; the writing cursor
  push hl        ; the number's start
  ld de,0        ; the value so far

CVNLOOP:
  ld a,(hl)      ; a byte
  cp 32          ; a space among them
  jr z,CVNSP     ; a space
  sub '0'        ; a digit?
  cp 10          ; not a digit: the end
  jr nc,CVNEND   ; no: the end
  push hl        ; the source
  ld h,d         ; DE to HL
  ld l,e         ; the value so far
  add hl,hl      ; times two
  jr c,CVNBIG    ; too big
  add hl,hl      ; times four
  jr c,CVNBIG    ; too big
  add hl,de      ; times five
  jr c,CVNBIG    ; too big
  add hl,hl      ; times ten
  jr c,CVNBIG    ; too big
  ld e,a         ; the digit
  ld d,0         ; plus the digit
  add hl,de      ; added
  jr c,CVNBIG    ; too big
  ex de,hl       ; DE = the value
  pop hl         ; the source

CVNSP:
  inc hl         ; the next
  jr CVNLOOP     ; and on

; Past 65535: keep it as written.

CVNBIG:
  pop hl         ; the source
  jr CVNTEXT     ; as text

; The digits end. A point or an E, or a
; value past 32767, keeps the text.

CVNEND:
  ld a,(hl)      ; after the digits
  cp '.'         ; a point?
  jr z,CVNTEXT   ; text
  cp 'E'         ; an exponent?
  jr z,CVNTEXT   ; text
  bit 7,d        ; past 32767?
  jr nz,CVNTEXT  ; past 32767
  pop bc         ; drop the start
  ex (sp),hl     ; HL = the cursor
  ld (hl),BZINT  ; the marker
  inc hl         ; the low byte
  ld (hl),e      ; the value
  inc hl         ; the high byte
  ld (hl),d      ; written
  inc hl         ; past it
  ex de,hl       ; DE writes on
  pop hl         ; the source
  jp CVLOOP      ; the next token

; Keep the number as written: digits,
; spaces and points, then an E with an
; optional sign and its digits.

CVNTEXT:
  pop hl         ; the number's start
  pop de         ; the writing cursor
  ld a,BZNUM     ; the marker
  ld (de),a      ; written
  inc de         ; past it
  push de        ; its length's place
  inc de         ; past the length
  ld c,0         ; the length so far

CVTLOOP:
  ld a,(hl)      ; a byte
  cp '.'         ; a point
  jr z,CVTKEEP   ; kept
  cp 32          ; a space
  jr z,CVTKEEP   ; kept
  cp '0'         ; below digits
  jr c,CVTEXP    ; maybe E
  cp '9'+1       ; a digit
  jr c,CVTKEEP   ; kept

; An E, then a sign as a token or not,
; then the exponent's digits.

CVTEXP:
  cp 'E'         ; an exponent?
  jr nz,CVTDONE  ; no: done
  ld (de),a      ; the E
  inc de         ; written
  inc hl         ; past it
  inc c          ; one more
  ld a,(hl)      ; its sign
  cp $AA         ; a + token
  jr z,CVTKEEP   ; kept
  cp $AB         ; a - token
  jr z,CVTKEEP   ; kept
  cp '+'         ; a plain +
  jr z,CVTKEEP   ; kept
  cp '-'         ; a plain -
  jr nz,CVTLOOP  ; else digits

CVTKEEP:
  ld (de),a      ; kept
  inc de         ; written
  inc hl         ; the next
  inc c          ; one more byte
  jr CVTLOOP     ; and on

CVTDONE:
  ex (sp),hl     ; HL = the place
  ld (hl),c      ; the length
  pop hl         ; the source again
  jp CVLOOP      ; the next token

; Find the slot of the name with key E,
; D and kind FKIND, adding it if new.
; The hash page holds slot plus one, or
; zero for an empty entry, probed in
; order from the name's hash. Returns
; the slot in A. BC, DE and HL change.

BZTFIND:
  ld a,d         ; the second
  add a,a        ; the second twice,
  add a,d        ; three times
  xor e          ; with the first
  ld b,a         ; kept
  ld a,(FKIND)   ; the kind
  rrca           ; kind times 32
  rrca           ; times 64
  rrca           ; times 32
  add a,b        ; the hash
  ld l,a         ; the hash
  ld a,(HASHPG)  ; the hash page
  ld h,a         ; HL = its entry

BZTPROBE:
  ld a,(hl)      ; its slot+1
  or a           ; an empty entry?
  jr z,BZTNEW    ; empty: new
  dec a          ; the slot there
  push hl        ; the entry
  call BZTNAME   ; HL = its entry
  ld a,(hl)      ; the first
  cp e           ; the same first?
  jr nz,BZTNEXT  ; not it
  inc hl         ; the second
  ld a,(hl)      ; the second
  cp d           ; the same second?
  jr nz,BZTNEXT  ; not it
  inc hl         ; the kind
  ld a,(FKIND)   ; the kind
  cp (hl)        ; the same kind?
  jr nz,BZTNEXT  ; not it
  pop hl         ; the entry
  ld a,(hl)      ; its slot+1
  dec a          ; found: its slot
  ret            ; found

BZTNEXT:
  pop hl         ; the entry
  inc l          ; the next entry,
  jr BZTPROBE    ; round the page

; A new name: the next slot, unless all
; 255 are taken.

BZTNEW:
  ld a,(NSLOTS)  ; slots used
  cp 255         ; full?
  jp z,NOMEM     ; none left
  inc a          ; slot plus one
  ld (hl),a      ; slot plus one
  ld (NSLOTS),a  ; one more used
  dec a          ; the slot
  push af        ; the slot
  call BZTNAME   ; HL = its entry
  ld (hl),e      ; the first
  inc hl         ; next
  ld (hl),d      ; the second
  inc hl         ; next
  ld a,(FKIND)   ; the kind
  ld (hl),a      ; stored
  pop af         ; the slot
  ret            ; done

; HL = the entry for slot A, four bytes
; each from NAMEBASE. BC changes.

BZTNAME:
  ld l,a         ; the slot
  ld h,0         ; as a word
  add hl,hl      ; times four
  add hl,hl      ; times four
  ld bc,(NAMEBASE)
  add hl,bc      ; its entry
  ret            ; done

; Load errors: print and end.

NONUMBER:
  ld de,MSGNUM   ; the message
  jp FAIL        ; print and end

ORDER:
  ld de,MSGORD   ; the message
  jp FAIL        ; print and end

NOMEM:
  ld de,MSGMEM   ; the message
  jp FAIL        ; print and end

CVBAD:
  ld de,MSGSYN   ; the message
  jp FAIL        ; print and end

MSGNUM:   DB    "Line number expected"
          DB    13,10,"$"
MSGORD:   DB    "Line numbers must"
          DB    " ascend"
          DB    13,10,"$"
MSGMEM:   DB    "Out of memory"
          DB    13,10,"$"
MSGSYN:   DB    "Syntax error",13,10,"$"
DEFTAB:   DS    26
LASTNO:   DW    0
CVOUT:    DW    0
FKIND:    DB    0
NSLOTS:   DB    0
HASHPG:   DB    0
NAMEBASE: DW    0
MEMTOP:   DW    0
