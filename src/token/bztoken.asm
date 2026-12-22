; One source line becomes a tokenised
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
;   0Ah, length and up to two bytes
;     or a pointer for longer text
;   83h, DATA length and pointer
;   0Ch, a length and bytes: any other
;     number as written, read when run
;   DEF and 18 bytes for FN or CALL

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
BZNUM     EQU   $0C
BZF32     EQU   $0E

; At each Run the source stays below
; the tokens. Four-byte name entries
; grow down from the TPA ceiling, then
; give way to strings during execution.

bzLine:
  xor a          ; no CALL yet
  ld (CallMd),a

  call tdSpace
blNumber:
  cp 32          ; no text
  jp c,pkRaw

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
  jp nc,pkRaw
  ld a,c
  ld c,1         ; a digit seen
  call mulDigit
blDSkip:
  inc hl
  jr blDigit

blnEnd:
  ld a,c
  or a           ; no digit?
  jp z,pkRaw
  push hl        ; the body
blFirst:
  ld a,(hl)
  cp 32
  jp c,pkRaw     ; none: SYNTAX
  ld hl,(PkBody)
  ld (hl),e      ; the line number
  inc hl
  ld (hl),d
  inc hl
  ex de,hl       ; DE writes tokens
  pop hl         ; the body

; Walk the body, writing each token at
; DE, to the line's end.

  ld (PkAt),de
tkLoop:
  call pObserve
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
  ld a,(hl)
  cp 32
  jr z,tkSkip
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
  ld c,$AE       ; the ^ token
  jr tkOp

tkTop:
  or a           ; from 80h?
  jp m,pkRaw
  jr tkCopy      ; { | } ~ and DEL

; A letter, upper case in A: a keyword,
; if one begins here, or a name.

tkAlpha:
  push af        ; the letter
  push de        ; kWord uses DE
  call kWord     ; A = its token
  pop de
  jr c,tkNameA   ; none does
  pop bc         ; drop the letter
  cp $83         ; DATA
  jr z,tkData
  cp $8F         ; REM
  jr z,tkRem
  cp $A5         ; FN
  jp z,tkFn
  cp $96         ; DEF: DEFINT and
  call z,tkDefTy
  jp z,tkLoop
  cp $CC
  call z,tkNoCall
  cp $D8
  call z,tkIsCall
  ld (de),a      ; the keyword
  inc de
  cp $96
  jp nz,tkLoop
  ld b,18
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

; Open normalises LF and CR LF to CR.
; The editor also accepts tabs.

tkCtrl:
  cp 9           ; a tab
  jr z,tkSkip

; edToken checked the source length
; before scanning. Finish the token
; header with its size including zero.

tkEol:
  call pkLast
  xor a
  ld (de),a
  inc de
  ld (PkTail),de
  ret

; Keep short strings inline. Longer
; strings and DATA share the original
; text until control returns to Edit.
; Save the start while HL scans.

tkStr:
  inc hl
  push hl
  ld c,0
tkSLoop:
  ld a,(hl)
  cp 34          ; the closing quote
  jr z,tkSClose
  cp 32          ; a control byte
  jp c,pkRaw
  or a           ; from 80h?
  jp m,pkRaw
  inc hl
  inc c          ; one more
  jr tkSLoop

tkSClose:
  inc hl         ; past the quote

tkSend:
  ld a,BZSTR
  ld (de),a
  inc de
  ld a,c
tkRef:
  ld (de),a
  inc de
  ex (sp),hl     ; first character
  ld b,0
  or a
  jr z,tkAfter
  ldir
tkAfter:
  pop hl         ; after the literal
  jp tkLoop

; REM: the rest of the line goes, but
; its bytes must still be ASCII.

tkRem:
  ld (de),a
  inc de
pkRem:
  ld a,(hl)
  cp 13
  jr z,tkEol
  ld (de),a
  inc de
  inc hl
  jr pkRem

; Quotes protect embedded colons.
tkData:
  push hl        ; start of items
  ld bc,0        ; C length, B quotes
tkDLoop:
  ld a,(hl)
  cp 32          ; a control byte
  jr c,tkDEnd    ; ends it
  or a           ; from 80h?
  jp m,pkRaw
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
  inc hl
  inc c
  jr tkDLoop

