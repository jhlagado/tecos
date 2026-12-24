; Expand the canonical spelling to a
; scratch line. HL starts at the label
; and returns at the edit script.
pkPrint:
  ld de,PkCanon
  call pkDigits
  ld a,32

pkChar:
  ld (de),a
  inc de

; Characters copy themselves.
pkMore:
  ld a,(hl)
  cp 32
  jr c,pkTag
  cp 128
  jr nc,pkTag
  ldi
  jr pkMore

pkTag:
  or a
  jr z,pPrinted

; At most two canonical bytes per source
; byte can be consumed. Stop after 510,
; leaving room for the last item and the
; characters after it.
  ld a,e
  sub LOW(PkCanon+510)
  ld a,d
  sbc a,HIGH(PkCanon+510)
  jr nc,pkPast
  ld a,(hl)
  inc hl         ; at the operand
  cp 128
  jp nc,pkHigh
  cp 8
  jp c,pkVar
  jr z,pkWhole
  cp 11
  jr z,pkByte
  cp 10
  jr z,pkQuote
  cp 9
  jp z,pkReg
  cp 18
  jr z,pkText
  cp 16
  jr z,pkGo
  cp 17
  jr z,pkGs
  cp 13
  jr z,pkLine2
  call pkCount   ; 12 or 14
  inc hl         ; and four bytes
  inc hl
  jr pkCache

pkPast:
  call tokSkip
  ld a,(hl)
  or a
  jr nz,pkPast

pPrinted:
  xor a
  ld (de),a
  inc hl
  ret

; A label, then its two cache bytes.
pkGo:
  ld a,$89
  jr pkBranch

pkGs:
  ld a,$8D

pkBranch:
  call pkWordAt
  ld a,32
  ld (de),a
  inc de

pkLine2:
  call pkDigits

pkCache:
  inc hl
  inc hl
  jr pkOnward

pkWhole:
  call pkDigits

pkOnward:
  jp pkMore

pkByte:
  ld a,(hl)
  inc hl
  cp 10          ; one digit
  jr nc,pkBytes
  add a,'0'
  jr pkChar

pkBytes:
  ld c,a
  ld b,0
  call pkNumber
  jr pkOnward

pkDigits:
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl

pkNumber:
  push hl
  ld h,b
  ld l,c
  call wDec
  pop hl
  ret

pkQuote:
  ld a,34
  ld (de),a
  inc de
  call pkCount
  ld a,34
  jp pkChar

pkText:
  call pkCount
  jp pkMore

pkCount:
  ld a,(hl)
  inc hl
  or a
  ret z
  ld c,a
  ld b,0
  ldir
  ret

pkHigh:
  call pkWordAt
  ld a,c
  jr c,pkSpaced
  cp $83         ; DATA
  jr z,pkText
  cp $8F         ; REM
  jr z,pComment
  jp pkMore

; A spaced word has a space after it too
; unless it ends the statement.
pkSpaced:
  cp $96         ; DEF keeps 18
  jr nz,pkAhead
  ld c,18
  add hl,bc

pkAhead:
  ld a,(hl)
  or a
  jp z,pPrinted
  cp ':'
  jp z,pkMore
  ld a,32
  jp pkChar

; Copy the text and its zero.
pComment:
  ld a,(hl)
  ldi
  or a
  jr nz,pComment
  dec de
  ret

; Write the operator or keyword in A.
; HL is kept. C returns the token and B
; zero. PkFirst gives an operator, or
; the letter whose list holds the rest.
; Bit 7 there marks a spaced word, which
; follows a space or a colon. Carry is
; returned set for one.
pkWordAt:
  ld c,a
  ld b,0
  push hl
  ld hl,PkFirst-128
  add hl,bc
  ld a,(hl)
  add a,a
  push af
  jr nc,pkFirstL
  dec de
  ld a,(de)
  inc de
  cp 32
  jr z,pkFirstL
  cp ':'
  jr z,pkFirstL
  ld a,32
  ld (de),a
  inc de

pkFirstL:
  ld a,(hl)
  and 127        ; 0 the sign mark
  jr z,pkWrote
  ld (de),a
  inc de
  sub 'A'
  cp 26
  jr nc,pkWrote
  push de
  ld e,a
  ld d,b
  ld hl,KEYWORDS
  add hl,de
  ld e,(hl)
  ld hl,KWNOLIST
  cp 13
  jr c,pkBase
  ld hl,KWL_N-1

pkBase:
  add hl,de
  pop de
  jr pkEntry

