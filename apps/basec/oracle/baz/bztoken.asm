; BAZ's tokenizer: a source line, where
; it lies in the read window, becomes a
; program line in one pass. A program
; line is a word, its length with this
; header, a word, its number, its tokens
; and a zero. Keywords and operators are
; the compiler's tokens, 80h and up, so
; BAZ and BAZC read a file alike. Bytes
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
; as the compiler's crunch writes it.

; The rules are crunch's and NAMEKEY's:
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
BZF32     EQU   $0E

; Set up the tables: the 768-byte read
; window and its end byte from the page
; under the ceiling down, then the
; names, four bytes
; each, growing down as they are added.
; The tokens must stay below the names.
; The hash table of slot numbers is in
; the decimal parser's work, and KTAB
; in the evaluation slots, neither used
; until the program runs. Its strings
; reach the ceiling, over tables it no
; longer needs. Main registers change.

bzTInit:
  ld hl,DWORK    ; the hash table
  ld b,0         ; 256 entries
  xor a

bzTclr:
  ld (hl),a      ; all zero
  inc hl
  djnz bzTclr
  ld hl,(6)      ; the ceiling
  ld l,0         ; down to a page
  ld de,769      ; the window and end
  or a           ; clear borrow
  sbc hl,de
  ld (Win),hl
  ld (NameBase),hl
  ld (MemTop),hl
  ld de,768      ; the window's size
  add hl,de
  ld (Wlim),hl   ; its end
  xor a          ; no names yet
  ld (NSlots),a
  ret

; Fill KTAB from the keyword lists. For
; each first letter, a keyword's second
; letter sets its bit; a second byte
; that is not a letter sets bit 26,
; which then always allows a try. Main
; registers change.

bzKInit:
  ld hl,KTAB
  ld b,104       ; its bytes
  xor a

bkZero:
  ld (hl),a      ; all clear
  inc hl
  djnz bkZero
  ld c,0         ; the first letter

bkLetter:
  ld a,c
  add a,a        ; two bytes a list
  ld e,a
  ld d,0
  ld hl,KEYWORDS
  add hl,de      ; its list's word
  ld e,(hl)
  inc hl
  ld d,(hl)      ; DE = its list

bkEntry:
  ld a,(de)      ; a token
  or a           ; the list's end?
  jr z,bkNext
  inc de         ; its spelling
  ld a,(de)
  and $7F        ; its second byte
  sub 'A'
  cp 26          ; a letter?
  jr c,bkSet
  ld a,26        ; any second byte

bkSet:
  ld b,a         ; the second's place
  push de
  call ktBit     ; HL = its byte
  or (hl)        ; its bit set
  ld (hl),a
  pop de

bkSkip:
  ld a,(de)      ; past the spelling
  inc de
  rla            ; its last byte?
  jr nc,bkSkip
  jr bkEntry

bkNext:
  inc c          ; the next letter
  ld a,c
  cp 26          ; all done?
  jr nz,bkLetter
  ret

; Return NZ when a keyword may begin at
; the letter at HL, A its upper case,
; from KTAB; else Z. HL and DE survive.
; BC changes.

kwMay:
  sub 'A'
  ld c,a         ; the first letter
  push hl
  inc hl
  ld a,(hl)      ; the second byte
  cp 'a'
  jr c,kmUp
  cp 'z'+1
  jr nc,kmUp
  sub 32         ; folded

kmUp:
  sub 'A'
  cp 26          ; a letter?
  jr c,kmLet
  ld a,26        ; any other

kmLet:
  ld b,a         ; the second's place
  push de
  call ktBit     ; HL = its byte
  pop de
  and (hl)       ; its bit
  pop hl
  ret            ; Z: none can

; Store the line at HL, in the window,
; and return HL past its end. A blank
; line is skipped. The number must be
; above the last one's. Main registers
; change.

bzLine:
  ld (LStart),hl
  xor a          ; no CALL yet
  ld (CallMd),a

blSpace:
  ld a,(hl)
  cp 32          ; leading spaces
  jr z,blSkip
  cp 9           ; and tabs
  jr nz,blNumber

blSkip:
  inc hl
  jr blSpace

