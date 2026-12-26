; A line of A bytes from the image, at
; the end.

imAdd:
  ld (AsLen),a
  ld hl,(PjLines)
  ld (EdFirst),hl
  ld hl,0
  ld (EdRemove),hl
  ld a,1
  ld (EdHas),a
  jp replace     ; metadata only

; A reference to symbol HL at ImOff.

imRef:
  ex de,hl
  ld a,(AsRefN)
  cp REFMAX
  ld a,3         ; More than 15.
  jp nc,asErr
  ld hl,AsRefs
  ld a,(AsRefN)
  inc a
  ld (AsRefN),a
  ld bc,REFSZ

.at:
  dec a
  jr z,.put
  add hl,bc
  jr .at

.put:
  ld a,(ImOff)
  ld (hl),a
  inc hl
  ld a,(ImK)     ; DW a word, DB a
  ld c,1         ; byte, code as the
  cp 2           ; field says.
  jr z,.field
  ld c,3
  dec a
  jr z,.field
  ld a,(ImFb)
  rrca
  rrca
  rrca
  rrca
  and 7
  ld c,a

.field:
  ld (hl),c
  inc hl
  xor a
  or c
  ld a,0
  jr nz,.placed
  ld a,(ImK)     ; Directive type.
  cp 6
  jr nz,.placed
  ld a,(ImFb)
  and 15
  cp 6           ; DS expression.
  jp nz,probeBad
  ld de,(ImCnt)  ; Full reserve.

.placed:
  ld (hl),a
  inc hl
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld de,(ImExtra)
  ld (hl),e
  inc hl
  ld (hl),d
  inc hl
  ld a,(ImFb)
  and 15
  ld (hl),a
  ret
ImExtra:  DW    0
ImText:   DB    0   ; Fixed text met.

; Import only. 1344 ordinals at 0100h
; end before the text and operator
; pages.

XText     EQU   $0C00
XOps      EQU   $0D00
XName     EQU   $0B80
XCode     EQU   $0E00
XOut:     DW    XCode
XSp:      DB    0
XStart:   DW    0

; HL length. Compile postfix from
; ordinary TBG expression text: the
; operators, literals and private names
; of TAS. LOW and HIGH become a mask,
; and a shift and a mask.

xCompile:
  ld de,(XOut)
  ld (XStart),de
  xor a
  call xEmit
  ld a,h
  or a
  jp nz,xBad
  ld a,l
  or a
  jp z,xBad
  ld b,l
  ld hl,XText

.copy:
  call sByte
  or a
  jp z,xBad
  ld (hl),a
  inc hl
  djnz .copy
  ld (hl),b
  ld hl,XText
  xor a
  ld (XSp),a

.value:
  call xSkip
  ld c,0         ; Left bracket.
  cp '('
  jr z,.prefix
  ld c,$7A       ; Complement.
  cp '~'
  jr z,.prefix
  inc c
  cp '-'
  jr z,.prefix
  inc c
  cp '+'
  jr z,.prefix
  ld b,2
  cp '%'
  jr z,.radix
  cp $27
  jr z,.char
  cp '$'
  jr nz,.atom
  ld a,(hl)      ; A digit makes it
  call xDigit    ; hexadecimal.
  ld b,16
  jr c,.radix
  xor a          ; Location.
  ld (XFixed),a
  call xEmit
  jr .after

.prefix:
  call xPush
  jr .value

.char:
  call xChar
  jr .literal

.atom:
  dec hl
  cp '9'+1
  jr nc,.name
  cp '.'
  jr z,.name
  ld b,10

.radix:
  call xNumber

.literal:
  ld a,1
  call xWord
  jr .after

.name:
  ld c,1
  ld de,XLow
  call xFunc
  jr z,.prefix
  inc c
  ld de,XHigh
  call xFunc
  jr z,.prefix
  call xSymbol

.after:
  call xSkip
  or a
  jr z,.end
  cp ')'
  jr z,.close
  ld de,XBin
  ld b,10

.find:
  ex de,hl
  cp (hl)
  inc hl
  ld c,(hl)
  inc hl
  ex de,hl
  jr z,.found
  djnz .find
  jr xBad

