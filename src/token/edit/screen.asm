; The page is rows 2 to Height. Rows
; from Stale down are out of date, and
; Stale is past Height once all are
; drawn. The cursor row is always
; current, so a key can be handled with
; the rest of the page still to draw.

; Draw the title, then the page. Reset
; what a program may have left: a scroll
; region, reverse video and the console.
; TN_ROW draws rows from ABI 6.12 if
; this call, placing the cursor at the
; home cell, succeeds. Serial, a claimed
; VDP or an earlier ROM uses function 6.
pShow:
  ld de,Region
  call edMsg
  ld a,($C007)   ; ABIMIN
  ld bc,31       ; no cells
  ld d,b
  ld e,b
  cp 12
  call nc,$BF40
  ccf
  sbc a,a        ; FFh if it draws
  ld (RowOn),a
  call pHead

; Every row is out of date. The top row
; stays while the cursor is on its page.
pPage:
  ld sp,EdStkTop
  call pTop
  call pRange
  ld hl,2        ; and Some is 0
  ld (Stale),hl

; Redraw the cursor row if its window
; moved, then place the cursor.
pRedraw:
  call pRowOut
pPlace:
  call pWin
  ld hl,HShift
  cp (hl)
  jr nz,pRedraw
  call pPos

; Draw the next stale row, if any, then
; look for a key. A key waits for the
; row in hand and no longer. A row that
; scrolled in is drawn before the poll
; that shows it. The cursor is placed
; again after the last row.
pWait:
  ld a,(Height)
  ld hl,Stale
  cp (hl)
  jr nc,pStep
  call edKey

; A key the editor does not use changes
; nothing. Any other but an escape
; sequence drops the preferred column.
; The eight commands after Return in
; Keys commit a changed row first.
pKey:
  cp 27
  jp z,edEsc
  ld b,KeyTotal
  cp 32
  jr c,pControl
  ld de,pInsert
  cp 127
  jr c,pCommand
  jr pUnused
pControl:
  ld hl,Keys
pLookUp:
  cp (hl)
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  inc hl
  jr z,pCommand
  djnz pLookUp
pUnused:
  jr pWait
pCommand:
  ld hl,WantCol
  ld (hl),255
  push de
  ld c,a
  ld a,b
  sub 4
  cp 8
  ld a,c
  jp c,pFlush    ; then the command
  ret

pStep:
  ld b,(hl)
  inc (hl)
  ld a,b
  ld (PRow),a
  ld a,(Row)
  cp b
  jr z,pSkip     ; already drawn
  ld hl,(PkTop)
  dec b
  jr pWalkIn
pWalk:
  call pNextRow
  jr z,pPast
pWalkIn:
  djnz pWalk
  ld a,(Some)
  or a
  jr z,pOther
  call pInSel
  jr nc,pSkip
pOther:
  push hl
  call pkExpand
  pop bc
  ld a,e
  sub LOW(PkLine)
  ld hl,PkLine
  ld de,0
  call pRowTo
  ld a,(Height)
  ld hl,Stale
  cp (hl)
  jp c,pPlace    ; the last
  call rawPoll
  or a
  jp z,pWait

; The key stops a paint of selected rows
; alone, as it may move the records.
  ld hl,Some
  ld (hl),0
  jp pKey

; A row left as it is sends nothing. The
; cursor goes back after the last row.
pSkip:
  ld a,(PRow)
  ld hl,Height
  cp (hl)
  jp nz,pWait
  jp pPlace

; Clear the rows after the last.
pPast:
  ld a,(PRow)
  ld e,0
  call pAtRow
  ld de,Below
  call edMsg
  ld a,(Height)
  inc a
  ld (Stale),a
  jp pPlace

; Draw the cursor row from the draft or
; its record, or from the text at HL,
; setting Len and HShift.
pRowOut:
  call pText
pRowAt:
  push hl
  ld bc,256
  ld a,13
  cpir           ; the CR
  ld a,255
  sub c
  pop hl
  call pFitLen
  call pWin
  ld (HShift),a
  ld e,a
  ld d,0
  ld a,(Row)
  ld (PRow),a
  ld bc,(Cursor)
  ld a,(Len)

