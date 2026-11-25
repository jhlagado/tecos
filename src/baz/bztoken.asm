; BAZ's tokenizer: a source line, where
; it lies in the read window, becomes a
; program line in one pass. A program
; line is a word, its length with this
; header, a word, its number, its tokens
; and a zero. Keywords and operators are
; the compiler's tokens, 80h and up, so
; BAZ and BAZA read a file alike. Bytes
; below 20h mark the rest:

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
;   FOR and GOSUB: their token, then
;     nine bytes for the executor

; Spaces go, and so does a REM and the
; rest of its line. A D0h before a
; number marks a negative &H constant,
; as the compiler's CRUNCH writes it.

; The rules are CRUNCH's and NAMEKEY's:
; a keyword is tried at each letter not
; in a string, DATA or REM, even inside
; a name, and a name's spaces are
; skipped. KTAB makes the try cheap: a
; byte for each first letter and each
; possible second, set when a keyword
; begins with the pair.

BZVAR     EQU   $01
BZINT     EQU   $08
BZSTR     EQU   $0A
BZDATA    EQU   $0B
BZNUM     EQU   $0C

; Set up the tables below the stack:
; 768 bytes of stack under the ceiling,
; the hash page of slot numbers, the
; four pages of KTAB, four bytes a name
; for 255 names, then the 1 KB read
; window and its end byte. The tokens
; must stay below the window. Main
; registers change.

BZTINIT:
  ld hl,(6)      ; the ceiling
  ld de,768      ; the stack's share
  or a           ; clear borrow
  sbc hl,de
  ld l,0         ; down to a page
  dec h          ; the hash page
  ld a,h
  ld (HASHPG),a  ; kept
  sub 4          ; KTAB's four pages
  ld (KTABPG),a
  ld b,5         ; pages to clear
  ld h,a
  xor a

BZTCLR:
  ld (hl),a      ; all zero
  inc l
  jr nz,BZTCLR
  inc h          ; the next page
  djnz BZTCLR
  ld a,(KTABPG)
  ld h,a
  ld l,0         ; KTAB's start
  ld de,1020     ; 255 names below it
  or a           ; clear borrow
  sbc hl,de
  ld (NAMEBASE),hl
  ld de,1025     ; the window and end
  or a           ; clear borrow
  sbc hl,de
  ld (WIN),hl
  ld (MEMTOP),hl
  ld de,1024     ; the window's size
  add hl,de
  ld (WLIM),hl   ; its end
  xor a          ; no names yet
  ld (NSLOTS),a
  ret

; Fill KTAB from the keyword lists. For
; each first letter, a keyword's second
; letter sets its byte; a second byte
; that is not a letter sets byte 26,
; which then always allows a try. Main
; registers change.

BZKINIT:
  ld c,0         ; the first letter

BKLETTER:
  ld a,c
  add a,a        ; two bytes a list
  ld e,a
  ld d,0
  ld hl,KEYWORDS
  add hl,de      ; its list's word
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = its list

BKENTRY:
  ld a,(de)      ; a token
  or a           ; the list's end?
  jr z,BKNEXT
  inc de         ; its spelling
  ld a,(de)
  and $7F        ; its second byte
  sub 'A'
  cp 26          ; a letter?
  jr c,BKSET
  ld a,26        ; any second byte

BKSET:
  ld l,a         ; the second's place
  ld a,c
  and 7          ; eight letters a page
  rrca           ; times 32
  rrca
  rrca
  add a,l
  ld l,a         ; within the page
  ld a,c
  rrca           ; the letter's page
  rrca
  rrca
  and 3          ; 0 to 3
  ld h,a
  ld a,(KTABPG)
  add a,h        ; KTAB's page for it
  ld h,a
  ld (hl),1      ; a keyword starts so

BKSKIP:
  ld a,(de)      ; past the spelling
  inc de
  rla            ; its last byte?
  jr nc,BKSKIP
  jr BKENTRY

