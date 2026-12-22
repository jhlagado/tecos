; Replacement interval [Low,High).
; Stage at the foot of the gap, then move
; what lies before the row once.
pOne:
  ld hl,(Cursor)
pOneAt:
  ld (Low),hl
  call rowAfter
  ld (High),hl
  jp pStage

; The records at [Stage,NewTail) replace
; the interval. Its end stays, and the
; names and the rows before it move down
; by the length difference D. A shrink
; always fits.
; Names left unused stay until a sweep.
pSwap:
  ld hl,(Low)
  ld (LowBack),hl
pSwapTo:
  call pSplice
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
  ld (Changed),a
  ld h,a
  ld l,a
  ld (Anchor),hl
  ld a,(PkTypes)
  ld (Rebind),a
  jp pLook

; Make room and move the records in.
pSplice:
  ld hl,(NewTail)
  ld de,(Stage)
  or a
  sbc hl,de
  push hl        ; R, the records
  ex de,hl
  ld hl,(High)
  ld bc,(Low)
  sbc hl,bc      ; what they replace
  ex de,hl
  sbc hl,de      ; borrow if D < 0
  push hl        ; D
  ld de,(NewTail)
  call nc,pGrow
  ld hl,(Low)
  ld de,(MemTop)
  or a
  sbc hl,de
  ld b,h
  ld c,l         ; names and rows
  pop hl
  push hl
  ex de,hl
  push hl
  or a
  sbc hl,de
  ld (MemTop),hl
  ex de,hl
  pop hl
  call pMove
  pop bc
  ld hl,Win
  call pFollow
  ld hl,Cursor
  call pFollow
  ld hl,PkTop
  call pFollow
  ld hl,LowBack
  call pFollow
  ld hl,Low
  call pFollow   ; DE is Low
  pop bc
  ld hl,(Stage)
  jp pMove

; The row address held at HL follows its
; row down by BC. One in the interval
; goes to its new start, one past it
; stays. Return it in DE.
pFollow:
  ld e,(hl)
  inc hl
  ld d,(hl)
  push hl
  ld hl,(Low)
  or a
  sbc hl,de
  add hl,de
  ex de,hl
  jr nc,pMoves
  push de
  ex de,hl
  ld hl,(High)
  scf
  sbc hl,de
  pop hl
  jr c,pStays
pMoves:
  or a
  sbc hl,bc
  ex de,hl
pStays:
  pop hl
  ld (hl),d
  dec hl
  ld (hl),e
  ret

; Commit a changed row. The screen shows
; the draft, so draw the row again only
; if the scanner respelled a name.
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
  ld a,(Respelt+1)
  or a
  ret z
  jp pRowOut

; Copy one CR-terminated source row, or
; one at HL to DE from pCopyCh.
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
  ld a,(Changed)
  or a
  ret nz
  call pText
  ld de,Draft
  ld bc,256
  ldir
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

; Set Len from A, and Pos within it.
pFitLen:
  ld (Len),a
  ld b,a
  ld a,(Pos)
  cp b
  ret c
  ld a,b
  ld (Pos),a
  ret
; Column Pos of the text at HL.
pHere:
  ld a,(Pos)
  ld e,a
  ld d,0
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
  ld c,a
  ld b,0
  ld hl,Draft
  add hl,bc      ; at the CR
  ld de,Pos
  ex de,hl
  sub (hl)
  inc (hl)
  ex de,hl
  ld c,a
  inc bc
  ld d,h
  ld e,l
  inc de
  lddr
  pop af
  ld (de),a
pChange:
  ld a,1
  ld (Changed),a
  ld hl,Dirty
  ld b,(hl)
  ld (hl),a
  ld a,b
  or a
  call z,pStar

; Function 6 draws from the change, one
; column before the cursor, unless the
; window moves.
  ld a,(RowOn)
  or a
  jp nz,pRedraw
  call pWin
  ld hl,HShift
  cp (hl)
  jr nz,pChanged
  ld a,e
  sub 1
  adc a,0        ; column 0 at least
  ld (From),a
pChanged:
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
  ld c,a
  ld b,0
  ld hl,Draft
  add hl,bc
  dec a
  ld (Pos),a
  ld a,(Len)
  sub c
  ld c,a
  inc bc
  ld d,h
  ld e,l
  dec de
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
  call pCopyCh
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
  ld hl,PkLine
  call pHere
  ld (hl),13
  call pAppend
  ld hl,Draft
  call pHere
  call pCopy
  call pAppend
  call pSwap

; Redraw the first half in its place and
; open a row for the second, or scroll
; up to it from the bottom row.
  call pColumn0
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
  ld hl,(Win)
pSeekN:
  dec de
  ld a,d
  or e
  ret z
  push de
  call pNextRow
  jp z,bcStale
  pop de
  jr pSeekN

; HL at current row. Return Z only
; when already at the first one.
pPrior:
  ld de,(Win)
  or a
  sbc hl,de
  add hl,de
  ret z
  ld (Target),hl
  call pIndex
  ld hl,(Win)
  jr c,pFindRow
  ld hl,(Clip)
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
Pos:      DB    0

; One pointer per 16 rows, rebuilt on
; demand in the idle scanner output.
pIndex:
  ld a,(PkIndexV)
  or a
  ret nz
  ld bc,(Clip)
  ld hl,(Win)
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
  call pNextRow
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

; A returned packed offset must point
; to an actual header, even if the file
; hash matches and the tail is damaged.
pValid:
  ex de,hl
  ld hl,(Win)
pCheckAt:
  or a
  sbc hl,de
  add hl,de
  ret z
  push de
  call pNextRow
  jp z,bcStale
  pop de
  jr pCheckAt

; Editing a type declaration can
; affect all subsequent implicit names.
; Rebind only in documents using DEF
; types and only after an edit. A new
; kind can change the script, and with
; it the length of the row. The text
; stays the same. PkTypes stays set in
; case memory runs out part way, and
; bit 0 tells if a type is declared.
pBind:
  ld a,(Rebind)
  or a
  ret z
  ld a,2
  ld (PkTypes),a
  dec a          ; pFull tests bit 0
  ld (Unswept),a
  ld hl,DefTab
  ld b,26
  call edZero
  ld (Some),a    ; Low and High move
  ld hl,(Win)
pBindRow:
  ld (Low),hl
  call pkExpand
  ld (High),hl
  call pkScan
  jp c,pFull
  ld hl,(PkStart)
  ld (Stage),hl
  ld hl,(PkTail)
  ld (NewTail),hl
  call pSplice
  ld hl,(Low)
  call pNextRow
  jr nz,pBindRow
  ld a,(PkTypes)
  and 1
  ld (PkTypes),a
  xor a
  ld (Rebind),a
  jp pkSweep
