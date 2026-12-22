; Whole-row inclusive selection.
pRange:
  ld de,(Cursor)

; As if the cursor were on row DE.
pSpan:
  push hl
  push bc
  ld hl,(Anchor)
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
  jp pPlace
pCut:
  call pCopyAll
  jr pDelete
pKill:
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
  push hl
  ld hl,(Stage)
  ld de,(NewTail)
  or a
  sbc hl,de
  pop hl
  jr nz,pDrop
  ld (LowBack),hl
  call pSwapTo
  jr pRemade
pDrop:
  call pSwap
pRemade:
  call pStar
  jp pPage

; Staging arms the retry for pkReloc.
; No sweep helps the clipboard fit. Each
; row is counted and, while the gap has
; six pages clear for it and the names,
; kept at NewTail. If any had no room
; the rows are expanded again.
pCopyAll:
  call pStage
  call pRange
  ld hl,(6)
  ld (ClipAt),hl
  ld hl,(Low)
pCount:
  call pExpand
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
  ld de,(NewTail)
  ld a,(ClipAt+1)
  ld hl,Clip+1
  cp (hl)
  jr c,pLower
  ld a,(hl)
pLower:
  sub d
  jr c,pNoKeep
  cp 6
  call nc,pRowCopy
  jr nc,pKeep
pNoKeep:
  xor a
  ld (Stage+1),a
pKeep:
  ld (NewTail),de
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
  ld de,(Stage)
  ld hl,(NewTail)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ex de,hl
  ld de,(ClipAt)
  ld a,h
  or a
  jr nz,pKept
  ld hl,(Low)
pCopyRow:
  call pExpand
  push hl
  ld de,(ClipAt)
  call pRowCopy
  ld (ClipAt),de
  pop hl
  ld de,(High)
  or a
  sbc hl,de
  add hl,de
  jr nz,pCopyRow
  jr pCopied
pKept:
  ldir
pCopied:
  xor a
  ld (Staging),a
  ret

; Copy the row at PkLine with its CR.
pRowCopy:
  ld hl,PkLine
  jp pCopyCh

pPaste:
  ld hl,(Clip)
  ld de,(6)
  or a
  sbc hl,de
  jp z,pPlace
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
  ld (Replace),a
  call pClear
  ld de,FindMsg
  call pNote
  ld a,b         ; the room left
  call getLine
  ld a,(INBUF+1)
  or a
  jp z,pBack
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
  call pExpand
  ld hl,PkLine
  ld a,(FromCol)
  ld c,a
  ld b,0
  add hl,bc
  ex de,hl
  or a
  sbc hl,de
  inc hl         ; the CR ends it
  ld b,h
  ld c,l
  ex de,hl

; Look for the first character, then
; compare the rest after it.
pTry:
  ld a,(Needle)
  cpir
  jr nz,pLater
  push hl
  push bc
  ld de,Needle+1
  ld a,(FindLen)
  ld b,a
  jr pTestN
pTest:
  ld a,(de)
  cp (hl)
  jr nz,pMiss
  inc hl
  inc de
pTestN:
  djnz pTest
  pop bc
  pop hl
  dec hl
  jr pHit
pMiss:
  pop bc
  pop hl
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

; Expand a row in long work, looking for
; a key before it.
pExpand:
  call pLook
  jp pkExpand

pHit:
  ld de,PkLine
  or a
  sbc hl,de
  ld a,l
  ld (HitAt),a
  ld a,(Replace)
  or a
  jr nz,pSubst
  call pUnshift
  ld a,(HitAt)
  ld hl,FindLen
  add a,(hl)
  ld (Pos),a
  ld hl,(HitRow)
  ld (Cursor),hl
  jp pBack
pSubst:
  ld a,(FindLen)
  add a,l
  ld l,a         ; H is 0
  add hl,de
  ld de,PkSrc
  call pCopyCh
  ex de,hl
  ld de,PkSrc+1
  or a
  sbc hl,de
  ld a,(HitAt)
  add a,l
  ld hl,INBUF+1
  add a,(hl)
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
  call pCopyCh
  ld hl,(HitRow)
  ld (Low),hl
  call rowAfter
  ld (High),hl
  call pStage
  call pAppend
  call pUnshift
  ld a,(HitAt)
  ld hl,INBUF+1
  add a,(hl)
  ld (Pos),a

; A row above the page becomes its top.
  ld hl,(Low)
  ld de,(PkTop)
  or a
  sbc hl,de
  push af
  call pSwap
  pop af
  jp c,pShow
  call pHeadOn
  jp pRedraw
Needle    EQU   KeyCopy
ClipAt:   DW    0
Replace:  DB    0
FindLen:  DB    0
HitRow:   DW    0
HitAt:    DB    0
FromCol:  DB    0
Wrapped:  DB    0
FindMsg:  DB    "Find: $"
WithMsg:  DB    "With: $"
NoMatch:  DB    "No match$"
