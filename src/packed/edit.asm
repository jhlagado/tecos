; Replacement interval [Low,High).
; Stage above EOF, then move the tail
; once by the length difference.
pOne:
  ld hl,(Cursor)
  ld (Low),hl
  call rowAfter
  ld (High),hl
  jp pStage

; The records at [Stage,NewTail) follow
; the tail. Move both by the length
; difference D, then copy the records
; down to Low. A shrink always fits.
; Names left unused stay until a sweep.
pSwap:
  ld hl,(Low)
  ld (LowBack),hl
pSwapTo:
  ld hl,(NewTail)
  ld de,(Stage)
  or a
  sbc hl,de
  push hl        ; R, the records
  ld de,(Low)
  add hl,de
  ld de,(High)
  sbc hl,de      ; borrow if D < 0
  push hl        ; D
  ld de,(NewTail)
  call nc,pGrow  ; DE kept
  ld hl,(High)
  ex de,hl
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; tail and records
  pop hl
  push hl
  add hl,de
  ex de,hl
  call pMove
  pop bc
  ld hl,(TextEnd)
  add hl,bc
  ld (TextEnd),hl
  ld hl,(Stage)
  add hl,bc
  pop bc
  ld de,(Low)
  call pMove
  ld hl,(PkTop)
  ld de,(Low)
  or a
  sbc hl,de
  jr c,pTopOk
  ld (PkTop),de
pTopOk:
  ld hl,(LowBack)
  ld (Cursor),hl
  ld a,1
  ld (Dirty),a
  ld (Unswept),a
  xor a
  ld (Staging),a
  ld (PkIndexV),a
  ld h,a
  ld l,a
  ld (Anchor),hl
  ld a,(PkTypes)
  ld (Rebind),a
  jp pArrive

pFlush:
  ld a,(Changed)
  or a
  ret z
  call pOne
  ld hl,Draft
  call pCopy
  call pAppend
  ld a,(Dirty)
  push af
  call pSwap
  pop af
  ld (Dirty),a
  ret

; Copy one CR-terminated source row.
pCopy:
  ld de,PkLine
pCopyCh:
  ld a,(hl)
  ldi
  cp 13
  jr nz,pCopyCh
  ret

; Arriving leaves the draft unloaded.
; The paint or the page lengths give
; Len. Open and returns recentre.
pFresh:
  ld hl,$FFFF
  ld (PkTop),hl
pArrive:
  xor a
  ld (Changed),a
  ret

; Load the draft on the first edit.
pEdit:
  call pText
  ret nz
  ld de,Draft
  ld bc,256
  ldir
  ret

; A row's length from its CR. HL kept.
pLength:
  push hl
  ld bc,256
  ld a,13
  cpir
  ld a,255
  sub c
  pop hl
  ret

; Row text at HL: NZ for the draft, Z
; for the record expanded at PkLine.
pText:
  ld hl,Draft
  ld a,(Changed)
  or a
  ret nz
  ld hl,(Cursor)
  call pkExpand
  ld hl,PkLine
  xor a
  ret

pClamp:
  ld hl,Draft
pClampAt:
  call pLength
pFitLen:
  ld (Len),a
  ld b,a
  ld a,(Pos)
  cp b
  ret c
  ld a,b
  ld (Pos),a
  ret
pHere:
  ld a,(Pos)
  ld e,a
  ld d,0
  ld hl,Draft
  add hl,de
  ret

pInsert:
  push af
  ld hl,(Anchor)
  ld a,h
  or l
  jr z,pOrd
  call pRange
  pop af
  ld (PkLine),a
  ld a,13
  ld (PkLine+1),a
  call pStage
  call pAppend
  ld a,1
  ld (Pos),a
  jp pDrop
pOrd:
  call pEdit
  ld a,(Len)
  cp 255
  jp z,pLong
  call pHere
  push hl
  ld a,(Len)
  ld c,a
  ld b,0
  ld hl,Draft
  add hl,bc
  push hl
  or a
  sbc hl,de
  ld de,Draft
  or a
  sbc hl,de
  inc hl
  ld b,h
  ld c,l
  pop hl
  ld d,h
  ld e,l
  inc de
  lddr
  pop hl
  pop af
  ld (hl),a
  ld hl,Pos
  inc (hl)
pChange:
  ld a,1
  ld (Changed),a
  ld hl,Dirty
  ld b,(hl)
  ld (hl),a
  ld a,b
  or a
  call z,pStar
  jp pRedraw

pRub:
  ld hl,(Anchor)
  ld a,h
  or l
  jp nz,pKill
  call pEdit
  ld a,(Pos)
  or a
  jr z,pJoin
  call pHere
  ld d,h
  ld e,l
  dec de
  ld a,(Len)
  ld b,a
  ld a,(Pos)
  dec a
  ld (Pos),a
  ld c,a
  ld a,b
  sub c
  ld c,a
  ld b,0
  ldir
  jr pChange

pJoin:
  ld hl,(Cursor)
  call pPrior
  jp z,pWait
  ld (Low),hl
  call pkExpand
  ld hl,PkLine
  ex de,hl
  or a
  sbc hl,de
  ld b,l
  ld a,(Len)
  add a,b
  jp c,pLong
  ld a,b
  ld (GoCol),a
  add hl,de
  ex de,hl
  ld hl,Draft