.found:
  ld b,a         ; << and >> double.
  and $FD
  cp '<'
  jr nz,.binary
  ld a,b
  cp (hl)
  jr nz,xBad
  inc hl

.binary:
  call xDrain
  call xPush
  jp .value

.close:
  ld c,$10
  call xDrain
  ld a,(XSp)
  or a
  jr z,xBad
  dec a
  ld (XSp),a
  ld e,a
  ld d,XOps/256
  ld a,(de)      ; 1 LOW, 2 HIGH.
  or a
  jr z,.after
  dec a
  jr z,.low
  ld e,8
  ld a,7         ; >>
  call .byte

.low:
  ld e,255
  ld a,8         ; &
  call .byte
  jr .after

; The literal E, then operator A.

.byte:
  ld d,0
  push af
  ld a,1
  call xWord
  pop af
  jp xEmit

.end:
  ld c,$10
  call xDrain
  ld a,(XSp)
  or a
  jr nz,xBad
  ld hl,(XOut)
  ld de,(XStart)
  sbc hl,de
  dec hl
  ld a,h
  or a
  jr nz,xBad
  ld a,l
  ld (de),a
  ret

xBad:
  ld a,E_EXPR
  jp asErr

XFixed:   DB    0   ; 0 if it holds $
XLow:     DB    "LOW",0
XHigh:    DB    "HIGH",0

; Each operator, then its level and
; opcode in a nibble each.

XBin:     DB    '|',$19,'^',$2F
  DB '&',$38,'<',$4E,'>',$47
  DB '+',$53,'-',$54,'*',$65
  DB '/',$66,'%',$6D

; A the next character past any blanks.

xSkip:
  ld a,(hl)
  inc hl
  cp ' '
  jr z,xSkip
  ret

; Z if the text at HL is the word at DE
; and a bracket, which HL then passes.
; Else keeps HL. Keeps C.

xFunc:
  push hl

.char:
  ld a,(de)
  inc de
  or a
  jr z,.end
  cp (hl)
  inc hl
  jr z,.char
  pop hl
  ret

.end:
  call xSkip
  cp '('
  pop de
  ret z
  ex de,hl
  ret

; DE the number at HL in base B.

xNumber:
  ld c,b
  ld de,0

.next:
  ld a,(hl)
  call xDigit
  ret nc
  cp c
  ret nc
  inc hl
  push hl
  ld hl,0
  ld b,c

.times:
  add hl,de
  jr c,xBad
  djnz .times
  ld e,a
  ld d,b
  add hl,de
  jr c,xBad
  ex de,hl
  pop hl
  jr .next

; A the digit of character A, and carry
; if it is one, to F.

xDigit:
  sub '0'
  cp 10
  ret c
  sub 'A'-'0'
  cp 6
  ret nc
  add a,10
  scf
  ret

; DE the character at HL, which passes
; its closing apostrophe.

xChar:
  ld d,0
  call .byte
  ld e,a
  cp $5C         ; Backslash.
  jr nz,.close
  call .byte
  ld e,a
  cp 'x'
  jr z,.hex
  ld c,13
  cp 'r'
  jr z,.got
  ld c,10
  cp 'n'
  jr z,.got
  dec c
  cp 't'
  jr z,.got
  ld c,d
  cp '0'
  jr nz,.close   ; Itself.

.got:
  ld e,c

.close:
  call .byte
  cp $27
  ret z

.bad:
  jp xBad

.hex:
  ld b,16
  call xNumber
  jr .close

.byte:
  ld a,(hl)
  inc hl
  or a
  ret nz
  jr .bad

; C carries precedence and opcode.

xPush:
  ld a,(XSp)
  ld e,a
  ld d,XOps/256
  inc a
  jp z,xBad
  ld (XSp),a
  ld a,c
  ld (de),a
  ret

xDrain:
  ld a,(XSp)
  or a
  ret z
  dec a
  ld e,a
  ld d,XOps/256
  ld a,c
  and $F0
  ld b,a
  ld a,(de)
  cp b
  ret c
  and 15
  call xEmit
  ld a,e
  ld (XSp),a
  jr xDrain

; Search existing slots only. Compare
; the mapped global's original spelling
; to exclude generated aliases.