; Draw row PRow from column DE of the
; text at HL, of length A, whose record
; is at BC. Note the length.
pRowTo:
  push bc
  ld b,a
  ld a,(PRow)
  push hl
  call pSlot
  ld (hl),b
  pop hl
  add hl,de
  ex (sp),hl
  call pMark
  pop hl

; Draw the text at HL on screen row PRow
; to its CR, cut to Width, a tab as a
; space. A is 80h for a selected row.
; TN_ROW writes the whole row with bit 7
; set on the text and spaces after it.
; Function 6 starts at column From.
pDraw:
  ld c,a         ; the reverse bit
  ld a,(Width)
  ld b,a
  ld a,(RowOn)
  or a
  jr nz,pCells
  push hl
  ld hl,From
  ld e,(hl)
  ld (hl),a
  ld d,a
  pop hl
  add hl,de
  ld a,b
  sub e
  ld b,a
  push hl
  push bc
  ld a,(PRow)
  call pAtRow
  pop bc
  pop hl
  ld de,Erase
  call edMsg
  ld a,c
  or a
  ld de,Reverse
  call nz,edMsg
pChar:
  call pByte
  jr z,pUnmark
  call pOut
  djnz pChar
pUnmark:
  ld a,c
  or a
  ret z
  ld de,Normal
  jp edMsg

; The cells go to PkLine, where the text
; may already lie: each byte is read
; before its cell is written. B+1
; spaces then reach the last column.
pCells:
  ld de,PkLine
  push de
pCell:
  call pByte
  jr z,pPad
  or c
  ld (de),a
  inc de
  djnz pCell
pPad:
  inc b
  ld a,' '
pPadCh:
  ld (de),a
  inc de
  djnz pPadCh
  pop hl
  ld e,b         ; column 0
  dec b          ; cut at the edge

  ld a,(PRow)
  ld d,a

; TN_ROW: B cells from HL on row D from
; column E. Only a program can change
; what pShow found.
pRowSvc:
  dec d
  ld c,31
  jp $BF40

; The byte at HL as a cell, a tab as a
; space, and HL past it. Z at the CR.
pByte:
  ld a,(hl)
  inc hl
  cp 13
  ret z
  cp 9
  ret nz
  add a,' '-9    ; NZ
  ret

; Place the cursor at column E from 0
; of screen row Row, or row A at pAtRow.
pPos:
  ld a,(Row)
pAtRow:
  ld d,a
  ld b,0
  ld a,(RowOn)
  or a
  jr nz,pRowSvc
  ld a,d
  ld (PRow),a
  ld a,e
  inc a
  jp edPos

; A window start and E screen column
; for Pos. The window moves by half.
pWin:
  ld a,(Width)
  ld b,a
  ld a,(Pos)
  ld d,a
pWinCol:
  cp b
  jp c,pWinEnd
  ld c,b
  srl c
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

; Clear the title row in normal video,
; then take Width and Height from the
; console, one column short of the last.
pTitle:
  ld de,PkHead
  call edMsg
  ld c,0
  call $BF40
  ld a,h
  ld (Console),a
  or a
  jr nz,pSize
  ld hl,$1850
; PkLens has room for 24 rows.
pSize:
  ld a,24
  cp h
  jr nc,pSizeOk
  ld h,a
pSizeOk:
  dec l
  ld (Width),hl
  ret

; The title: column 1 for the change
; mark, the name, and the keys only if
; the whole title fits the width.
pHead:
  call pTitle
  ld a,(Dirty)
  or a
  ld a,' '
  jr z,pFlag
  ld a,'*'
pFlag:
  call pOut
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
  call pTitle    ; L the width
  ld b,l
  pop de
pNoteCh:
  ld a,(de)
  cp '$'
  ret z
  call pOut
  inc de
  djnz pNoteCh
  ret

; Look for a key during long work. BDOS
; function 11 keeps one for the next
; read. Only AF changes.
pLook:
  push hl
  push de
  push bc
  ld c,11
  jr pCall5

; Write A. Only AF changes.
pOut:
  push hl
  push de
  push bc
  ld e,a
  ld c,6
pCall5:
  call 5
  pop bc
  pop de
  pop hl
  ret