BKNEXT:
  inc c          ; the next letter
  ld a,c
  cp 26          ; all done?
  jr nz,BKLETTER
  ret

; Return NZ when a keyword may begin at
; the letter at HL, A its upper case,
; from KTAB; else Z. HL and DE survive.
; BC changes.

KWMAY:
  sub 'A'
  ld c,a         ; the first letter
  push hl
  inc hl
  ld a,(hl)      ; the second byte
  cp 'a'
  jr c,KMUP
  cp 'z'+1
  jr nc,KMUP
  sub 32         ; folded

KMUP:
  sub 'A'
  cp 26          ; a letter?
  jr c,KMLET
  ld a,26        ; any other

KMLET:
  ld b,a         ; the second's place
  ld a,c
  and 7          ; the place in page
  rrca           ; times 32
  rrca
  rrca
  add a,b        ; and the second's
  ld l,a
  ld a,c
  rrca           ; the letter's page
  rrca
  rrca
  and 3          ; 0 to 3
  ld b,a
  ld a,(KTABPG)
  add a,b        ; KTAB's page for it
  ld h,a
  ld a,(hl)      ; 1: a keyword may
  pop hl
  or a           ; Z: none can
  ret

; Store the line at HL, in the window,
; and return HL past its end. A blank
; line is skipped. The number must be
; above the last one's. Main registers
; change.

BZLINE:
  ld (LSTART),hl

BLSPACE:
  ld a,(hl)
  cp 32          ; leading spaces
  jr z,BLSKIP
  cp 9           ; and tabs
  jr nz,BLNUMBER

BLSKIP:
  inc hl
  jr BLSPACE

; The line's number: digits, with
; spaces and tabs among them skipped,
; up to 63999. A blank line has none.

BLNUMBER:
  cp 32          ; a control byte?
  jr nc,BLHASNUM
  cp 13          ; CR, LF or ^Z: a
  jp z,TKBLANK   ; blank line
  cp 10
  jp z,TKBLANK
  cp 26
  jp z,TKBLANK
  jp BADCTRL     ; any other

BLHASNUM:
  ld de,0        ; the number so far
  ld c,0         ; no digit yet

BLDIGIT:
  ld a,(hl)
  cp 32          ; a space among them
  jr z,BLDSKIP
  cp 9           ; or a tab
  jr z,BLDSKIP
  sub '0'
  cp 10          ; a digit?
  jr nc,BLNEND
  ld c,a         ; the digit
  ld a,d
  cp $19         ; 6400 or more?
  jp nc,NONUMBER
  ld a,c
  ld c,1         ; a digit seen
  push hl
  ld h,d
  ld l,e         ; the number so far
  add hl,hl      ; times two
  add hl,hl      ; times four
  add hl,de      ; times five
  add hl,hl      ; times ten
  ld e,a
  ld d,0
  add hl,de      ; plus the digit
  ex de,hl       ; DE = the number
  pop hl

BLDSKIP:
  inc hl
  jr BLDIGIT

BLNEND:
  ld a,c
  or a           ; no digit?
  jp z,NONUMBER
  push hl        ; the body

; Above the last number, unless first.

  ld hl,(NLINES)
  ld a,h
  or l           ; a line before?
  jr z,BLFIRST
  ld hl,(LASTNO)
  or a           ; clear borrow
  sbc hl,de      ; last minus this
  jp nc,ORDER    ; not above it

BLFIRST:
  pop hl         ; the body
  push hl
  call BLBODY    ; any text after?
  jp z,CVBAD     ; none: SYNTAX
  ld (LASTNO),de
  ld hl,(PEND)
  ld bc,520      ; the worst line
  add hl,bc
  ld bc,(MEMTOP)
  or a           ; clear borrow
  sbc hl,bc      ; still below?
  jp nc,NOMEM
  ld hl,(PEND)
  inc hl         ; past the length
  inc hl
  ld (hl),e      ; the line number
  inc hl
  ld (hl),d
  inc hl
  ex de,hl       ; DE writes tokens
  pop hl         ; the body