pkMiss:
  bit 7,(hl)
  inc hl
  jr z,pkMiss

pkEntry:
  ld a,(hl)
  inc hl
  cp c
  jr nz,pkMiss

pLetters:
  ld a,(hl)
  and 127
  ld (de),a
  inc de
  bit 7,(hl)
  inc hl
  jr z,pLetters

pkWrote:
  pop af
  pop hl
  ret

; The first character of each token from
; 80h, with bit 7 set for a spaced word.
; Zero is the mark on a negative hex
; number, which prints nothing.
PkFirst:  DB    $C5,$C6,$CE,$44
          DB    $49,$C9,$C4,$D2
          DB    $CC,$C7,$D2,$C9
          DB    $D2,$C7,$D2,$52
          DB    $D3,$CF,$D7,$CC
          DB    $D3,$D6,$C4,$D0
          DB    $50,$D0,$C3,$CC
          DB    $C3,$C3,$D3,$CF
          DB    $C3,$C7,$CE,$54
          DB    $D4,$46,$53,$D4
          DB    $CE,$D3,$2B,$2D
          DB    $2A,$2F,$5E,$C1
          DB    $CF,$3E,$3D,$3C
          DB    $53,$49,$41,$55
          DB    $46,$50,$53,$52
          DB    $4C,$45,$43,$53
          DB    $54,$41,$50,$4C
          DB    $53,$56,$41,$43
          DB    $4C,$52,$4D,$C7
          DB    $C5,$49,$49,$CF
          DB    $00,$53,$C3,$C5
          DB    $45,$D2,$D2,$D2
          DB    $C3,$52,$52,$56
          DB    $D8,$CD,$48,$D3
          DB    $4B,$C3,$D9

; String scalars use their own index.
; All other slots are numeric cells.
; Slots count up in the order of keys,
; so slot C is key C or a later one.
pkVar:
  ld c,(hl)
  inc hl
  push hl
  push de
  ld b,a
  ld l,c
  ld h,0
  add hl,hl
  add hl,hl
  ex de,hl
  ld hl,(Win)
  or a
  sbc hl,de
  pop de

pkKey:
  dec hl
  ld a,(hl)
  dec hl
  cp c
  jr nz,pkNot
  ld a,(hl)
  and 7
  inc a
  cp b
  jr z,pkFound
  cp 8
  jr nz,pkNot
  ld a,b
  cp 7
  jr z,pkFound

pkNot:
  dec hl
  dec hl
  jr pkKey

; The case of a name is that of its
; first letter when the key was made,
; as bit 5 of the kind. A digit has that
; bit set already. The kind's suffix is
; always written, so a row that leaves
; it to a DEF type drops it by script.
pkFound:
  ld a,(hl)
  and 32
  ld c,a
  dec hl
  dec hl

; The two letters at HL in case C, then
; the suffix of marker B.
pkPair:
  ld a,(hl)
  or c
  ld (de),a
  inc de
  inc hl
  ld a,(hl)
  pop hl
  or a
  jr z,pkSuffix
  or c
  ld (de),a
  inc de

pkSuffix:
  ld a,b
  cp 4
  jr c,pkScalar
  sub 3          ; an array, or FN's 4

pkScalar:
  cp 2
  jp c,pkMore
  cp 4
  jp z,pkMore
  cpl
  add a,'%'+3    ; 2 is %, 3 is $
  jp pkChar

; A register is in lower case.
pkReg:
  ld c,(hl)
  inc hl
  push hl
  ld hl,CRegT+2

pkRegAt:
  ld a,(hl)
  inc hl
  inc hl
  inc hl
  cp c
  jr nz,pkRegAt
  ld bc,-5
  add hl,bc
  ld bc,$0120    ; no suffix
  jr pkPair

; Row length delimits the script.
; 1 skips a canonical byte. ASCII
; inserts itself. Bit 7 copies 1..32,
; bit 6 folds case, bit 5 adds space.
; DE reads the source, HL the canonical
; text and IX writes the script. Neither
; CR nor 1 is ever canonical, so both
; end a match.
pkDiff:
  ; No script for exact canonical text.
  ld hl,PkCanon
  ld de,PkSrc

pkExact:
  ld a,(de)
  cp (hl)
  inc hl
  inc de
  jr z,pkExact
  ld ix,(PkTail)
  cp 13
  jr nz,pkScript
  dec hl
  ld a,(hl)
  or a
  jr z,pkFinis

