; Expand the canonical spelling to a
; scratch line. HL starts at the label
; and returns at the edit script.
pkPrint:
  ld de,PkCanon
  call pkDigits
  ld a,32
  call pkChar
pkMore:
  ld a,(hl)
  or a
  jr z,pPrinted
  ; At most two canonical bytes per
  ; source byte can be consumed. Stop
  ; after 510, allowing a final item
  ; of up to 255 bytes plus its tag.
  push hl
  ld hl,PkCanon+509
  or a
  sbc hl,de
  pop hl
  jr c,pkPast
  push hl
  inc hl
  call pkItem
  pop hl
pkPast:
  call tokSkip
  jr pkMore
pPrinted:
  xor a
  ld (de),a
  inc hl
  ret

pkItem:
  cp 8
  jp c,pkVar
  jp z,pkDigits
  cp 9
  jp z,pkReg
  cp 10
  jr z,pkQuote
  cp 11
  jr z,pkByte
  cp 12
  jr z,pkCount
  cp 13
  jp z,pkDigits
  cp 14
  jr z,pkCount
  cp 16
  jr z,pkGo
  cp 17
  jr z,pkGs
  cp 18
  jr z,pkCount
  cp $83
  jr z,pkData
  cp $8F
  jr z,pkRemark
  cp 128
  jr nc,pkWordAt
pkChar:
  ld (de),a
  inc de
  ret
pkByte:
  ld l,(hl)
  ld h,0
  jp wDec
pkDigits:
  ld c,(hl)
  inc hl
  ld b,(hl)
  inc hl
  push hl
  ld h,b
  ld l,c
  call wDec
  pop hl
  ret
pkQuote:
  ld a,34
  call pkChar
  call pkCount
  ld a,34
  jr pkChar
pkData:
  call pkWordAt
pkCount:
  ld c,(hl)
  inc hl
  ld b,0
  ld a,c
  or a
  ret z
  ldir
  ret
pkRemark:
  call pkWordAt
pComment:
  ld a,(hl)
  or a
  ret z
  ldi
  jr pComment
pkGo:
  ld a,$89
  jr pkBranch
pkGs:
  ld a,$8D
pkBranch:
  call pkWordAt
  jr pkDigits

; Reverse the existing keyword lists.
pkWordAt:
  push hl
  ld c,a
  ld hl,PkOps
  sub $AA
  cp 9
  jr nc,pkLookup
  cp 5
  jr z,pkLookup
  cp 6
  jr z,pkLookup
  ld b,0
  ld c,a
  add hl,bc
  ld a,(hl)
  call pkChar
  pop hl
  ret
PkOps:    DB    "+-*/^  >="
pkLookup:
  ld a,c
  cp $B3
  jr nz,pkLists
  ld a,'<'
  call pkChar
  pop hl
  ret
pkLists:
  ld b,0
pkList:
  push de
  ld e,b
  ld d,0
  ld hl,KEYWORDS
  add hl,de
  ld e,(hl)
  ld hl,KWNOLIST
  ld a,b
  cp 13
  jr c,pkBase
  ld hl,KWL_N-1
pkBase:
  add hl,de
  pop de
pkEntry:
  ld a,(hl)
  inc hl
  cp c
  jr z,pkHit
  or a
  jr z,pNextLis
pkMiss:
  ld a,(hl)
  inc hl
  rlca
  jr nc,pkMiss
  jr pkEntry
pNextLis:
  inc b
  ld a,b
  cp 26
  jr c,pkList
  pop hl
  ret
pkHit:
  ld a,b
  add a,'A'
  call pkChar
pLetters:
  ld a,(hl)
  and 127
  call pkChar
  bit 7,(hl)
  inc hl
  jr z,pLetters
  pop hl
  ret

; String scalars use their own index.
; All other slots are numeric cells.
pkVar:
  ld c,(hl)
  ld b,a
  ld hl,(Win)
