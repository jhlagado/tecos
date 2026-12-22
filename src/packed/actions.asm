; Whole-row inclusive selection.
pRange:
  push hl
  push bc
  ld hl,(Anchor)
  ld de,(Cursor)
  ld a,h
  or l
  jr nz,pOrder
  ld h,d
  ld l,e
pOrder:
  or a
  sbc hl,de
  add hl,de
  jr nc,pBounds
  ex de,hl
pBounds:
  ld (Low),de
  call rowAfter
  ld (High),hl
  pop bc
  pop hl
  ret
; A=80h if the row at HL is selected,
; otherwise 0.
pMark:
  ld de,(Anchor)
  ld a,d
  or e
  ret z
  call pInSel
  sbc a,a
  and $80
  ret

; Carry if HL is in [Low,High). HL kept.
pInSel:
  ld de,(Low)
  or a
  sbc hl,de
  add hl,de
  ccf
  ret nc
  ld de,(High)
  or a
  sbc hl,de
  add hl,de
  ret

; Count ASCII bytes before replacing
; the clipboard at the TPA ceiling.
pYank:
  call pCopyAll
  jp pPage
pCut:
  call pCopyAll
  jr pDelete
pKill:
  call pFlush
  call pRange
pDelete:
  call pStage
  ld hl,(Low)
  ld de,TextBase
  or a
  sbc hl,de
  jr nz,pRemove
  ld hl,(High)
  call pAtEnd
  jr nz,pRemove
  ld a,13
  ld (PkLine),a
  call pAppend
pRemove:
  xor a
  ld (Pos),a
  ld hl,(High)
  call pAtEnd
  jr nz,pDrop
  ld hl,(Low)
  call pPrior
  ld (GoBack),hl
  ld hl,(Stage)
  ld de,(NewTail)
  or a
  sbc hl,de
  jr nz,pDrop
  ld hl,(GoBack)
  ld (LowBack),hl
  call pSwapTo
  jr pRemade
pDrop:
  call pSwap
pRemade:
  call pStar
  jp pPage

; Staging arms the retry for pkReloc.
; No sweep helps the clipboard fit.
pCopyAll:
  call pStage
  call pRange
  ld hl,(6)
  ld (ClipAt),hl
  ld hl,(Low)
pCount:
  call pkExpand
  push hl
  ld hl,PkLine-1
  ex de,hl
  or a
  sbc hl,de
  ex de,hl
  ld hl,(ClipAt)
  or a
  sbc hl,de
  jp c,pNoRoom
  ld (ClipAt),hl
  ld de,(TextEnd)
  inc de
  inc de
  sbc hl,de
  jp c,pNoRoom
  pop hl
  ld de,(High)
  or a
  sbc hl,de
  add hl,de
  jr nz,pCount
  ld hl,(ClipAt)
  call pkReloc
  ld hl,(ClipAt)
  ld (Clip),hl
  ld hl,(Low)
pCopyRow:
  call pkExpand
  push hl
  ld hl,PkLine-1
  ex de,hl
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld hl,PkLine
  ld de,(ClipAt)
  ldir
  ld (ClipAt),de
  pop hl
  ld de,(High)
  or a
  sbc hl,de
  add hl,de
  jr nz,pCopyRow
  xor a
  ld (Staging),a
  ret

pPaste:
  ld hl,(Clip)
  ld de,(6)
  or a
  sbc hl,de
  jp z,pPage
  call pRange
  ld hl,(Anchor)
  ld a,h
  or l
  jr nz,pRepRows
  ld hl,(Low)
  ld (High),hl
pRepRows:
  call pStage
  ld hl,(Clip)
pPasteR:
  call pCopy
  push hl
  call pAppend
  pop hl
  ld de,(6)
  or a
  sbc hl,de
  add hl,de
  jr nz,pPasteR
  jp pDrop

; Search through the active suffix,
; later rows and the wrapped prefix.
pFind:
  xor a
  jr pAsk
pReplace:
  ld a,1
pAsk:
  ld hl,0
  ld (Anchor),hl
  ld (Replace),a
  ld de,FindMsg
  call pNote
  ld a,b         ; the room left
  call getLine
  ld a,(INBUF+1)
  or a
  jp z,pShow
  ld (FindLen),a
  ld c,a
  ld b,0
  ld hl,INBUF+2
  ld de,Needle
  ldir
  ld a,(Replace)
  or a
  jr z,pSearch
  ld de,WithMsg
  call pNote
  ld a,b
  call getLine
pSearch:
  ld hl,(Cursor)
  ld a,(Pos)
  ld (FromCol),a
  xor a
  ld (Wrapped),a
pTryRow:
  ld (HitRow),hl
  call pkExpand
  ld hl,PkLine
  ld a,(FromCol)
  ld c,a
  ld b,0
  add hl,bc
pTry:
  ld a,(hl)
  cp 13
  jr z,pLater
  push hl
  ld de,Needle
  ld a,(FindLen)
  ld b,a
pTest:
  ld a,(de)
  cp (hl)
  jr nz,pMiss
  inc hl
  inc de
  djnz pTest
  pop hl
  jr pHit
pMiss:
  pop hl
  inc hl
  jr pTry
pLater:
  ld hl,(HitRow)
  ld a,(Wrapped)
  or a
  jr z,pFurther
  ld de,(Cursor)
  or a
  sbc hl,de
  add hl,de
  ld de,NoMatch
  jp z,edError
pFurther:
  call rowAfter
  call pAtEnd
  jr nz,pCont
  ld a,1
  ld (Wrapped),a
  ld hl,TextBase
pCont:
  xor a
  ld (FromCol),a
  jr pTryRow

pHit:
  ld de,PkLine
  or a
  sbc hl,de
  ld a,l
  ld (HitAt),a
  ld a,(Replace)
  or a
  jr nz,pSubst
  ld a,(FindLen)
  add a,l
  ld (Pos),a
  ld hl,(HitRow)
  ld (Cursor),hl
  jp pShow
pSubst:
  ld b,l
  ld a,(FindLen)
  add a,b
  ld l,a
  ld h,0
  add hl,de
  ld de,PkSrc
pSuffix:
  ld a,(hl)
  ldi
  cp 13
  jr nz,pSuffix
  ex de,hl
  ld de,PkSrc+1
  or a
  sbc hl,de
  ld a,(HitAt)
  add a,l
  ld b,a
  ld a,(INBUF+1)
  add a,b
  jp c,pLong
  ld a,(HitAt)
  ld e,a
  ld d,0
  ld hl,PkLine
  add hl,de
  ex de,hl
  ld a,(INBUF+1)
  or a
  jr z,pRest
  ld c,a
  ld b,0
  ld hl,INBUF+2
  ldir
pRest:
  ld hl,PkSrc
pRestCh:
  ld a,(hl)
  ldi
  cp 13
  jr nz,pRestCh
  ld hl,(HitRow)
  ld (Low),hl
  call rowAfter
  ld (High),hl
  call pStage
  call pAppend
  ld a,(HitAt)
  ld b,a
  ld a,(INBUF+1)
  add a,b
  ld (Pos),a
  call pSwap
  jp pShow
Needle    EQU   KeyCopy
ClipAt:   DW    0
GoBack:   DW    0
Replace:  DB    0
FindLen:  DB    0
HitRow:   DW    0
HitAt:    DB    0
FromCol:  DB    0
Wrapped:  DB    0
FindMsg:  DB    "Find: $"
WithMsg:  DB    "With: $"
NoMatch:  DB    "No match$"
