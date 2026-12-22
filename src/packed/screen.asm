Draft     EQU   BzStack+64
KeyCopy   EQU   PkSrc

HShift    EQU   PageX
PRow      EQU   Column

; Paint rows 2 to Height and note each
; row's length, each after CR LF. The
; top row stays while the
; cursor is on its page. The cursor row
; is drawn last, in its window.
pShow:
  ld sp,BzStkTop
  call pGeom
  ld de,Clear
  call edMsg
  call pHead
  call pTop
  call pRange
  ld hl,(PkTop)
  ld a,2
pPaint:
  ld (PRow),a
  push hl
  ld de,Newline
  call edMsg
  pop hl
  push hl
  ld de,(Cursor)
  or a
  sbc hl,de
  jr z,pBlank
  pop hl
  push hl
  call pkExpand
  ld hl,PkLine
  call pLength
  ld b,a
  ld a,(PRow)
  call pSet
  pop hl
  push hl
  call pMark
  push af
  ld hl,PkLine
  call pDraw
  pop af
  ld de,Normal
  call nz,edMsg
pBlank:
  pop hl
  call rowAfter
  call pAtEnd
  jr z,pRedraw
  ld a,(Height)
  ld b,a
  ld a,(PRow)
  cp b
  jr z,pRedraw
  inc a
  jr pPaint

; Redraw the cursor row if its window
; moved, then place the cursor.
pRedraw:
  call pRowOut
pPlace:
  call pWin
  ld hl,HShift
  cp (hl)
  jr nz,pRedraw
  ld a,e
  inc a
  call edPos
pWait:
  call edKey
  cp 27
  jp z,edEsc
  ld hl,WantCol
  ld (hl),255
  cp 8
  jp z,pRub
  cp 13
  jp z,pSplit
  cp 17
  jp z,edQuit
  cp 32
  jr c,pCmd
  cp 127
  jr nc,pWait
  jp pInsert
pCmd:
  cp 15
  jp z,edOpen
  cp 19
  jp z,edSave
  push af
  call pFlush
  pop af
  cp 18
  jp z,pRun
  cp 2
  jp z,bcLaunch
  cp 3
  jp z,pYank
  cp 24
  jp z,pCut
  cp 22
  jp z,pPaste
  cp 25
  jp z,pKill
  cp 6
  jp z,pFind
  cp 20
  jp z,pReplace
  jp pShow

; Draw the cursor row from the draft or
; its record, or from the text at HL,
; setting Len and HShift.
pRowOut:
  call pText
pRowAt:
  push hl
  ld a,1
  call edPos
  ld de,Erase
  call edMsg
  ld hl,(Cursor)
  call pMark
  pop hl
  push af
  call pClampAt
  ld a,(Row)
  call pSet
  call pWin
  ld (HShift),a
  ld e,a
  ld d,0
  add hl,de
  call pDraw
  pop af
  ret z
  ld de,Normal
  jp edMsg

; A window start and E screen column
; for Pos. The window moves by half.
pWin:
  ld a,(Width)
  ld b,a
  srl a
  ld c,a
  ld a,(Pos)
  ld d,a
pWinCol:
  cp b
  jr c,pWinEnd
  sub c
  jr pWinCol
pWinEnd:
  ld e,a
  ld a,d
  sub e
  ret

; Keep the top row when the cursor is
; within a page of it, with Z. Open and
; returns set PkTop to FFFFh. Centring
; returns NZ.
pTop:
  ld hl,(Cursor)
  ld de,(PkTop)
  or a
  sbc hl,de
  jr c,pCentre
  ex de,hl
  ld a,(Height)
  dec a
  ld b,a
  ld c,2
pOnPage:
  ld de,(Cursor)
  or a
  sbc hl,de
  add hl,de
  jr z,pRowIs
  call rowAfter
  inc c
  djnz pOnPage
pCentre:
  ld hl,(Cursor)
  ld a,(Height)
  dec a
  srl a
  ld b,a
  ld c,2
pUpPage:
  push bc
  call pPrior
  pop bc
  jr z,pFirst
  inc c
  djnz pUpPage
pFirst:
  ld (PkTop),hl
  or h
pRowIs:
  ld a,c
  ld (Row),a
  ret

; Width and Height from the console,
; one column short of the last.
pGeom:
  ld c,0
  call $BF40
  ld a,h
  ld (Console),a
  or a
  jr nz,pSize
  ld hl,$1850
pSize:
  dec l
  ld (Width),hl
  ret