xSymbol:
  ld a,(hl)
  cp '.'         ; Carry: private.
  jr nz,.global
  inc hl
  scf

.global:
  push af
  ld de,XName
  ld b,8

.char:
  ld a,(hl)
  cp 'a'
  jr c,.case
  cp 'z'+1
  jr nc,.case
  sub 32

.case:
  call nmChar
  jr c,.pad
  ld (de),a
  inc de
  inc hl
  djnz .char
  jr .find

.pad:
  ld a,' '

.fill:
  ld (de),a
  inc de
  djnz .fill

.find:
  pop af
  push hl
  jr c,.private
  ld a,ED_FIND
  ld (VwEd),a
  ld de,XName
  call intern
  ld a,0
  ld (VwEd),a
  jr c,.every
  ex de,hl
  ld hl,(ImMap)
  ld bc,(NmN)

.scan:
  ld a,b
  or c
  jr z,.every
  dec bc
  ld a,(hl)
  inc hl
  cp e
  ld a,(hl)
  inc hl
  jr nz,.scan
  cp d
  jr nz,.scan
  ld hl,(NmN)
  or a
  sbc hl,bc
  dec hl
  ld de,(NmFirst)
  call xSame
  jr z,.got

; Renamed, or the slot is another's:
; every global by its spelling.
; A private is one of its scope, whose
; first is ImPb, and follows the globals
; in the map.

.private:
  ld hl,(ImPb)

.one:
  ld de,(PvN)
  or a
  sbc hl,de
  jp nc,xBad
  add hl,de
  ld de,(PvFirst)
  call xSame
  inc hl
  jr nz,.one
  dec hl
  ld de,(NmN)
  add hl,de
  jr .got

.every:
  ld hl,0

.each:
  ld de,(NmN)
  or a
  sbc hl,de
  jp nc,xBad
  add hl,de
  ld de,(NmFirst)
  call xSame
  jr z,.got
  inc hl
  jr .each

.got:
  ex de,hl
  pop hl
  ld a,2

xWord:
  call xEmit
  ld a,e
  call xEmit
  ld a,d

xEmit:
  push hl
  ld hl,(XOut)
  push de
  ld de,Batch
  or a
  sbc hl,de
  jp nc,xBad
  add hl,de
  pop de
  ld (hl),a
  inc hl
  ld (XOut),hl
  pop hl
  ret

; Z if name HL of the section at DE is
; spelled as XName. Keeps HL.

xSame:
  push hl
  call ent
  ld de,XName
  ld b,8

.char:
  ld a,(hl)
  or a
  jr nz,.match
  ld a,' '

.match:
  ld c,a
  ld a,(de)
  cp c
  jr nz,.out
  inc hl
  inc de
  djnz .char

.out:
  pop hl
  ret

; HL the symbol for name HL of NAME.TBG,
; a private one of the scope at ImPb if
; carry; made and renamed if new.

imName:
  ld de,(NmFirst)
  ld bc,0
  jr c,.priv
  push de
  ld de,(NmN)
  jr .bound

.priv:
  ld de,(ImPb)
  add hl,de
  ld a,7
  jp c,asErr
  ld de,(PvFirst)
  ld bc,(NmN)

.got:
  push de
  ld de,(PvN)

.bound:
  or a
  sbc hl,de
  ld a,7
  jp nc,asErr
  add hl,de
  pop de
  ld (ImX),hl    ; Its entry,
  ld (ImF),de    ; its section,
  add hl,bc      ; its word.
  push hl
  add hl,hl
  ld de,(ImMap)
  add hl,de
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,d
  and e
  inc a
  ex de,hl
  pop de
  ret nz
  push de
  ld hl,(ImX)
  ld de,(ImF)
  call ent
  call nmTake
  call imRen
  ex de,hl
  pop hl

; Word HL of the map to DE; HL left DE.

mapSet:
  add hl,hl
  ld bc,(ImMap)
  add hl,bc
  ld (hl),e
  inc hl
  ld (hl),d
  ex de,hl
  or a
  ret