; The line's number: digits, with
; spaces and tabs among them skipped,
; up to 63999. A blank line has none.

blNumber:
  cp 32          ; a control byte?
  jr nc,blHasNum
  cp 13          ; CR, LF or ^Z: a
  jp z,tkBlank   ; blank line
  cp 10
  jp z,tkBlank
  cp 26
  jp z,tkBlank
  jp badCtrl     ; any other

blHasNum:
  ld de,0        ; the number so far
  ld c,0         ; no digit yet

blDigit:
  ld a,(hl)
  cp 32          ; a space among them
  jr z,blDSkip
  cp 9           ; or a tab
  jr z,blDSkip
  sub '0'
  cp 10          ; a digit?
  jr nc,blnEnd
  ld c,a         ; the digit
  ld a,d
  cp $19         ; 6400 or more?
  jp nc,noNumber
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

blDSkip:
  inc hl
  jr blDigit

blnEnd:
  ld a,c
  or a           ; no digit?
  jp z,noNumber
  push hl        ; the body

; Above the last number, unless first.

  ld hl,(NLines)
  ld a,h
  or l           ; a line before?
  jr z,blFirst
  ld hl,(LastNo)
  or a           ; clear borrow
  sbc hl,de      ; last minus this
  jp nc,order    ; not above it

blFirst:
  pop hl         ; the body
  push hl
  ld (LastNo),de
  call blBody    ; any text after?
  jp z,cvBad     ; none: SYNTAX
  call lReserve  ; HL = the line's end
  ld bc,(MemTop)
  or a           ; clear borrow
  sbc hl,bc      ; still below?
  jp nc,noMem
  ld hl,(PEnd)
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

tkLoop:
  ld a,(hl)
  cp 'A'         ; a letter or above
  jp nc,tkHigh
  cp '0'         ; digits to @
  jr nc,tkMid
  cp 32          ; a space
  jr z,tkSkip
  jp c,tkCtrl    ; a control byte
  cp 34          ; a string
  jp z,tkStr
  cp '.'         ; a number from its
  jp z,tkNum     ; point
  cp '&'         ; &H
  jp z,tkHex
  cp '*'         ; below the operators
  jr c,tkCopy
  cp ','         ; a comma
  jr z,tkCopy
  ld c,$AC       ; the * token
  cp '*'
  jr z,tkOp
  ld c,$AA       ; the + token
  cp '+'
  jr z,tkOp
  ld c,$AB       ; the - token
  cp '-'
  jr z,tkOp
  ld c,$AD       ; the / token
  jr tkOp

; Digits to @: a number, ? for PRINT,
; < = and > as tokens, and the rest
; copied.

tkMid:
  cp '9'+1       ; a digit
  jp c,tkNum
  cp ':'         ; a statement ends
  jp z,tkColon
  cp '<'         ; : and ;
  jr c,tkCopy
  ld c,$99       ; PRINT
  cp '?'
  jr z,tkOp
  ld c,$B3       ; <
  cp '<'
  jr z,tkOp
  ld c,$B2       ; =
  cp '='
  jr z,tkOp
  ld c,$B1       ; >
  cp '>'
  jr nz,tkCopy   ; @

; Write the token in C.

tkOp:
  ld a,c         ; the token

; Write the byte in A as it is.

tkCopy:
  ld (de),a
  inc de         ; written

tkSkip:
  inc hl         ; the next byte
  jr tkLoop

; A letter and above: letters fold to
; upper case, ^ is its token, the rest
; are copied, and a byte from 80h is
; refused.