; The title: column 1 for the change
; mark, the name, and the keys only if
; the whole title fits the width.
pHead:
  ld a,(Dirty)
  or a
  ld e,' '
  jr z,pFlag
  ld e,'*'
pFlag:
  ld c,6
  call 5
  ld de,DocName
  call edMsg     ; DE at its '$'
  ld a,e
  sub LOW(DocName-19)
  ld hl,Width
  cp (hl)        ; length-1 < Width
  ret nc
  ld de,Header
  jp edMsg

; The first change marks the title.
pStar:
  ld de,Star
  jp edMsg

; Write the message at DE on the title
; row, cut to the width. B is left as
; the columns still free.
pNote:
  push de
  ld de,PkHead
  call edMsg
  call pGeom     ; L the width
  ld b,l
  pop de
pNoteCh:
  ld a,(de)
  cp '$'
  ret z
  push de
  push bc
  ld e,a
  ld c,6
  call 5
  pop bc
  pop de
  inc de
  djnz pNoteCh
  ret

; Read the key that dismisses a message
; and drain an escape sequence whole,
; through its final byte.
pDismiss:
  call edKey
  cp 27
  ret nz
pDrain:
  call edMore
  cp '@'
  jr c,pDrain
  cp '['
  jr z,pDrain
  cp 'O'
  jr z,pDrain
  ret

pDraw:
  ld a,(Width)
  ld b,a
pChar:
  ld a,(hl)
  cp 13
  ret z
  cp 9
  jr nz,pPut
  ld a,32
pPut:
  push hl
  push bc
  ld e,a
  ld c,6
  call 5
  pop bc
  pop hl
  inc hl
  djnz pChar
  ret

; HL at the length of screen row A.
pSlot:
  ld hl,PkLens-2
  add a,l
  ld l,a
  ret nc
  inc h
  ret
pSet:
  push hl
  call pSlot
  ld (hl),b
  pop hl
  ret

; Up and Down keep the preferred column.
; Every other arrow key resets it.
edArrow:
  ld a,(NavKey)
  cp 'C'
  jp c,pTravel
  ld hl,WantCol
  ld (hl),255
  ld a,(KeyArg)
  cp 5
  jr nz,pNormal
  ld a,(NavKey)
  cp 'D'
  jr z,pToStart
  cp 'C'
  jr nz,pNormal
  ld a,(Len)
  ld b,a
  ld a,(Pos)
  cp b
  jr nz,pLast
  call pFlush
  ld hl,(TextEnd)
  call pPrior
  ld a,255
  ld (Pos),a
  jr pGo
pToStart:
  ld a,(Pos)
  or a
  jr nz,pHome
  call pFlush
  ld hl,TextBase
  jr pGo
pNormal:
  ld a,(NavKey)
  cp 'H'
  jr z,pHome
  cp 'F'
  jr z,pLast
  cp 'C'
  jr z,pRight
  cp 'D'
  jr z,pLeft
  jp pEscape
pHome:
  xor a
  jr pAt
pLast:
  ld a,(Len)
  jr pAt
pLeft:
  ld a,(Pos)
  or a
  jr z,pAcrossL
  dec a
  jr pAt
pRight:
  ld a,(Len)
  ld b,a
  ld a,(Pos)
  cp b
  jr z,pAcrossR
  inc a

; Move within the row. Only clearing a
; selection needs the page.
pAt:
  ld (Pos),a
  ld hl,(Anchor)
  ld a,h
  or l
  ld hl,(Cursor)
  jp z,pPlace
pGo:
  ld de,0
  ld (Anchor),de
pGoV:
  ld (Cursor),hl
  call pArrive
  jp pShow

; Crossing a row end moves as Up or
; Down would, to the end or the start
; as the preferred column.
pAcrossL:
  ld hl,(Cursor)
  call pPrior
  jr z,pHome
  ld a,255
  ld b,'A'
  jr pAcross
pAcrossR:
  ld hl,(Cursor)
  call rowAfter
  call pAtEnd
  jr z,pLast
  xor a
  ld b,'B'
pAcross:
  ld (WantCol),a
  ld a,b
  ld (NavKey),a
  xor a
  ld (KeyArg),a
  jr pWant

; Selections and pages take the long
; way.
pSlowT:
  jp pSlow

edPgUp:
  ld a,'A'
  jr pPage
edPgDn:
  ld a,'B'
pPage:
  ld (NavKey),a
  ld a,5
  ld (KeyArg),a