pJoinCh:
  ld a,(hl)
  ldi
  cp 13
  jr nz,pJoinCh
  ld hl,(Cursor)
  call rowAfter
  ld (High),hl
  call pStage
  call pAppend
  call pSwap
  call pStar
  ld a,(GoCol)
  ld (Pos),a

; On the top row the joined row takes
; its place. Elsewhere remove the row.
  ld hl,Row
  ld a,(hl)
  cp 2
  jp z,pRedraw
  dec (hl)
  jp pClose

pSplit:
  ld hl,(Anchor)
  ld a,h
  or l
  jp nz,pKill
  call pEdit
  call pOne
  ld hl,Draft
  call pCopy
  ld a,(Pos)
  ld e,a
  ld d,0
  ld hl,PkLine
  add hl,de
  ld (hl),13
  call pAppend
  call pHere
  call pCopy
  call pAppend
  call pSwap

; Redraw the first half in its place and
; open a row for the second, or scroll
; up to it from the bottom row.
  xor a
  ld (Pos),a
  call pRowOut
  call pStar
  ld hl,(Cursor)
  call rowAfter
  ld (Cursor),hl
  ld a,(Height)
  ld hl,Row
  cp (hl)
  jp z,pScrUp
  inc (hl)
  ld a,(hl)
  jp pOpen

; Go to a physical row or reject an
; invalid compiler reply.
pSeek:
  ld hl,TextBase
pSeekN:
  dec de
  ld a,d
  or e
  ret z
  push de
  call rowAfter
  call pAtEnd
  jp z,bcStale
  pop de
  jr pSeekN

; HL at current row. Return Z only
; when already at the first one.
pPrior:
  ld de,TextBase
  or a
  sbc hl,de
  add hl,de
  ret z
  ld (Target),hl
  call pIndex
  ld hl,TextBase
  jr c,pFindRow
  ld hl,(TextEnd)
  inc hl
  inc hl
pNear:
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  push hl
  ld hl,(Target)
  or a
  sbc hl,de
  pop hl
  jr c,pEarlier
  jr z,pEarlier
  ld (Near),de
  jr pNear
pEarlier:
  ld hl,(Near)
pFindRow:
  push hl
  call rowAfter
  ld de,(Target)
  or a
  sbc hl,de
  add hl,de
  jr z,pGot
  pop de
  jr pFindRow
pGot:
  pop hl
  or 1
  ret
Low:      DW    0
High:     DW    0
Anchor:   DW    0
Target:   DW    0
Pos:      DB    0
Len:      DB    0
GoCol:    DB    0
Changed:  DB    0
LowBack:  DW    0

; One pointer per 16 rows, rebuilt on
; demand in the idle scanner output.
pIndex:
  ld a,(PkIndexV)
  or a
  ret nz
  ld bc,(TextEnd)
  inc bc
  inc bc
  ld hl,TextBase
pBlock:
  push hl
  ld hl,(MemTop)
  or a
  sbc hl,bc      ; BC <= MemTop
  ld de,4
  sbc hl,de
  pop hl
  ret c
  ld a,l
  ld (bc),a
  inc bc
  ld a,h
  ld (bc),a
  inc bc
  ld a,16
pCount16:
  push af
  call rowAfter
  call pAtEnd
  jr z,pIndexOk
  pop af
  dec a
  jr nz,pCount16
  jr pBlock
pIndexOk:
  pop af
  ld a,255
  ld (bc),a
  inc bc
  ld (bc),a
  ld (PkIndexV),a
  or a
  ret
Near:     DW    0

; A returned packed offset must point
; to an actual header, even if the file
; hash matches and the tail is damaged.
pValid:
  ex de,hl
  ld hl,TextBase
pCheckAt:
  or a
  sbc hl,de
  add hl,de
  ret z
  push de
  call rowAfter
  call pAtEnd
  jp z,bcStale
  pop de
  jr pCheckAt

; Editing a type declaration can
; affect all subsequent implicit names.
; Rebind only in documents using DEF
; types and only after an edit. The
; spelling is independent of slot kind.
pBind:
  ld a,(Rebind)
  or a
  ret z
  xor a
  ld (PkTypes),a
  ld hl,DefTab
  ld b,26
  call edZero
  ld hl,TextBase
pBindRow:
  ld (BindAt),hl
  call pkExpand
  ld (BindEnd),hl
  call pkScan
  jr c,pBindErr
  ld hl,(BindEnd)
  ld de,(BindAt)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld hl,(PkTail)
  ld de,(PkStart)
  or a
  sbc hl,de
  or a
  sbc hl,bc
  jr nz,pBindErr
  ld hl,(PkStart)
  ld de,(BindAt)
  ldir
  ex de,hl
  call pAtEnd
  jr nz,pBindRow
  xor a
  ld (Rebind),a
  jp pkSweep
pBindErr:
  ld a,1
  ld (PkTypes),a
  call pkSweep
  jp pFull
BindAt:   DW    0
BindEnd:  DW    0
Rebind:   DB    0