tkHigh:
  cp 'Z'+1       ; upper case
  jr c,tkAlpha
  cp 'a'         ; [ to `
  jr c,tkPunCt
  cp 'z'+1       ; lower case
  jr nc,tkTop
  sub 32         ; folded
  jr tkAlpha

tkPunCt:
  cp '^'
  jr nz,tkCopy   ; [ \ ] _ `
  ld a,1         ; ^ needs the maths
  ld (TailUsed),a
  ld c,$AE       ; the ^ token
  jr tkOp

tkTop:
  or a           ; from 80h?
  jp m,badByte
  jr tkCopy      ; { | } ~ and DEL

; A letter, upper case in A: a keyword,
; if one begins here, or a name.

tkAlpha:
  push af        ; the letter
  call kwMay     ; can one begin?
  jr z,tkNameA
  push de        ; kWord uses DE
  call kWord     ; A = its token
  pop de
  jr c,tkNameA   ; none does
  pop bc         ; drop the letter
  cp $83         ; DATA
  jp z,tkData
  cp $8F         ; REM
  jp z,tkRem
  cp $A5         ; FN
  jp z,tkFn
  cp $96         ; DEF: DEFINT and
  call z,tkDefTy
  jp z,tkLoop
  call tkMath    ; the maths needed?
  ld (de),a      ; the keyword
  inc de
  cp $81         ; FOR
  jr z,tkBody
  ld b,18        ; DEF's body
  cp $96         ; DEF
  jr z,tkBodyB
  cp $8D         ; GOSUB
  jp nz,tkLoop

; FOR and GOSUB keep nine bytes after
; their token, where the executor
; writes the code their frame returns
; to: LD HL, LD DE and a JP. DEF keeps
; eighteen, for a function's body.

tkBody:
  ld b,9         ; the bytes

tkBodyB:
  xor a

tkBZero:
  ld (de),a      ; zero until used
  inc de
  djnz tkBZero
  jp tkLoop

tkNameA:
  pop af         ; the letter
  ld c,0         ; a plain name
  jp tkName

; A control byte ends the line: CR, LF
; or ^Z. A tab is a space. A zero is the
; window's end: the line ran past 255
; bytes. Any other is refused.

tkCtrl:
  cp 9           ; a tab
  jr z,tkSkip
  cp 13          ; CR
  jr z,tkEol
  cp 10          ; LF
  jr z,tkEol
  cp 26          ; ^Z
  jr z,tkEol

; A zero at the window's end means the
; line ran past 255 bytes; elsewhere it,
; like other controls, is refused.

badCtrl:
  or a           ; a zero?
  jp nz,badByte
  push hl
  ld bc,(WEnd)
  or a           ; clear borrow
  sbc hl,bc      ; at the window's end?
  pop hl
  jp z,longLine
  jp badByte

; The line's end, A its byte: check its
; length, finish its header, and step
; past CR, LF or CR LF. A ^Z stays, to
; end the text.

tkEol:
  xor a
  ld (de),a      ; the line's end
  inc de
  ld a,(hl)      ; its end byte again
  push hl        ; the end byte
  push af
  ld bc,(LStart)
  or a           ; clear borrow
  sbc hl,bc      ; the line's length
  ld a,h
  or a           ; past 255?
  jp nz,longLine
  ld hl,(PEnd)
  ex de,hl       ; HL = tokens' end
  push hl
  or a           ; clear borrow
  sbc hl,de      ; the line's size
  ex de,hl       ; DE = it, HL = PEnd
  ld (hl),e
  inc hl
  ld (hl),d      ; in the header
  pop hl
  ld (PEnd),hl   ; the next line's
  ld hl,(NLines)
  inc hl         ; one more line
  ld (NLines),hl
  pop af
  pop hl         ; the end byte

; Step past the line's end, A its byte.

tkBlank:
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

tkStr:
  inc hl         ; past the quote
  ld a,BZSTR
  ld (de),a      ; the marker
  inc de
  push de        ; its length's place
  inc de
  ld c,0         ; the length so far

tkSLoop:
  ld a,(hl)
  cp 34          ; the closing quote
  jr z,tkSClose
  cp 32          ; a control byte
  jr c,tkSend    ; ends it
  or a           ; from 80h?
  jp m,badByte
  ld (de),a      ; a string byte
  inc de
  inc hl
  inc c          ; one more
  jr tkSLoop

tkSClose:
  inc hl         ; past the quote

tkSend:
  ex (sp),hl     ; HL = the place
  ld (hl),c      ; the length
  pop hl         ; the source
  jp tkLoop

; REM: the rest of the line goes, but
; its bytes must still be ASCII.

tkRem:
  ld a,(hl)
  cp 32          ; a control byte:
  jp c,tkCtrl    ; the line's end
  or a           ; from 80h?
  jp m,badByte
  inc hl         ; dropped
  jr tkRem

; DATA: its token, then 0Bh, a length
; and its items as written, up to a
; colon outside quotes or the line's
; end. READ takes the items apart.

tkData:
  call tkDFirst  ; the first DATA?
  ld (de),a      ; the DATA token
  inc de
  ld a,BZDATA
  ld (de),a      ; the marker
  inc de
  push de        ; its length's place
  inc de
  ld bc,0        ; C length, B quotes

tkDLoop:
  ld a,(hl)
  cp 32          ; a control byte
  jr c,tkDEnd    ; ends it
  or a           ; from 80h?
  jp m,badByte
  cp 34          ; a quote flips
  jr nz,tkDColon
  inc b          ; quoting
  jr tkDKeep

tkDColon:
  cp ':'         ; a colon outside
  jr nz,tkDKeep  ; quotes ends DATA
  bit 0,b
  jr z,tkDEnd

tkDKeep:
  ld (de),a      ; an item byte
  inc de
  inc hl
  inc c          ; one more
  jr tkDLoop

tkDEnd:
  ex (sp),hl     ; HL = the place
  ld (hl),c      ; the length
  pop hl         ; the source
  jp tkLoop

; FN, then its name as kind 6.

tkFn:
  call tkMath    ; FN needs the tail
  ld (de),a      ; the FN token
  inc de

tkFnSp:
  ld a,(hl)
  cp 32          ; spaces before it
  jr z,tkFnSkip
  cp 9           ; or tabs
  jr nz,tkFName

tkFnSkip:
  inc hl
  jr tkFnSp

tkFName:
  cp 'a'         ; fold lower case
  jr c,tkFnUp
  cp 'z'+1
  jr nc,tkFnUp
  sub 32

tkFnUp:
  cp 'A'         ; a letter?
  jp c,cvBad
  cp 'Z'+1
  jp nc,cvBad
  ld c,6         ; a function

; A name, its first letter in A, upper
; case, at HL. C is 6 for FN's, else 0.
; Only two characters count, spaces in
; it are skipped, and it ends at a
; keyword, as crunch and NAMEKEY have
; it. Then $ or %, and ( for an array.

tkName:
  ld (CvOut),de  ; the writer
  ld e,a         ; the first
  ld d,0         ; no second yet
  call tkCName   ; 7 for CALL's
  ld (FKind),a   ; 6 for FN
  inc hl

tkNLoop:
  ld a,(hl)
  cp 32          ; spaces in it go
  jr z,tkNSkip
  cp 9
  jr z,tkNSkip
  cp '0'         ; below the digits
  jr c,tkNEnd
  cp '9'+1       ; a digit
  jr c,tkNChar
  cp 'a'         ; fold lower case
  jr c,tkNUp
  cp 'z'+1
  jr nc,tkNEnd
  sub 32

tkNUp:
  cp 'A'         ; a letter?
  jr c,tkNEnd
  cp 'Z'+1
  jr nc,tkNEnd
  push de        ; the key
  push af
  push hl        ; kWord moves it
  call kwMay     ; a keyword here?
  jr z,tkNoKw
  call kWord     ; one begins?
  jr c,tkNoKw
  pop hl         ; at the keyword
  pop af
  pop de         ; the key
  jr tkNEnd      ; the name ends

tkNoKw:
  pop hl         ; the letter's place
  pop af         ; the letter
  pop de         ; the key

tkNChar:
  inc d
  dec d          ; a second yet?
  jr nz,tkNSkip
  ld d,a         ; the second

tkNSkip:
  inc hl         ; the next byte
  jr tkNLoop

; Its suffix and kind, then the slot.

tkNEnd:
  ld a,(FKind)
  or a           ; FN's name?
  jr nz,tkNSlot
  ld a,(hl)
  ld c,2         ; a string
  cp '$'
  jr z,tkNsuf
  dec c          ; an integer
  cp '%'
  jr z,tkNsuf
  push hl        ; the default kind
  ld a,e
  sub 'A'
  ld l,a         ; its letter
  ld h,0
  ld bc,DefTab
  add hl,bc      ; its letter's entry
  ld c,(hl)
  pop hl
  dec hl         ; no suffix to pass

tkNsuf:
  inc hl         ; past the suffix

tkNsp:
  ld a,(hl)
  cp 32          ; spaces after it
  jr z,tkNSpI
  cp 9           ; or tabs
  jr nz,tkNArr

tkNSpI:
  inc hl
  jr tkNsp

tkNArr:
  cp '('         ; an array?
  ld a,c         ; the kind
  jr nz,tkNKind
  add a,3        ; kinds 3 to 5

tkNKind:
  ld (FKind),a

; Write the marker for the kind and the
; name's slot.

tkNSlot:
  call tkReg     ; a CALL register?
  jp z,tkLoop
  push hl        ; the source
  call bzTFind   ; A = its slot
  ld b,a
  ld a,(FKind)
  cp 7           ; a call name is
  jr nz,tkNMark  ; marked as FN's
  dec a

tkNMark:
  inc a          ; the marker, 1 to 7
  ld de,(CvOut)
  ld (de),a
  inc de
  ld a,b         ; the slot
  ld (de),a
  inc de
  pop hl         ; the source
  jp tkLoop

; A number. A whole one up to 32767
; becomes 08h and a word. Any other, one
; with a point or an exponent or larger,
; is kept as written after 0Ch and a
; length. Spaces among the digits are
; skipped, as BASIC does. An E that
; begins a keyword, such as ELSE, ends
; it, as crunch has it.

tkNum:
  ld (CvOut),de  ; the writer
  ld (NStart),hl
  ld de,0        ; the value so far

tkNLp:
  ld a,(hl)
  cp 32          ; spaces among the
  jr z,tkNspc    ; digits are skipped
  cp 9
  jr z,tkNspc
  sub '0'
  cp 10          ; a digit?
  jr nc,tkNDone
  push hl
  ld h,d
  ld l,e         ; the value so far
  add hl,hl      ; times two
  jr c,tkNBig
  add hl,hl      ; times four
  jr c,tkNBig
  add hl,de      ; times five
  jr c,tkNBig
  add hl,hl      ; times ten
  jr c,tkNBig
  ld e,a
  ld d,0         ; plus the digit
  add hl,de
  jr c,tkNBig
  ex de,hl       ; DE = the value
  pop hl

tkNspc:
  inc hl         ; the next byte
  jr tkNLp

tkNBig:
  pop hl         ; past 65535
  jr tkNText

; The digits end: a point, an exponent
; or a value past 32767 keeps the text.

tkNDone:
  ld a,(hl)
  cp '.'         ; a point
  jr z,tkNText
  call tkIsE     ; an exponent?
  jr z,tkNText
  bit 7,d        ; past 32767?
  jr nz,tkNText
  push hl        ; the source
  ld hl,(CvOut)
  ld (hl),BZINT  ; the marker
  inc hl
  ld (hl),e      ; the value
  inc hl
  ld (hl),d
  inc hl
  ex de,hl       ; DE writes on
  pop hl         ; the source
  jp tkLoop

; Keep the number as written, from its
; start.

tkNText:
  ld hl,(NStart)
  ld de,(CvOut)
  ld a,BZNUM
  ld (de),a      ; the marker
  inc de
  ld (LenPl),de  ; its length's place
  inc de
  ld c,0         ; the length so far
  ld b,c         ; no point or E yet

; Copy the number's text: digits and
; spaces, one point before any E, and
; one E with an optional sign.

tkTLoop:
  ld a,(hl)
  cp 32          ; a space
  jr z,tkTKeep
  cp '0'
  jr c,tkTPoint
  cp '9'+1       ; a digit
  jr c,tkTKeep
  call tkIsE     ; an exponent?
  jr nz,tkTDone
  bit 1,b        ; one already?
  jr nz,tkTDone
  set 1,b        ; the E
  ld a,'E'
  ld (de),a      ; written folded
  inc de
  inc hl
  inc c          ; one more
  ld a,(hl)
  cp '+'         ; its sign
  jr z,tkTKeep
  cp '-'
  jr z,tkTKeep
  jr tkTLoop

tkTPoint:
  cp '.'         ; a point?
  jr nz,tkTDone
  ld a,b
  or a           ; after a point or E?
  jr nz,tkTDone
  set 0,b        ; the point
  ld a,'.'

tkTKeep:
  ld (de),a      ; kept
  inc de
  inc hl
  inc c          ; one more
  jr tkTLoop

; Four bytes at least, zeros put in
; front, so the value can be written
; over the text when it is first worked
; out: 0Eh, the length, the f32 and the
; rest of the text.

tkTDone:
  ld a,c
  cp 4           ; four bytes yet?
  jr nc,tkTLen
  push hl        ; the source
  push bc
  ld b,0         ; BC = the length
  ld h,d
  ld l,e
  dec hl         ; the last byte
  push de        ; the end
  lddr           ; one place on
  ld a,'0'
  ld (de),a      ; a zero in front
  pop de
  inc de         ; the end moves on
  pop bc
  inc c          ; one longer
  pop hl
  jr tkTDone

tkTLen:
  push hl        ; the source
  ld hl,(LenPl)
  ld (hl),c      ; the length
  pop hl
  jp tkLoop

; Return Z when the byte at HL is E or
; e and no keyword begins there, so it
; is an exponent. BC, DE and HL
; survive; A changes.

tkIsE:
  ld a,(hl)
  cp 'e'         ; fold lower case
  jr nz,tkIe1
  ld a,'E'

tkIe1:
  cp 'E'
  ret nz         ; not an E
  push bc
  push de
  push hl
  call kwMay     ; can one begin?
  jr z,tkIeNo
  call kWord     ; does one?
  jr c,tkIExp    ; no: an exponent
  or $FF         ; a keyword: NZ
  jr tkIeNo

tkIExp:
  xor a          ; Z: an exponent

tkIeNo:
  pop hl
  pop de
  pop bc
  ret

; &H and hex digits: the value as a
; signed word, as crunch has it, a
; negative one after a D0h mark. A
; point after it makes it a number as
; written, its digits then the rest. An
; & with no H is copied.

tkHex:
  inc hl         ; past the &
  ld a,(hl)
  cp 'h'
  jr z,thVal     ; an H or h
  cp 'H'
  jr z,thVal
  ld a,'&'       ; the & alone
  ld (de),a
  inc de
  jp tkLoop

thVal:
  inc hl         ; the first digit
  ld (CvOut),de  ; the writer
  ld de,0        ; the value so far

thDigit:
  ld a,(hl)
  cp 'a'         ; fold lower case
  jr c,thUp
  sub 32

thUp:
  sub '0'
  jr c,thDone    ; below the digits
  cp 10          ; 0 to 9
  jr c,thAdd
  sub 7          ; A follows 9
  cp 10          ; between 9 and A?
  jr c,thDone
  cp 16          ; past F?
  jr nc,thDone

thAdd:
  ex de,hl       ; HL = the value
  add hl,hl      ; up four bits
  add hl,hl
  add hl,hl
  add hl,hl
  or l           ; the digit in
  ld l,a
  ex de,hl
  inc hl         ; the next digit
  jr thDigit

; A negative word gets the mark and
; keeps its size.

thDone:
  bit 7,d        ; negative?
  jr z,thPos
  push hl
  ld hl,(CvOut)
  ld (hl),$D0    ; the mark
  inc hl
  ld (CvOut),hl
  pop hl
  xor a
  sub e          ; DE = its size
  ld e,a
  sbc a,a        ; the borrow
  sub d
  ld d,a

thPos:
  ld a,(hl)
  cp '.'         ; a point follows?
  jr z,thText
  bit 7,d        ; 32768?
  jr nz,thText
  push hl        ; the source
  ld hl,(CvOut)
  ld (hl),BZINT  ; the marker
  inc hl
  ld (hl),e      ; the value
  inc hl
  ld (hl),d
  inc hl
  ex de,hl       ; DE writes on
  pop hl         ; the source
  jp tkLoop

; As written: the value's digits, then
; the rest of the number.

thText:
  push hl        ; the source
  ld hl,(CvOut)
  ld (hl),BZNUM  ; the marker
  inc hl
  ld (LenPl),hl  ; its length's place
  inc hl
  ex de,hl       ; HL = value, DE writes
  call wDec      ; its digits, C many
  pop hl         ; the source
  ld b,0         ; no point or E yet
  jp tkTLoop

; Return Z when nothing but spaces and
; tabs lies between HL and the line's
; end, so the line has no body. AF
; changes.

blBody:
  push hl

blbLoop:
  ld a,(hl)
  inc hl
  cp 32          ; a space
  jr z,blbLoop
  cp 9           ; or a tab
  jr z,blbLoop
  pop hl
  cp 32          ; a control: the end
  jr nc,blbText
  xor a          ; Z: no body
  ret

blbText:
  or a           ; NZ: text follows
  ret

; Find the slot of the name with key E,
; D and kind FKind, adding it if new.
; The hash page holds slot plus one, or
; zero for an empty entry, probed in
; order from the name's hash. Returns
; the slot in A. BC, DE and HL change.

bzTFind:
  ld a,d         ; the second
  add a,a        ; twice
  add a,d        ; three times
  xor e          ; with the first
  ld b,a
  ld a,(FKind)
  rrca           ; kind times 32
  rrca
  rrca
  add a,b        ; the hash
  ld c,a         ; C = the entry

bzTProbe:
  ld l,c
  ld h,0
  push de
  ld de,DWORK    ; the table
  add hl,de      ; its entry
  pop de
  ld a,(hl)      ; slot plus one
  or a           ; an empty entry?
  jr z,bzTNew
  dec a          ; the slot there
  push bc
  push hl
  call bzTName   ; HL = its name
  ld a,(hl)
  cp e           ; the same first?
  jr nz,bzTNext
  inc hl
  ld a,(hl)
  cp d           ; the same second?
  jr nz,bzTNext
  inc hl
  ld a,(FKind)
  cp (hl)        ; the same kind?
  jr nz,bzTNext
  pop hl
  pop bc
  ld a,(hl)      ; slot plus one
  dec a          ; found: its slot
  ret

bzTNext:
  pop hl         ; the entry
  pop bc
  inc c          ; the next,
  jr bzTProbe    ; round the table

; A new name: the next slot, unless all
; 255 are taken.

bzTNew:
  ld a,(NSlots)
  cp 255         ; full?
  jp z,noMem
  inc a          ; slot plus one
  ld (hl),a
  ld (NSlots),a  ; one more used
  dec a          ; the slot
  push af
  call bzTName   ; HL = its name
  ld (MemTop),hl
  push de
  push hl
  ld hl,(LResv)  ; this line's worst
  pop de
  push de
  ex de,hl       ; HL = the bottom
  or a           ; clear borrow
  sbc hl,de      ; still above?
  pop hl
  pop de
  jp c,noMem
  ld (hl),e      ; the first
  inc hl
  ld (hl),d      ; the second
  inc hl
  ld a,(FKind)
  ld (hl),a      ; the kind
  pop af         ; the slot
  ret

; HL = the name for slot A, four bytes
; each down from NameBase. BC changes.

bzTName:
  ld l,a
  ld h,0         ; the slot
  inc hl         ; slot plus one
  add hl,hl      ; times four
  add hl,hl
  ld b,h
  ld c,l
  ld hl,(NameBase)
  or a           ; clear borrow
  sbc hl,bc      ; its name
  ret

; Load errors: print and end.

noNumber:
  ld de,MsgNum
  jp fail        ; print and end

order:
  ld de,MsgOrd
  jp fail        ; print and end

noMem:
  ld de,MsgMem
  jp fail        ; print and end

MsgNum:   DB    "Line number expected"
          DB    13,10,"$"
MsgOrd:   DB    "Line numbers must"
          DB    " ascend",13,10,"$"
MsgMem:   DB    "Out of memory"
          DB    13,10,"$"
DefTab:   DS    26
LastNo:   DW    0
LStart:   DW    0
NStart:   DW    0
CvOut:    DW    0
LenPl:    DW    0
FKind:    DB    0
NSlots:   DB    0
NameBase: DW    0
MemTop:   DW    0
LResv:    DW    0