; Vertical moves keep WantCol. A plain
; step with nothing selected moves only
; the cursor, after committing and
; redrawing a changed row. Pos changes
; only once the commit succeeds.
pTravel:
  ld hl,WantCol
  ld a,(hl)
  inc a
  jr nz,pWant
  ld a,(Pos)
  ld (hl),a
pWant:
  ld a,(KeyArg)
  ld hl,(Anchor)
  or h
  or l
  jr nz,pSlowT
  ld a,(Changed)
  or a
  jr z,pVert
  call pFlush
  jr pLeave

; Leave a shifted or committed row at
; offset 0, then step. A commit redraws
; the row from its expansion only if
; that differs from the draft or the row
; is shifted. At a page edge scroll one
; row below the title and draw the new
; row.
pVert:
  ld a,(HShift)
  or a
  jr z,pFrom
pLeave:
  call pText
  push hl
  ld de,Draft
pSame:
  ld a,(de)
  cp (hl)
  jr nz,pDiffer
  inc de
  inc hl
  cp 13
  jr nz,pSame
  ld a,(HShift)
  or a
pDiffer:
  pop hl
  jr z,pFrom
  xor a
  ld (Pos),a
  call pRowAt
pFrom:
  ld a,(WantCol)
  ld (Pos),a
  ld hl,(Cursor)
  ld a,(NavKey)
  cp 'A'
  jr z,pVUp
  call rowAfter
  call pAtEnd
  jr z,pVStay
  ld (Cursor),hl
  ld a,(Height)
  ld hl,Row
  cp (hl)
  jr z,pScrUp
  inc (hl)
  jr pVRow
pVUp:
  call pPrior
  jr z,pVStay
  ld (Cursor),hl
  ld hl,Row
  ld a,2
  cp (hl)
  jr z,pScrDn
  dec (hl)
pVRow:
  ld a,(hl)
  call pSlot
  ld a,(hl)
  ld (Len),a
pVStay:
  call pFit
  jp pPlace

; Rows move by one in the 24 lengths.
pScrUp:
  ld hl,(PkTop)
  call rowAfter
  ld (PkTop),hl
  ld hl,PkLens+1
  ld de,PkLens
  ld bc,23
  ldir
  ld a,'M'
  jr pScroll
pScrDn:
  ld hl,(Cursor)
  ld (PkTop),hl
  ld hl,PkLens+22
  ld de,PkLens+23
  ld bc,23
  lddr
  ld a,'L'
pScroll:
  push af
  ld de,Line2
  call edMsg
  pop af
  ld e,a
  ld c,6
  call 5
  jp pRedraw

; Fresh address binding, no unlink.
; Commits leave unused names for Run,
; swept before rebinding needs room.
pRun:
  ld a,(Unswept)
  or a
  call nz,pkSweep
  call pBind
  ld hl,(Anchor)
  push hl
  ld hl,0
  ld (Anchor),hl
  xor a
  ld (PkIndexV),a
  ld hl,TextBase
  ld de,PkCanon
  call lklink
  pop de
  or a
  jr nz,pLinkErr
  ld hl,LoadTop
  ld de,PkSave
  ld bc,57
  ldir
  ld hl,(MemTop)
  ld (Clip),hl
  call edReset
  ld hl,(PkSave+11)
  ld (nNum),hl
  ld hl,TextBase
  ld (ProgBase),hl
  ld hl,(TextEnd)
  ld (PEnd),hl
  jp edReady
; A link error moves to column 0 of
; the row. Run committed any draft, so
; redraw the row being left. On the
; page, report on the title row and
; repaint nothing. A selection or a row
; off the page needs the page.
pLinkErr:
  ld b,a
  xor a
  ld (Pos),a
  ld a,d
  or e
  push af
  ld a,b
  ld de,Unfin
  dec a
  jr z,pLinkAt
  ld de,Dupl
  dec a
  jr z,pLinkAt
  ld de,Missing
pLinkAt:
  pop af
  push de
  jr nz,pLinkAll
  push hl
  call pRowOut
  pop hl
  ld (Cursor),hl
  call pTop
  jr nz,pLinkPg
  pop de
  call pNote
  call pDismiss
  ld de,PkHead
  call edMsg
  call pHead
  ld hl,Row
  jp pVRow
pLinkAll:
  ld (Cursor),hl
pLinkPg:
  pop de
  jp edError
pFault:
  ld hl,TextBase