; Walk the body, writing each token at
; DE, to the line's end.

TKLOOP:
  ld a,(hl)
  cp 'A'         ; a letter or above
  jp nc,TKHIGH
  cp '0'         ; digits to @
  jr nc,TKMID
  cp 32          ; a space
  jr z,TKSKIP
  jp c,TKCTRL    ; a control byte
  cp 34          ; a string
  jp z,TKSTR
  cp '.'         ; a number from its
  jp z,TKNUM     ; point
  cp '&'         ; &H
  jp z,TKHEX
  cp '*'         ; below the operators
  jr c,TKCOPY
  cp ','         ; a comma
  jr z,TKCOPY
  ld c,$AC       ; the * token
  cp '*'
  jr z,TKOP
  ld c,$AA       ; the + token
  cp '+'
  jr z,TKOP
  ld c,$AB       ; the - token
  cp '-'
  jr z,TKOP
  ld c,$AD       ; the / token
  jr TKOP

; Digits to @: a number, ? for PRINT,
; < = and > as tokens, and the rest
; copied.

TKMID:
  cp '9'+1       ; a digit
  jp c,TKNUM
  cp '<'         ; : and ;
  jr c,TKCOPY
  ld c,$99       ; PRINT
  cp '?'
  jr z,TKOP
  ld c,$B3       ; <
  cp '<'
  jr z,TKOP
  ld c,$B2       ; =
  cp '='
  jr z,TKOP
  ld c,$B1       ; >
  cp '>'
  jr nz,TKCOPY   ; @

; Write the token in C.

TKOP:
  ld a,c         ; the token

; Write the byte in A as it is.

TKCOPY:
  ld (de),a
  inc de         ; written

TKSKIP:
  inc hl         ; the next byte
  jr TKLOOP

; A letter and above: letters fold to
; upper case, ^ is its token, the rest
; are copied, and a byte from 80h is
; refused.