tkDEnd:
  bit 0,b
  jp nz,pkRaw
  ld a,$83
  ld (de),a
  inc de
  ld a,c
  jp tkRef

; FN, then its name as kind 6.

tkFn:
  ld (de),a      ; the FN token
  inc de

  call tdSpace
  call upper
tkFnUp:
  cp 'A'         ; a letter?
  jp c,pkRaw
  cp 'Z'+1
  jp nc,pkRaw
  ld c,6         ; a function

; A name, its first letter in A, upper
; case, at HL. C is 6 for FN's, else 0.
; Only two characters count, spaces in
; it are skipped, and it ends at a
; keyword, as crunch and NAMEKEY have
; it. Then $ or %, and ( for an array.

tkName:
  ld (PkName),hl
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
  call upper
tkNUp:
  cp 'A'         ; a letter?
  jr c,tkNEnd
  cp 'Z'+1
  jr nc,tkNEnd
  push de        ; the key
  push af
  push hl        ; kWord moves it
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

  call tdSpace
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
  call pkTrim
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
  ld c,a
  ld a,d
  cp $19         ; another digit too big
  jr nc,tkNText
  ld a,c
  call mulDigit
tkNspc:
  inc hl         ; the next byte
  jr tkNLp

; The digits end: a point, an exponent
; or a value past 32767 keeps the text.

tkNDone:
  ld a,(hl)
  cp '.'         ; a point
  jr z,tkNText
  call tkIsE     ; an exponent?
  jr z,tkNText
  ld a,(PkDest)
  or a
  jp nz,pkInt
  bit 7,d        ; past 32767?
  jr nz,tkNText
  jp pkInt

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
  push hl        ; the source
  ld hl,(LenPl)
  ld (hl),c
  pop hl
  ld b,4
  jp tkBodyB

; Return Z when the byte at HL is E or
; e and no keyword begins there, so it
; is an exponent. BC, DE and HL
; survive; A changes.

tkIsE:
  ld a,(hl)
  and $DF
  cp 'E'
  ret nz         ; not an E
  push bc
  push de
  push hl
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
  and $DF        ; an H or h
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
  jp pkInt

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

bzTFind:
  ld hl,(Win)
  ld a,(NSlots)
  or a
  jr z,bzTNew
  ld b,a
  ld a,e
  ld e,b
  ld bc,-4
keyScan:
  add hl,bc
  cp (hl)
  jr z,keyMaybe
keyNext:
  dec e
  jr nz,keyScan
  ld e,a
  jr bzTNew
keyMaybe:
  inc hl
  ld a,(hl)
  cp d
  inc hl
  jr nz,keyMiss
  ld a,(FKind)
  xor (hl)
  and 7
  jr nz,keyMiss
  inc hl
  ld a,(hl)
  ret
keyMiss:
  dec hl
  dec hl
  ld a,(hl)
  jr keyNext
bzTNew:
  ld a,(NSlots)
  cp 255         ; full?
  jp z,pkFull
  inc a
  ld (NSlots),a  ; one more used
  dec hl
  dec hl
  dec hl
  dec hl
  ld (MemTop),hl
  push de
  push hl
  ld de,(LResv)
  or a           ; clear borrow
  sbc hl,de      ; still above?
  pop hl
  pop de
  jp c,pkFull
  ld (hl),e      ; the first
  inc hl
  ld (hl),d      ; the second
  inc hl
  ex de,hl
  ld hl,(PkName)
  ld a,(hl)
  and 32
  ld hl,FKind
  or (hl)
  ld (de),a
  and 7
  ex de,hl
  inc hl
  ld de,nNum
  cp 2
  jr nz,ownSlot
  inc de
ownSlot:
  ld a,(de)
  ld (hl),a
  inc a
  ld (de),a
  dec a
  ret
nNum      EQU   LoadTop+11
nStr      EQU   LoadTop+12

; Load errors: print and end.

DefTab    EQU   LoadTop+13
LastNo    EQU   LoadTop+39
NStart    EQU   LoadTop+43
CvOut     EQU   LoadTop+45
LenPl     EQU   LoadTop+47
FKind     EQU   LoadTop+49
NSlots    EQU   LoadTop+50
MemTop    EQU   LoadTop+51
LResv     EQU   LoadTop+53