pLocate:
  call lkheader
  ret z
  ld hl,(FaultNo)
  or a
  sbc hl,de
  ld hl,(after)
  jr nz,pLocate
  ld hl,(current)
  ld (Cursor),hl
  xor a
  ld (Pos),a
  ret
pReturn:
  call pkUndo
  ld hl,(Win)
  ld (Clip),hl
  jp pFresh

; A step with Shift sets the anchor if
; none is set. Any other clears it.
pSlow:
  call pFlush
  ld a,(WantCol)
  ld (Pos),a
  ld hl,(Cursor)
  ld a,(KeyArg)
  cp 2
  jr nz,pPlain
  ld de,(Anchor)
  ld a,d
  or e
  jr nz,pSingle
  ld (Anchor),hl
  jr pSingle
pPlain:
  ld de,0
  ld (Anchor),de
  cp 5
  jr z,pPaged

; One row. Leaving the page scrolls it
; by that row.
pSingle:
  ld b,1
  call pSteps
  ld (Cursor),hl
  dec b
  jr z,pShown    ; did not move
  ld a,(NavKey)
  cp 'A'
  ld a,2
  jr z,pEdge
  ld a,(Height)
pEdge:
  ld hl,Row
  cp (hl)
  jr nz,pShown
  ld b,1
  jr pTopBy

; A page of Height-2 rows keeps one row
; in common. Up moves the top as far as
; the first row, Down only while rows
; remain below the page.
pPaged:
  ld a,(Height)
  sub 2
  ld b,a
  ld c,a         ; kept by pSteps
  call pSteps
  ld (Cursor),hl
  ld b,c
  ld a,(NavKey)
  cp 'A'
  jr z,pTopBy
  ld hl,(PkTop)
  call pSteps    ; the bottom row
  ld a,b
  or a
  jr nz,pShown   ; the end is on it
  ld b,c
  call pSteps
  ld a,c
  sub b
  jr z,pShown
  ld b,a
pTopBy:
  ld hl,(PkTop)
  call pSteps
  ld (PkTop),hl
pShown:
  ld hl,(Cursor)
  jp pGoV

; Step HL by up to B rows in NavKey's
; direction. B is left as the steps not
; taken. C is kept.
pSteps:
  push bc
  ld a,(NavKey)
  cp 'A'
  jr z,pUp
  push hl
  call rowAfter
  call pAtEnd
  pop de
  jr nz,pNext
  ex de,hl
  jr pStop
pUp:
  call pPrior
  jr z,pStop
pNext:
  pop bc
  djnz pSteps
  ret
pStop:
  pop bc
  ret

; Escape, an unknown key sequence or an
; Escape alone drops the preferred
; column and any selection. Only the
; selected rows on the page are drawn
; again, each as the cursor row from
; column 0, then the cursor row in its
; window if that differs.
pEscape:
  ld hl,WantCol
  ld (hl),255
  ld hl,(Anchor)
  ld a,h
  or l
  jp z,pWait
  call pRange
  ld hl,0
  ld (Anchor),hl
  ld hl,(Cursor)
  push hl
  ld hl,(Pos)    ; and Len
  push hl
  ld hl,(Row)
  push hl
  xor a
  ld (Pos),a
  ld a,2
  ld (Row),a
  ld hl,(PkTop)
pUnRow:
  ld (Cursor),hl
  ld de,(High)
  or a
  sbc hl,de
  add hl,de
  jr nc,pUnEnd   ; past the selection
  ld de,(Low)
  or a
  sbc hl,de
  call nc,pRowOut
  ld a,(Height)
  ld hl,Row
  cp (hl)
  jr z,pUnEnd
  inc (hl)
  ld hl,(Cursor)
  call rowAfter
  call pAtEnd
  jr nz,pUnRow
pUnEnd:
  pop hl
  ld (Row),hl
  pop hl
  ld (Pos),hl
  pop hl
  ld (Cursor),hl
  jp pPlace

; After the key that ends a run, reset
; any scroll region the program left.
pAgain:
  ld de,Region
  call edMsg
  jp pShow

NavKey:   DB    0
KeyArg:   DB    0
Unfin:    DB    "Unfinished line$"
Dupl:     DB    "Duplicate label$"
Missing:  DB    "Missing label$"
Normal:   DB    27,"[0m$"
Reverse:  DB    27,"[7m$"
Line2:    DB    27,"[2;1H",27,"[$"
Region:   DB    27,"[r$"
Star:     DB    27,"[H*$"
; Messages go to the title row.
PkHead:   DB    27,"[H",27,"[K$"