TKHIGH:
  cp 'Z'+1       ; upper case
  jr c,TKALPHA
  cp 'a'         ; [ to `
  jr c,TKPUNCT
  cp 'z'+1       ; lower case
  jr nc,TKTOP
  sub 32         ; folded
  jr TKALPHA

TKPUNCT:
  ld c,$AE       ; the ^ token
  cp '^'
  jr z,TKOP
  jr TKCOPY      ; [ \ ] _ `

TKTOP:
  or a           ; from 80h?
  jp m,BADBYTE
  jr TKCOPY      ; { | } ~ and DEL

; A letter, upper case in A: a keyword,
; if one begins here, or a name.

TKALPHA:
  push af        ; the letter
  call KWMAY     ; can one begin?
  jr z,TKNAMEA
  push de        ; KWORD uses DE
  call KWORD     ; A = its token
  pop de
  jr c,TKNAMEA   ; none does
  pop bc         ; drop the letter
  cp $83         ; DATA
  jp z,TKDATA
  cp $8F         ; REM
  jp z,TKREM
  cp $A5         ; FN
  jp z,TKFN
  ld (de),a      ; the keyword
  inc de
  cp $81         ; FOR
  jr z,TKBODY
  cp $8D         ; GOSUB
  jp nz,TKLOOP

; FOR and GOSUB keep nine bytes after
; their token, where the executor
; writes the code their frame returns
; to: LD HL, LD DE and a JP.

TKBODY:
  ld b,9         ; the bytes
  xor a

TKBZERO:
  ld (de),a      ; zero until used
  inc de
  djnz TKBZERO
  jp TKLOOP

TKNAMEA:
  pop af         ; the letter
  ld c,0         ; a plain name
  jp TKNAME

; A control byte ends the line: CR, LF
; or ^Z. A tab is a space. A zero is the
; window's end: the line ran past 255
; bytes. Any other is refused.

TKCTRL:
  cp 9           ; a tab
  jr z,TKSKIP
  cp 13          ; CR
  jr z,TKEOL
  cp 10          ; LF
  jr z,TKEOL
  cp 26          ; ^Z
  jr z,TKEOL

; A zero at the window's end means the
; line ran past 255 bytes; elsewhere it,
; like other controls, is refused.

BADCTRL:
  or a           ; a zero?
  jp nz,BADBYTE
  push hl
  ld bc,(WEND)
  or a           ; clear borrow
  sbc hl,bc      ; at the window's end?
  pop hl
  jp z,LONGLINE
  jp BADBYTE

; The line's end, A its byte: check its
; length, finish its header, and step
; past CR, LF or CR LF. A ^Z stays, to
; end the text.

TKEOL:
  xor a
  ld (de),a      ; the line's end
  inc de
  ld a,(hl)      ; its end byte again
  push hl        ; the end byte
  push af
  ld bc,(LSTART)
  or a           ; clear borrow
  sbc hl,bc      ; the line's length
  ld a,h
  or a           ; past 255?
  jp nz,LONGLINE
  ld hl,(PEND)
  ex de,hl       ; HL = tokens' end
  push hl
  or a           ; clear borrow
  sbc hl,de      ; the line's size
  ex de,hl       ; DE = it, HL = PEND
  ld (hl),e
  inc hl
  ld (hl),d      ; in the header
  pop hl
  ld (PEND),hl   ; the next line's
  ld hl,(NLINES)
  inc hl         ; one more line
  ld (NLINES),hl
  pop af
  pop hl         ; the end byte

; Step past the line's end, A its byte.

TKBLANK:
  cp 26          ; ^Z stays
  ret z
  inc hl         ; past CR or LF
  cp 13          ; CR?
  ret nz
  ld a,(hl)
  cp 10          ; and an LF after?
  ret nz
  inc hl         ; past it too
  ret

; A string: 0Ah, its length and its
; bytes, without the quotes. One left
; open ends at the line's end.

TKSTR:
  inc hl         ; past the quote
  ld a,BZSTR
  ld (de),a      ; the marker
  inc de
  push de        ; its length's place
  inc de
  ld c,0         ; the length so far

TKSLOOP:
  ld a,(hl)
  cp 34          ; the closing quote
  jr z,TKSCLOSE
  cp 32          ; a control byte
  jr c,TKSEND    ; ends it
  or a           ; from 80h?
  jp m,BADBYTE
  ld (de),a      ; a string byte
  inc de
  inc hl
  inc c          ; one more
  jr TKSLOOP

TKSCLOSE:
  inc hl         ; past the quote

TKSEND:
  ex (sp),hl     ; HL = the place
  ld (hl),c      ; the length
  pop hl         ; the source
  jp TKLOOP

; REM: the rest of the line goes, but
; its bytes must still be ASCII.

TKREM:
  ld a,(hl)
  cp 32          ; a control byte:
  jp c,TKCTRL    ; the line's end
  or a           ; from 80h?
  jp m,BADBYTE
  inc hl         ; dropped
  jr TKREM

; DATA: its token, then 0Bh, a length
; and its items as written, up to a
; colon outside quotes or the line's
; end. READ takes the items apart.

TKDATA:
  ld (de),a      ; the DATA token
  inc de
  ld a,BZDATA
  ld (de),a      ; the marker
  inc de
  push de        ; its length's place
  inc de
  ld bc,0        ; C length, B quotes

TKDLOOP:
  ld a,(hl)
  cp 32          ; a control byte
  jr c,TKDEND    ; ends it
  or a           ; from 80h?
  jp m,BADBYTE
  cp 34          ; a quote flips
  jr nz,TKDCOLON
  inc b          ; quoting
  jr TKDKEEP

TKDCOLON:
  cp ':'         ; a colon outside
  jr nz,TKDKEEP  ; quotes ends DATA
  bit 0,b
  jr z,TKDEND

TKDKEEP:
  ld (de),a      ; an item byte
  inc de
  inc hl
  inc c          ; one more
  jr TKDLOOP

TKDEND:
  ex (sp),hl     ; HL = the place
  ld (hl),c      ; the length
  pop hl         ; the source
  jp TKLOOP

; FN, then its name as kind 6.

TKFN:
  ld (de),a      ; the FN token
  inc de

TKFNSP:
  ld a,(hl)
  cp 32          ; spaces before it
  jr z,TKFNSKIP
  cp 9           ; or tabs
  jr nz,TKFNAME

TKFNSKIP:
  inc hl
  jr TKFNSP

TKFNAME:
  cp 'a'         ; fold lower case
  jr c,TKFNUP
  cp 'z'+1
  jr nc,TKFNUP
  sub 32

TKFNUP:
  cp 'A'         ; a letter?
  jp c,CVBAD
  cp 'Z'+1
  jp nc,CVBAD
  ld c,6         ; a function

; A name, its first letter in A, upper
; case, at HL. C is 6 for FN's, else 0.
; Only two characters count, spaces in
; it are skipped, and it ends at a
; keyword, as CRUNCH and NAMEKEY have
; it. Then $ or %, and ( for an array.

TKNAME:
  ld (CVOUT),de  ; the writer
  ld e,a         ; the first
  ld d,0         ; no second yet
  ld a,c
  ld (FKIND),a   ; 6 for FN
  inc hl

TKNLOOP:
  ld a,(hl)
  cp 32          ; spaces in it go
  jr z,TKNSKIP
  cp 9
  jr z,TKNSKIP
  cp '0'         ; below the digits
  jr c,TKNEND
  cp '9'+1       ; a digit
  jr c,TKNCHAR
  cp 'a'         ; fold lower case
  jr c,TKNUP
  cp 'z'+1
  jr nc,TKNEND
  sub 32

TKNUP:
  cp 'A'         ; a letter?
  jr c,TKNEND
  cp 'Z'+1
  jr nc,TKNEND
  push de        ; the key
  push af
  push hl        ; KWORD moves it
  call KWMAY     ; a keyword here?
  jr z,TKNOKW
  call KWORD     ; one begins?
  jr c,TKNOKW
  pop hl         ; at the keyword
  pop af
  pop de         ; the key
  jr TKNEND      ; the name ends

TKNOKW:
  pop hl         ; the letter's place
  pop af         ; the letter
  pop de         ; the key

TKNCHAR:
  inc d
  dec d          ; a second yet?
  jr nz,TKNSKIP
  ld d,a         ; the second

TKNSKIP:
  inc hl         ; the next byte
  jr TKNLOOP

; Its suffix and kind, then the slot.

TKNEND:
  ld a,(FKIND)
  or a           ; FN's name?
  jr nz,TKNSLOT
  ld a,(hl)
  ld c,2         ; a string
  cp '$'
  jr z,TKNSUF
  dec c          ; an integer
  cp '%'
  jr z,TKNSUF
  push hl        ; the default kind
  ld a,e
  sub 'A'
  ld l,a         ; its letter
  ld h,0
  ld bc,DEFTAB
  add hl,bc      ; its letter's entry
  ld c,(hl)
  pop hl
  dec hl         ; no suffix to pass

TKNSUF:
  inc hl         ; past the suffix

TKNSP:
  ld a,(hl)
  cp 32          ; spaces after it
  jr z,TKNSPI
  cp 9           ; or tabs
  jr nz,TKNARR

TKNSPI:
  inc hl
  jr TKNSP

TKNARR:
  cp '('         ; an array?
  ld a,c         ; the kind
  jr nz,TKNKIND
  add a,3        ; kinds 3 to 5

TKNKIND:
  ld (FKIND),a

; Write the marker for the kind and the
; name's slot.

TKNSLOT:
  push hl        ; the source
  call BZTFIND   ; A = its slot
  ld b,a
  ld a,(FKIND)
  inc a          ; the marker, 1 to 7
  ld de,(CVOUT)
  ld (de),a
  inc de
  ld a,b         ; the slot
  ld (de),a
  inc de
  pop hl         ; the source
  jp TKLOOP

; A number. A whole one up to 32767
; becomes 08h and a word. Any other, one
; with a point or an exponent or larger,
; is kept as written after 0Ch and a
; length. Spaces among the digits are
; skipped, as BASIC does. An E that
; begins a keyword, such as ELSE, ends
; it, as CRUNCH has it.

TKNUM:
  ld (CVOUT),de  ; the writer
  ld (NSTART),hl
  ld de,0        ; the value so far

TKNLP:
  ld a,(hl)
  cp 32          ; spaces among the
  jr z,TKNSPC    ; digits are skipped
  cp 9
  jr z,TKNSPC
  sub '0'
  cp 10          ; a digit?
  jr nc,TKNDONE
  push hl
  ld h,d
  ld l,e         ; the value so far
  add hl,hl      ; times two
  jr c,TKNBIG
  add hl,hl      ; times four
  jr c,TKNBIG
  add hl,de      ; times five
  jr c,TKNBIG
  add hl,hl      ; times ten
  jr c,TKNBIG
  ld e,a
  ld d,0         ; plus the digit
  add hl,de
  jr c,TKNBIG
  ex de,hl       ; DE = the value
  pop hl

TKNSPC:
  inc hl         ; the next byte
  jr TKNLP

TKNBIG:
  pop hl         ; past 65535
  jr TKNTEXT

; The digits end: a point, an exponent
; or a value past 32767 keeps the text.

TKNDONE:
  ld a,(hl)
  cp '.'         ; a point
  jr z,TKNTEXT
  call TKISE     ; an exponent?
  jr z,TKNTEXT
  bit 7,d        ; past 32767?
  jr nz,TKNTEXT
  push hl        ; the source
  ld hl,(CVOUT)
  ld (hl),BZINT  ; the marker
  inc hl
  ld (hl),e      ; the value
  inc hl
  ld (hl),d
  inc hl
  ex de,hl       ; DE writes on
  pop hl         ; the source
  jp TKLOOP

; Keep the number as written, from its
; start.

TKNTEXT:
  ld hl,(NSTART)
  ld de,(CVOUT)
  ld a,BZNUM
  ld (de),a      ; the marker
  inc de
  ld (LENPL),de  ; its length's place
  inc de
  ld c,0         ; the length so far
  ld b,c         ; no point or E yet

; Copy the number's text: digits and
; spaces, one point before any E, and
; one E with an optional sign.

TKTLOOP:
  ld a,(hl)
  cp 32          ; a space
  jr z,TKTKEEP
  cp '0'
  jr c,TKTPOINT
  cp '9'+1       ; a digit
  jr c,TKTKEEP
  call TKISE     ; an exponent?
  jr nz,TKTDONE
  bit 1,b        ; one already?
  jr nz,TKTDONE
  set 1,b        ; the E
  ld a,'E'
  ld (de),a      ; written folded
  inc de
  inc hl
  inc c          ; one more
  ld a,(hl)
  cp '+'         ; its sign
  jr z,TKTKEEP
  cp '-'
  jr z,TKTKEEP
  jr TKTLOOP

TKTPOINT:
  cp '.'         ; a point?
  jr nz,TKTDONE
  ld a,b
  or a           ; after a point or E?
  jr nz,TKTDONE
  set 0,b        ; the point
  ld a,'.'

TKTKEEP:
  ld (de),a      ; kept
  inc de
  inc hl
  inc c          ; one more
  jr TKTLOOP

TKTDONE:
  push hl        ; the source
  ld hl,(LENPL)
  ld (hl),c      ; the length
  pop hl
  jp TKLOOP

; Return Z when the byte at HL is E or
; e and no keyword begins there, so it
; is an exponent. BC, DE and HL
; survive; A changes.

TKISE:
  ld a,(hl)
  cp 'e'         ; fold lower case
  jr nz,TKIE1
  ld a,'E'

TKIE1:
  cp 'E'
  ret nz         ; not an E
  push bc
  push de
  push hl
  call KWMAY     ; can one begin?
  jr z,TKIENO
  call KWORD     ; does one?
  jr c,TKIEXP    ; no: an exponent
  or $FF         ; a keyword: NZ
  jr TKIENO

TKIEXP:
  xor a          ; Z: an exponent

TKIENO:
  pop hl
  pop de
  pop bc
  ret

; &H and hex digits: the value as a
; signed word, as CRUNCH has it, a
; negative one after a D0h mark. A
; point after it makes it a number as
; written, its digits then the rest. An
; & with no H is copied.

TKHEX:
  inc hl         ; past the &
  ld a,(hl)
  cp 'h'
  jr z,THVAL     ; an H or h
  cp 'H'
  jr z,THVAL
  ld a,'&'       ; the & alone
  ld (de),a
  inc de
  jp TKLOOP

THVAL:
  inc hl         ; the first digit
  ld (CVOUT),de  ; the writer
  ld de,0        ; the value so far

THDIGIT:
  ld a,(hl)
  cp 'a'         ; fold lower case
  jr c,THUP
  sub 32

THUP:
  sub '0'
  jr c,THDONE    ; below the digits
  cp 10          ; 0 to 9
  jr c,THADD
  sub 7          ; A follows 9
  cp 10          ; between 9 and A?
  jr c,THDONE
  cp 16          ; past F?
  jr nc,THDONE

THADD:
  ex de,hl       ; HL = the value
  add hl,hl      ; up four bits
  add hl,hl
  add hl,hl
  add hl,hl
  or l           ; the digit in
  ld l,a
  ex de,hl
  inc hl         ; the next digit
  jr THDIGIT

; A negative word gets the mark and
; keeps its size.

THDONE:
  bit 7,d        ; negative?
  jr z,THPOS
  push hl
  ld hl,(CVOUT)
  ld (hl),$D0    ; the mark
  inc hl
  ld (CVOUT),hl
  pop hl
  xor a
  sub e          ; DE = its size
  ld e,a
  sbc a,a        ; the borrow
  sub d
  ld d,a

THPOS:
  ld a,(hl)
  cp '.'         ; a point follows?
  jr z,THTEXT
  bit 7,d        ; 32768?
  jr nz,THTEXT
  push hl        ; the source
  ld hl,(CVOUT)
  ld (hl),BZINT  ; the marker
  inc hl
  ld (hl),e      ; the value
  inc hl
  ld (hl),d
  inc hl
  ex de,hl       ; DE writes on
  pop hl         ; the source
  jp TKLOOP

; As written: the value's digits, then
; the rest of the number.

THTEXT:
  push hl        ; the source
  ld hl,(CVOUT)
  ld (hl),BZNUM  ; the marker
  inc hl
  ld (LENPL),hl  ; its length's place
  inc hl
  ex de,hl       ; HL = value, DE writes
  call WDEC      ; its digits, C many
  pop hl         ; the source
  ld b,0         ; no point or E yet
  jp TKTLOOP

; Write HL in decimal at DE, without
; leading zeros, and return C the count
; of digits. AF, B and HL change.

WDEC:
  xor a
  ld (WDCNT),a   ; no digit yet
  ld bc,-10000
  call WDPLACE   ; ten thousands
  ld bc,-1000
  call WDPLACE   ; thousands
  ld bc,-100
  call WDPLACE   ; hundreds
  ld bc,-10
  call WDPLACE   ; tens
  ld a,l
  add a,'0'      ; units always
  ld (de),a
  inc de
  ld a,(WDCNT)
  inc a          ; and counted
  ld c,a
  ret

; One decimal digit of HL, for the
; place whose negated value is BC. A
; leading zero is skipped.

WDPLACE:
  ld a,'0'-1     ; counts the place

WDSUB:
  inc a
  add hl,bc      ; one less of it
  jr c,WDSUB     ; until it goes under
  sbc hl,bc      ; put the last back
  cp '0'         ; a zero digit?
  jr nz,WDPUT
  ld c,a
  ld a,(WDCNT)
  or a           ; a leading zero?
  ld a,c
  ret z          ; skipped

WDPUT:
  ld (de),a      ; the digit
  inc de
  ld a,(WDCNT)
  inc a          ; one more
  ld (WDCNT),a
  ret

; Return Z when nothing but spaces and
; tabs lies between HL and the line's
; end, so the line has no body. AF
; changes.

BLBODY:
  push hl

BLBLOOP:
  ld a,(hl)
  inc hl
  cp 32          ; a space
  jr z,BLBLOOP
  cp 9           ; or a tab
  jr z,BLBLOOP
  pop hl
  cp 32          ; a control: the end
  jr nc,BLBTEXT
  xor a          ; Z: no body
  ret

BLBTEXT:
  or a           ; NZ: text follows
  ret

; Find the slot of the name with key E,
; D and kind FKIND, adding it if new.
; The hash page holds slot plus one, or
; zero for an empty entry, probed in
; order from the name's hash. Returns
; the slot in A. BC, DE and HL change.

BZTFIND:
  ld a,d         ; the second
  add a,a        ; twice
  add a,d        ; three times
  xor e          ; with the first
  ld b,a
  ld a,(FKIND)
  rrca           ; kind times 32
  rrca
  rrca
  add a,b        ; the hash
  ld l,a
  ld a,(HASHPG)
  ld h,a         ; its entry

BZTPROBE:
  ld a,(hl)      ; slot plus one
  or a           ; an empty entry?
  jr z,BZTNEW
  dec a          ; the slot there
  push hl
  call BZTNAME   ; HL = its name
  ld a,(hl)
  cp e           ; the same first?
  jr nz,BZTNEXT
  inc hl
  ld a,(hl)
  cp d           ; the same second?
  jr nz,BZTNEXT
  inc hl
  ld a,(FKIND)
  cp (hl)        ; the same kind?
  jr nz,BZTNEXT
  pop hl
  ld a,(hl)      ; slot plus one
  dec a          ; found: its slot
  ret

BZTNEXT:
  pop hl         ; the entry
  inc l          ; the next,
  jr BZTPROBE    ; round the page

; A new name: the next slot, unless all
; 255 are taken.

BZTNEW:
  ld a,(NSLOTS)
  cp 255         ; full?
  jp z,NOMEM
  inc a          ; slot plus one
  ld (hl),a
  ld (NSLOTS),a  ; one more used
  dec a          ; the slot
  push af
  call BZTNAME   ; HL = its name
  ld (hl),e      ; the first
  inc hl
  ld (hl),d      ; the second
  inc hl
  ld a,(FKIND)
  ld (hl),a      ; the kind
  pop af         ; the slot
  ret

; HL = the name for slot A, four bytes
; each from NAMEBASE. BC changes.

BZTNAME:
  ld l,a
  ld h,0         ; the slot
  add hl,hl      ; times four
  add hl,hl
  ld bc,(NAMEBASE)
  add hl,bc      ; its name
  ret

; Load errors: print and end.

NONUMBER:
  ld de,MSGNUM
  jp FAIL        ; print and end

ORDER:
  ld de,MSGORD
  jp FAIL        ; print and end

NOMEM:
  ld de,MSGMEM
  jp FAIL        ; print and end

CVBAD:
  ld de,MSGSYN
  jp FAIL        ; print and end

MSGNUM:   DB    "Line number expected"
          DB    13,10,"$"
MSGORD:   DB    "Line numbers must"
          DB    " ascend",13,10,"$"
MSGMEM:   DB    "Out of memory"
          DB    13,10,"$"
MSGSYN:   DB    "Syntax error"
          DB    13,10,"$"
DEFTAB:   DS    26
LASTNO:   DW    0
LSTART:   DW    0
NSTART:   DW    0
CVOUT:    DW    0
LENPL:    DW    0
FKIND:    DB    0
NSLOTS:   DB    0
WDCNT:    DB    0
HASHPG:   DB    0
KTABPG:   DB    0
NAMEBASE: DW    0
MEMTOP:   DW    0