; The name at AsDefN, renamed: a digit
; first gets _ before it, a name of hex
; digits alone gets _ after it, then a
; number from 1 is added until the name
; is one the Editor holds and no symbol
; has; cut to 8 characters before what
; is added. HL its symbol, made.

imRen:
  call rich
  call nmHex     ; Hex alone?
  ld a,0
  jr nz,.hexed
  ld a,'_'

.hexed:
  ld (RnHex),a
  ld hl,RnBase
  ld b,10

.blank:
  ld (hl),' '
  inc hl
  djnz .blank
  ld hl,AsDefN
  ld de,RnBase
  ld a,(hl)
  sub '0'
  cp 10
  jr nc,.copy
  ld a,'_'
  ld (de),a
  inc de
  xor a          ; Not hex then.
  ld (RnHex),a

.copy:
  ld bc,8
  ldir
  xor a
  ld (RnI),a

.try:
  ld hl,AsDefN   ; The suffix, at
  ld b,8         ; RnSuf, C long.

.clear:
  ld (hl),' '
  inc hl
  djnz .clear
  ld hl,RnSuf
  ld c,0
  ld a,(RnHex)
  or a
  jr z,.number
  ld (hl),a
  inc hl
  inc c

.number:
  ld a,(RnI)
  or a
  jr z,.cut
  cp 10
  jr c,.unit
  ld b,'0'

.tens:
  inc b
  sub 10
  cp 10
  jr nc,.tens
  ld (hl),b
  inc hl
  inc c

.unit:
  add a,'0'
  ld (hl),a
  inc c

.cut:
  ld a,8         ; 8 less the suffix,
  sub c          ; from the base.
  ld b,a
  ld hl,RnBase
  ld de,AsDefN

.base:
  ld a,(hl)
  cp ' '
  jr z,.based
  ld (de),a
  inc hl
  inc de
  djnz .base

.based:
  ld hl,RnSuf
  ld b,0
  ld a,c
  or a
  jr z,.made
  ldir

.made:
  call nmOk
  jr nz,.again
  ld a,ED_FIND   ; Not a symbol yet?
  ld (VwEd),a
  ld de,AsDefN
  call intern
  ld a,0
  ld (VwEd),a
  jr nc,.again
  ld de,AsDefN
  jp intern

.again:
  ld hl,RnI
  inc (hl)
  ld a,(hl)
  cp 100
  jr c,.try
  ld a,1
  jp asErr

; Copy the 8-byte name at HL to AsDefN,
; zeros as blanks.

nmTake:
  ld de,AsDefN
  ld b,8

.char:
  ld a,(hl)
  or a
  jr nz,.put
  ld a,' '

.put:
  ld (de),a
  inc hl
  inc de
  djnz .char
  ret

; Z if the Editor holds the name at
; AsDefN as it is: a letter or _ first,
; then letters, digits and _; not hex
; digits alone, and not a register or a
; condition.

nmOk:
  ld hl,AsDefN
  ld a,(hl)
  call nmStart
  jr c,.no
  ld b,8

.char:
  ld a,(hl)
  cp ' '
  jr z,.end
  call nmChar
  jr c,.no
  inc hl
  djnz .char

.end:
  call nmHex
  jr z,.no
  ld a,(AsDefN+2)
  cp ' '
  jr nz,.yes     ; Longer than any.
  ld de,(AsDefN)
  ld hl,KwTab
  ld b,KWN

.kw:
  ld a,(hl)
  inc hl
  cp e
  jr nz,.kwNext
  ld a,(hl)
  cp d
  jr z,.no

.kwNext:
  inc hl
  djnz .kw

.yes:
  xor a
  ret

.no:
  or 1
  ret

KwTab:    DB    "A B C D E H L I R Z P"
          DB    " M "
          DB    "BCDEHLSPAFIXIYNZNCPOPE"
KWN       EQU   23

; HL the entry, in NmRec, of entry HL of
; the section at record DE: 8 a record.

ent:
  ld a,l
  and 7
  push af
  srl h
  rr l
  srl h
  rr l
  srl h
  rr l
  add hl,de
  ld de,(NmTag)
  or a
  sbc hl,de
  add hl,de
  jr z,.have
  ld (NmTag),hl
  ld de,TbFcb
  ld bc,NmRec
  call recRead
  ld a,7         ; Not read.
  jp c,asErr