; Discard the keys already waiting, so
; none dismisses a message unseen. Then
; read the key that does and drain an
; escape sequence to its final byte.
pDismiss:
  call rawPoll
  or a
  jr nz,pDismiss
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

; HL at the length of screen row A.
pSlot:
  ld hl,PkLens-2
  add a,l
  ld l,a
  ret nc
  inc h
  ret

; Up and Down keep the preferred column.
; Every other arrow key resets it.
edArrow:
  ld b,a         ; NavKey
  cp 'C'
  jp c,pTravel
  ld hl,WantCol
  ld (hl),255
  ld a,(KeyArg)
  cp 5
  ld a,b
  jr nz,pNormal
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
  ld hl,(Win)
  jr pGo
pNormal:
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

; Move within the row, clearing any
; selection.
pAt:
  ld (Pos),a
  ld hl,(Anchor)
  ld a,h
  or l
  jp z,pPlace
  call pClear
  jp pRedraw

; To row HL, at either end.
pGo:
  ld (Cursor),hl
  call pClear
  jp pPage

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
  call pNextRow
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

edPgUp:
  ld a,'A'
  jr pPaging
edPgDn:
  ld a,'B'
pPaging:
  ld (NavKey),a
  ld a,5
  ld (KeyArg),a

; Vertical moves keep WantCol. A plain
; step with nothing selected, changed or
; shifted moves only the cursor. Pos
; changes only once a commit succeeds.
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
  ld hl,Changed
  or (hl)
  ld hl,HShift
  or (hl)
  jr z,pFrom

; Commit, and leave a shifted row at
; offset 0. A plain step then clears a
; selection.
  call pFlush
  ld a,(KeyArg)
  cp 5
  jp z,pPaged
  or a
  push af
  call pUnshift
  pop af
  jr nz,pExtend
  call pClear
  jr z,pFrom
  jr pForce

; A Shift step sets the anchor if none
; is set. Stepping back into the
; selection redraws the row being left
; and any other step the row reached.
pExtend:
  ld hl,(Anchor)
  ld a,h
  or l
  jr nz,pMarked
  ld hl,(Cursor)
  ld (Anchor),hl
  call pRange
  call pRowOut
pMarked:
  ld hl,(Cursor)
  ld b,1
  call pSteps
  dec b
  jr z,pFrom     ; cannot move
  call pInSel
  push af
  ex de,hl
  call pSpan     ; with the row ahead
  pop af
  jr nc,pForce
  call pRowOut
  jr pFrom

; No window starts at 255, so pPlace
; will draw the cursor row.
pForce:
  ld a,255
  ld (HShift),a

; Step. At a page edge scroll one row
; below the title and draw the new row.
pFrom:
  ld a,(WantCol)
  ld (Pos),a
  ld hl,(Cursor)
  ld a,(NavKey)
  cp 'A'
  jr z,pVUp
  call pNextRow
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
  ld hl,Stale
  cp (hl)        ; no length yet
  jp nc,pRedraw
  call pSlot
  ld a,(hl)
  call pFitLen
  jp pPlace
pVStay:
  ld a,(Len)
  call pFitLen
  jp pPlace

; Bring a row in at the bottom or top.
pScrUp:
  ld hl,(PkTop)
  call rowAfter
  ld (PkTop),hl
  ld a,2

; Remove screen row A. What came up from
; below leaves the last row stale.
pClose:
  ld b,'M'
  call pShift
  ldir
  ld hl,Stale
  ld a,(hl)
  cp 3
  jr c,pMoved
  dec (hl)
  inc hl
  ld (hl),0      ; Some
pMoved:
  jp pRedraw
pScrDn:
  ld hl,(Cursor)
  ld (PkTop),hl
  ld a,2

; Open an empty row at screen row A.
pOpen:
  ld b,'L'
  call pShift
  add hl,bc
  dec hl
  ld d,h
  ld e,l
  dec hl
  lddr
  jr pMoved