pkKey:
  dec hl
  ld a,(hl)
  dec hl
  cp c
  jr nz,pkNot
  ld a,(hl)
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
pkFound:
  dec hl
  dec hl
  ld a,(hl)
  call pkChar
  inc hl
  ld a,(hl)
  or a
  call nz,pkChar
  ; Explicit suffixes belong to the
  ; spelling, independent of DEF type.
  ret
pkReg:
  ld c,(hl)
  ld hl,CRegT+2
pkRegAt:
  ld a,(hl)
  cp c
  jr z,pMatched
  inc hl
  inc hl
  inc hl
  jr pkRegAt
pMatched:
  dec hl
  dec hl
  ld a,(hl)
  call pkChar
  inc hl
  ld a,(hl)
  or a
  ret z
  jp pkChar

; Row length delimits the script.
; 1 skips a canonical byte. ASCII
; inserts itself. Bit 7 copies 1..32,
; bit 6 folds case, bit 5 adds space.
pkDiff:
  ; No script for exact canonical text.
  ld hl,PkCanon
  ld de,PkSrc
pkExact:
  ld a,(de)
  cp 13
  jr z,pkAtCr
  cp (hl)
  jr nz,pkScript
  inc hl
  inc de
  jr pkExact
pkAtCr:
  ld de,(PkTail)
  ld a,(hl)
  or a
  ret z
pkScript:
  ld de,(PkTail)
  ld hl,PkCanon
  ld ix,PkSrc
pCompare:
  ld a,(ix+0)
  cp 13
  ret z
  cp 1
  jr z,pkOmit
  ld c,$80
  cp (hl)
  jr z,pkSame
  call pkLower
  cp (ix+0)
  ld c,$C0
  jr z,pkSame
  ld a,(ix+0)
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
  ld a,(ix+0)
  cp (hl)
  ld a,1
  call pkEmit
  jr z,pCompare
pLiteral:
  ld a,(ix+0)
  call pkEmit
pkOmit:
  inc ix
  jr pCompare
pkSame:
  push hl
  ld hl,(PkTail)
  or a
  sbc hl,de
  pop hl
  jr z,pkRun
  dec de
  ld a,(de)
  cp 32
  jr z,pkLead
  inc de
  jr pkRun
pkLead:
  set 5,c
pkRun:
  inc ix
  inc hl
  ld a,c
  and 31
  cp 31
  jr z,pkCopyN
  ld a,(ix+0)
  cp 13
  jr z,pkCopyN
  cp 1
  jr z,pkCopyN
  bit 6,c
  ld a,(hl)
  call nz,pkLower
  cp (ix+0)
  jr nz,pkCopyN
  inc c
  jr pkRun
pkCopyN:
  ld a,c
  call pkEmit
  jp pCompare

pkLower:
  ld a,(hl)
  cp 'A'
  ret c
  cp 'Z'+1
  ret nc
  add a,32
  ret

pkEmit:
  push af
  push hl
  ld hl,(MemTop)
  or a
  sbc hl,de
  jp z,pkFull
  pop hl
  pop af
  jp pkChar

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
  ld hl,PkCanon
  ld de,PkLine
pkPlain:
  ld a,(hl)
  or a
  jr z,pkDone
  ldi
  jr pkPlain
pkEdited:
  ld de,PkLine
  ld ix,PkCanon
pkApply:
  ld bc,(PkLimit)
  or a
  sbc hl,bc
  add hl,bc
  jr z,pkDone
  ld a,(hl)
  inc hl
  cp 1
  jr z,pkSkipN
  bit 7,a
  jr z,pkInsert
  ld c,a
  bit 5,c
  jr z,pkCopies
  ld a,32
  ld (de),a
  inc de
pkCopies:
  ld a,c
  and 31
  inc a
  ld b,a
  push hl
  push ix
  pop hl
  bit 6,c
  jr nz,pkFold
  ld c,b
  ld b,0
  ldir
  jr pkResume
pkFold:
  call pkLower
  ld (de),a
  inc hl
  inc de
  djnz pkFold
pkResume:
  push hl
  pop ix
  pop hl
  jr pkApply
pkSkipN:
  inc ix
  jr pkApply
pkInsert:
  ld (de),a
  inc de
  jr pkApply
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
PkLimit:  DW    0
