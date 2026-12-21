; Expand the canonical spelling to a
; scratch line. HL starts at the label
; and returns at the edit script.
pkPrint:
  ld de,PkCanon
  call pkDigits
pkMore:
  ld a,(hl)
  or a
  jr z,pPrinted
  push hl
  inc hl
  call pkItem
  pop hl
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
  ld hl,KeyEnd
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
  ld a,b
  cp 4
  jr c,pkSuffix
  sub 3
pkSuffix:
  cp 2
  ld a,'%'
  jp z,pkChar
  ld a,b
  cp 3
  jr z,pkDollar
  cp 6
  ret nz
pkDollar:
  ld a,'$'
  jp pkChar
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

; Script after the token zero. ASCII
; inserts one byte, 80..BF copies 1..64,
; C0..FF skips 1..64 canonical bytes.
; Zero ends the physical row.
pkDiff:
  ld de,(PkTail)
  ld hl,PkCanon
  ld ix,PkSrc
pCompare:
  ld a,(ix+0)
  cp 13
  jr z,pkFinish
  cp 1
  jr z,pkOmit
  cp (hl)
  jr z,pkSame
  cp 32
  jr z,pLiteral
  cp 9
  jr z,pLiteral
  ld a,(hl)
  or a
  jr z,pLiteral
  inc hl
  ld a,(ix+0)
  cp (hl)
  ld a,$C0
  call pkChar
  jr z,pCompare
pLiteral:
  ld a,(ix+0)
  call pkChar
pkOmit:
  inc ix
  jr pCompare
pkSame:
  ld b,64
pkRun:
  inc ix
  inc hl
  ld a,(ix+0)
  cp (hl)
  jr nz,pkRunEnd
  djnz pkRun
  ld b,1
  ld a,$BF
  jr pkCopyN
pkRunEnd:
  ld a,$C0
  sub b
pkCopyN:
  call pkChar
  jr pCompare
pkFinish:
  xor a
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
  ld de,PkLine
  ld ix,PkCanon
pkApply:
  ld a,(hl)
  inc hl
  or a
  jr z,pkDone
  jp p,pkInsert
  ld b,a
  and 63
  inc a
  ld c,a
  bit 6,b
  ld b,0
  jr nz,pkSkipN
  push hl
  push ix
  pop hl
  ldir
  push hl
  pop ix
  pop hl
  jr pkApply
pkSkipN:
  add ix,bc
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