; Each byte of the script uses up a byte
; of the source or the canonical text,
; so with five pages clear none needs a
; check.
pkScript:
  ld iy,pkPut
  ld a,(MemTop+1)
  ld hl,PkTail+1
  sub (hl)
  cp 5
  jr nc,pkRoom
  ld iy,pkPutQ

pkRoom:
  ld hl,PkCanon
  ld de,PkSrc

pCompare:
  ld a,(de)
  cp 13
  jr z,pkFinis
  cp 1
  jr z,pkOmit
  ld c,$80
  cp (hl)
  jr z,pkSame
  ld c,$C0
  call pkCased
  jr z,pkSame
  ld a,(de)
  cp 32
  jr z,pLiteral
  cp 9
  jr z,pLiteral
  cp '%'
  jr z,pLiteral
  cp '$'
  jr z,pLiteral
  ld a,(hl)
  or a
  jr z,pLiteral
  inc hl
  ld a,1
  call pkEmit
  ld a,(de)
  cp (hl)
  jr z,pCompare

pLiteral:
  ld a,(de)
  call pkEmit

pkOmit:
  inc de
  jr pCompare

; Take back a space before the run. The
; zero before the script is not one.
pkSame:
  ld a,(ix-1)
  cp 32
  jr nz,pkRun
  dec ix
  set 5,c

pkRun:
  ld b,31

pkNear:
  inc de
  inc hl
  bit 6,c
  ld a,(de)
  jr nz,pkCaseN
  cp (hl)

pkNearQ:
  jr nz,pkCopyN
  inc c
  djnz pkNear
  inc de
  inc hl

pkCopyN:
  ld a,c
  call pkEmit
  jr pCompare

pkCaseN:
  call pkCased
  jr pkNearQ

pkFinis:
  push ix
  pop de
  ret

; Z when the source is the canonical
; byte folded to lower case.
pkCased:
  call pkLower
  ex de,hl
  cp (hl)
  ex de,hl
  ret

pkLower:
  ld a,(hl)
  cp 'A'
  ret c
  cp 'Z'+1
  ret nc
  add a,32
  ret

pkEmit:
  jp (iy)

pkPutQ:
  push hl
  push de
  push ix
  pop de
  ld hl,(MemTop)
  or a
  sbc hl,de
  jp z,pkFull
  pop de
  pop hl

pkPut:
  ld (ix+0),a
  inc ix
  ret

; HL at the header. Return a CR-ended
; spelling at PkLine and DE at the CR.
pkExpand:
  push hl
  call rowAfter
  ld (PkLimit),hl
  pop hl
  ld a,(hl)
  inc hl
  or a
  jr nz,pkLabel
  inc hl
  inc hl
pkLabel:
  inc hl
  ld a,(hl)
  inc a
  dec hl
  jr z,pkDraft
  call pkPrint
  ld bc,(PkLimit)
  or a
  sbc hl,bc
  add hl,bc
  jr nz,pkEdited

; The canonical text is the row.
  ex de,hl
  ld de,PkCanon
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ex de,hl
  ld de,PkLine
  ldir
  jr pkDone

; Apply the script at HL. A zero in the
; byte after it, put back at the end,
; stops the loop.
pkEdited:
  ld a,(bc)
  push af
  xor a
  ld (bc),a
  push hl
  pop ix
  ld hl,PkCanon
  ld de,PkLine

pkApply:
  ld a,(ix+0)
  inc ix
  ld c,a
  rlca
  jr c,pkCopies
  ld a,c
  or a
  jr z,pkEnded
  dec a
  jr z,pkSkipN
  ld a,c
  ld (de),a
  inc de
  jr pkApply

pkSkipN:
  inc hl
  jr pkApply

pkCopies:
  bit 5,c
  jr z,pkCopyAt
  ld a,32
  ld (de),a
  inc de

pkCopyAt:
  ld a,c
  and 31
  inc a
  ld b,a
  bit 6,c
  jr nz,pkFold
  ld c,b
  ld b,0
  ldir
  jr pkApply

pkFold:
  call pkLower
  ld (de),a
  inc hl
  inc de
  djnz pkFold
  jr pkApply

pkEnded:
  pop af
  ld hl,(PkLimit)
  ld (hl),a
  jr pkDone

pkDraft:
  inc hl
  inc hl
  ex de,hl
  ld hl,(PkLimit)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ex de,hl
  ld de,PkLine
  jr z,pkDone
  ldir
pkDone:
  ld a,13
  ld (de),a
  ld hl,(PkLimit)
  ret