; Send ESC [ and B at screen row A. DE
; is left at the row's length, HL at the
; next and BC as 23, enough for a move
; from any row. PkLens has room for it.
pShift:
  ld (PRow),a
  push bc
  ld e,0
  call pAtRow
  ld de,EscSeq
  call edMsg
  pop af         ; B, the letter
  call pOut
  ld a,(PRow)
  call pSlot
  ld d,h
  ld e,l
  inc hl
  ld bc,23
  ret

; Fresh address binding, no unlink.
; Commits leave unused names for Run,
; swept before rebinding needs room.
pRun:
  ld a,(Unswept)
  or a
  call nz,pkSweep
  call pClear
  call pBind
  call lklink
  or a
  jp nz,pLinkErr
; The clipboard and the loader's stack
; go over the row index.
  ld (PkIndexV),a

; The clipboard waits below the names and
; the strings start below it. If it clears
; what KeepTop bounds, the editor stays in
; memory during the run, below the cells.
; If not, they start above the stack.
  call pClipLen
  ld hl,(MemTop)
  sbc hl,bc
  push hl
  ld de,KeepTop
  sbc hl,de
  ld hl,KeepAt+SwapLen
  jr nc,pStart
  ld hl,RunFoot
pStart:
  ld (ClipAt),hl

; The cells must fit below the clipboard.
; The arrays, the frames and the strings
; share what is left.
  call pVars
  inc hl         ; zeroing them passes
  inc hl         ; the end by one or two
  pop de
  push de
  ex de,hl
  sbc hl,de
  jp c,pNoRoom

; A changed program is saved before a run
; without the editor in memory, as the card
; may fail before the run ends. If it is
; not saved, it does not run.
  ld a,(ClipAt+1)
  cp HIGH(RunFoot)
  ld a,(Dirty)
  call z,pRunSave
  call pClipLen
  pop de
  ld (Clip),de
  ld hl,(Base)
  call pMove

; Set the variables here, as the editor
; has the room for it.
  ld hl,RunVars
  ld de,RunVars+1
  ld bc,VarsLen-1
  ld (hl),0
  ldir
  ld h,b
  ld l,b         ; BC is 0
  ld (RT_COL),hl
  ld (FaultNo),hl
  ld a,l
  ld (errCode),a
  inc a
  ld (Running),a
  ld a,16
  ld (BrCount),a
  call pVars
  ld (VarBase),de
  ld (StrBase),bc
  ld (Varend),hl
  push hl
  or a
  sbc hl,de
  inc hl
  ld (CellLen),hl
  pop hl
  push hl
  sbc hl,bc
  ld (StrLen),hl
  ld hl,VStk
  ld (RT_CTX+8),hl
  pop de         ; the end of the cells

; The frames take 512 bytes, or 1,024 if
; 8 KB are free, or all there is.
  ld hl,(Clip)
  ld (RT_CTX+12),hl
  or a
  sbc hl,de
  ld bc,512
  ld a,h
  cp 32
  jr c,pFrames
  ld b,4
pFrames:
  or a
  sbc hl,bc
  ld hl,(Clip)
  jr c,pFramed
  ex de,hl
  add hl,bc
pFramed:
  ld (RT_CTX+10),hl
  ld (RT_CTX+20),hl
  ld (RT_CTX+6),hl

; The interpreter waits in memory, or the
; card has it. Find where the editor can
; go for the load: to where it waits
; during the run, or up against the
; clipboard, clear of what must be there
; when the program starts.
  call pHeld
  jp z,goKept
  ld hl,(Clip)
  ld de,KeepTop
  or a
  sbc hl,de
  ld hl,KeepAt
  jr nc,pStay
  ld hl,(Clip)
  ld de,SwapLen
  or a
  sbc hl,de
  ld de,RunIdle
  sbc hl,de
  add hl,de
  jr nc,pSaveAt
  ld h,0
  jr pSaveAt
pStay:
  ld (Base),de
pSaveAt:
  ld (SaveAt),hl
  jp goRun

; Save the program if A is not 0, showing
; its name. An untitled one asks for it.
pRunSave:
  or a
  ret z
  ld de,SaveMsg
  call pNote
  ld de,DocName
  call edMsg
  call docFile
  jp saveDoc

; DE where the cells start, BC where those
; of strings start and HL where they end.
pVars:
  ld hl,(ClipAt)
  push hl
  ld bc,(nNum)   ; numbers and strings
  ld a,b
  ld b,0
  add hl,bc
  add hl,bc
  add hl,bc
  add hl,bc
  push hl
  ld c,a
  add hl,bc
  add hl,bc
  add hl,bc
  pop bc
  pop de
  ret

; BC, the length of the clipboard while
; editing, with carry clear.
pClipLen:
  ld hl,(Clip)
  ld bc,(Base)
  or a
  sbc hl,bc
  ld b,h
  ld c,l
  ret

; Bring the clipboard back to Base.
pClipDn:
  ld hl,(MemTop)
  ld de,(Clip)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld hl,(Base)
  push hl
  add hl,bc
  ld (Clip),hl
  pop hl
  ex de,hl
  jp pMove

; A link error moves to column 0 of
; the row. Run committed any draft.
pLinkErr:
  push af
  push hl
  call pUnshift
  pop hl
  ld (Cursor),hl
  xor a
  ld (Pos),a
  pop af
  ld de,Unfin
  dec a
  jr z,pLinkAt
  ld de,Dupl
  dec a
  jr z,pLinkAt
  ld de,NoLabel
pLinkAt:
  jp edError
pFault:
  ld hl,(Win)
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

; Draw a shifted cursor row at offset 0
; before the cursor leaves it.
pUnshift:
  ld a,(HShift)
  or a
  ret z
pColumn0:
  xor a
  ld (Pos),a
  jp pRowOut

; A page of Height-2 rows keeps one row
; in common. Up moves the top as far as
; the first row, Down only while rows
; remain below the page.
pPaged:
  call pClear
  ld a,(WantCol)
  ld (Pos),a
  ld hl,(Cursor)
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
  jp pPage

; Step HL by up to B rows in NavKey's
; direction. B is left as the steps not
; taken. C is kept.
pSteps:
  push bc
  ld a,(NavKey)
  cp 'A'
  jr z,pUp
  push hl
  call pNextRow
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
; column and any selection.
pEscape:
  ld hl,WantCol
  ld (hl),255
  call pClear
  jp z,pWait
  jp pRedraw

; Clear any selection, with Z if there
; is none. If the page is current, only
; the selected rows on it are drawn
; again. The cursor row is the caller's.
pClear:
  ld hl,(Anchor)
  ld a,h
  or l
  ret z
  ld hl,0
  ld (Anchor),hl
  ld hl,Stale
  ld a,(Height)
  sub (hl)
  sbc a,a        ; FFh if current
  ld h,a
  ld l,2
  ld (Stale),hl
  or l
  ret

; Back from a prompt or a message. Put
; the title right and leave the page as
; it is. A fresh document, or a cursor
; off the page, needs the page.
pBack:
  ld sp,EdStkTop
  call pHeadOn
  ld hl,Row
  jp pVRow
pHeadOn:
  ld a,(PkTop+1)
  inc a
  jp z,pShow
  call pHead
  call pTop
  ret z
  jp pPage

; Control keys and their commands. The
; eight from Ctrl-R to Ctrl-T commit a
; changed row first.
Keys:     DB    8
          DW    pRub
          DB    13
          DW    pSplit
          DB    18
          DW    pRun
          DB    3
          DW    pYank
          DB    22
          DW    pPaste
          DB    24
          DW    pCut
          DB    25
          DW    pKill
          DB    2
          DW    bcLaunch
          DB    6
          DW    pFind
          DB    20
          DW    pReplace
          DB    15
          DW    edOpen
          DB    17
          DW    edQuit
          DB    19
          DW    edSave
KeyTotal EQU   13
; Nonzero while TN_ROW draws the rows.
; The first page row out of date, and
; nonzero to draw only selected rows.
; The two are set as one word.
; The first column to draw through
; function 6, 0 again once used.
NoLabel:  DB    "Missing label$"
Normal:   DB    27,"[0m$"
Reverse:  DB    27,"[7m$"
Below:    DB    27,"[J$"
Region:   DB    27,"[r$"
Star:     DB    27,"[H*$"
; Messages go to the title row.
PkHead:   DB    27,"[0m",27,"[H"
Erase:    DB    27,"[K$"