.have:
  pop af
  add a,a
  add a,a
  add a,a
  add a,a
  ld l,a
  ld h,0
  ld de,NmRec
  add hl,de
  ret

; A reference in a record: HL its
; number, carry if private.

sRef:
  call sWord
  ld a,h
  and $C0
  call nz,rich
  bit 6,h
  call nz,sByte  ; Its case.
  ld a,h
  rlca
  push af
  and $7E
  rrca
  ld h,a
  pop af
  ret

; A count: a byte, or 255 and a word.
; HL.

sCount:
  call sByte
  ld l,a
  ld h,0
  inc a
  ret nz

; A word of the statements. HL.

sWord:
  call sByte
  ld l,a
  call sByte
  ld h,a
  ret

; Skip to the record's end, SEnd.

sSkip:
  ld hl,(SEnd)
  ld de,(SPos)
  or a
  sbc hl,de
  ret z

; Skip HL bytes.

sSkipN:
  ld a,h
  or l
  ret z
  call sByte
  dec hl
  jr sSkipN

; A the next byte of the statements.
; Keeps BC, DE and HL.

sByte:
  push bc
  push de
  push hl
  ld hl,(SPos)
  ld de,(SEnd)
  or a
  sbc hl,de
  ld a,7
  jp nc,asErr
  ld hl,(StLen)
  ld a,h
  or l
  jr nz,.byte
  ld a,(StHigh)
  sub 1
  ld (StHigh),a
  ld a,7
  jp c,asErr

.byte:
  dec hl
  ld (StLen),hl
  ld a,(SLeft)
  or a
  jr nz,.have
  ld hl,(SRec)
  push hl
  inc hl
  ld (SRec),hl
  pop hl
  ld de,StFcb
  ld bc,OutBuf
  call recRead
  ld a,7
  jp c,asErr
  ld hl,OutBuf
  ld (SPtr),hl
  ld a,128

.have:
  dec a
  ld (SLeft),a
  ld hl,(SPos)
  inc hl
  ld (SPos),hl
  ld hl,(SPtr)
  ld a,(hl)
  inc hl
  ld (SPtr),hl
  pop hl
  pop de
  pop bc
  ret

E_EXPR    EQU   9
NoMeta:   DB    "Check TBG file",13,10
          DB    "$"
NoTbgIn:  DB    "Need valid TBG v4",13
          DB    10,"$"
NoImage:  DB    "Check COM file",13,10
          DB    "$"
BadSum:   DB    "COM/TBG mismatch",13,10
          DB    "$"
          DB    "Simplify operand",13,10
          DB    "$"
TooMany:  DB    "Too many names",13,10
          DB    "$"
NoRoom:   DB    "No room",13,10,"$"

Exists:

NoMake:
Nothing:  DB    "$"
Made:     DB    1
ImType:   DS    3   ; The image's type.
SecTab:   DS    4   ; By kind: first
                    ; record, length.
NmFirst:  DS    2
NmLen:    DS    6
PvFirst:  DS    2
PvLen:    DS    2
StFirst:  DS    2
StLen:    DS    14
StHigh:   DS    1
HeadAt:   DS    2
ImOrg:    DS    2
ImLen:    DS    2
ImSum:    DS    2
ImCap:    DS    2
ImMap:    DS    2   ; Symbols by name.
ImgTag:   DS    1
ImNames:  DS    2
NmN:      DS    2
PvN:      DS    2
NmTag:    DS    2   ; NmRec's record.
ImPb:     DS    2   ; The scope's base.
ImX:      DS    2
ImF:      DS    2
ImKb:     DS    1
ImK:      DS    1
ImCnt:    DS    2
ImOff:    DS    1
ImFb:     DS    1
SRec:     DS    2   ; The statements.
SLeft:    DS    1
SPtr:     DS    2
SPos:     DS    2
SEnd:     DS    2
RnHex:    DS    1
RnI:      DS    1
RnBase:   DS    10
RnSuf:    DS    3
TbFcb:    DS    FCBLEN
StFcb:    DS    FCBLEN
ImFcb:    DS    FCBLEN
