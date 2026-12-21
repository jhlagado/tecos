Draft     EQU   BzStack+64
KeyCopy   EQU   PkSrc

; Render a page containing the active
; row. Only the current draft survives
; a redraw. Other rows stream through
; the shared spelling buffer.
pShow:
  ld sp,BzStkTop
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
  ld de,Clear
  call edMsg
  ld a,(Dirty)
  or a
  jr z,pTitle
  ld e,'*'
  ld c,6
  call 5
pTitle:
  ld de,DocName
  call edMsg
  ld de,Header
  call edMsg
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
  ld a,c
  ld (Row),a
  ld a,(Height)
  dec a
  ld b,a
  call pRange
pPaint:
  push bc
  push hl
  ld de,Newline
  call edMsg
  pop hl
  push hl
  call pMark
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
  call pDraw
pBlank:
  ld de,Normal
  call edMsg
  pop hl
  pop bc
  push bc
  call rowAfter
  call pAtEnd
  pop bc
  jr z,pRedraw
  djnz pPaint
pRedraw:
  ld a,1
  call edPos
  ld de,Erase
  call edMsg
  ld hl,(Cursor)
  call pMark
  ld a,(Width)
  ld b,a
  srl a
  ld c,a
  ld a,(Pos)
  ld hl,Draft
pWindow:
  cp b
  jr c,pPlace
  sub c
  ld e,c
  ld d,0
  add hl,de
  jr pWindow
pPlace:
  inc a
  push af
  call pDraw
  ld de,Normal
  call edMsg
  pop af
  call edPos
pWait:
  call edKey
  cp 8
  jp z,pRub
  cp 13
  jp z,pSplit
  cp 27
  jp z,edEsc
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

edArrow:
  ld a,(KeyArg)
  cp 5
  jr nz,pNormal
  ld hl,0
  ld (Anchor),hl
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
  jp pGo
pToStart:
  ld a,(Pos)
  or a
  jr nz,pHome
  call pFlush
  ld hl,TextBase
  jp pGo
pNormal:
  ld a,(NavKey)
  cp 'A'
  jr z,pTravel
  cp 'B'
  jr z,pTravel
  ld hl,0
  ld (Anchor),hl
  cp 'H'
  jr z,pHome
  cp 'F'
  jr z,pLast
  cp 'C'
  jr z,pRight
  cp 'D'
  jr z,pLeft
  jp pWait
pHome:
  xor a
  jr pAt
pLast:
  ld a,(Len)
  jr pAt
pLeft:
  ld a,(Pos)
  or a
  jp z,pAcrossL
  dec a
  jr pAt
pRight:
  ld a,(Len)
  ld b,a
  ld a,(Pos)
  cp b
  jp z,pAcrossR
  inc a
pAt:
  ld (Pos),a
  ld hl,0
  ld (Anchor),hl
  call pClamp
  jp pShow

edPgUp:
  ld a,'A'
  jr pPage
edPgDn:
  ld a,'B'
pPage:
  ld (NavKey),a
  ld a,5
  ld (KeyArg),a
pTravel:
  call pFlush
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
  jr nz,pSingle
  ld a,(Height)
  sub 2
  ld b,a
  jr pStep
pSingle:
  ld b,1
pStep:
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
  djnz pStep
  jr pGo
pStop:
  pop bc
pGo:
  ld (Cursor),hl
  call pArrive
  jp pShow

; Fresh address binding, no unlink.
pRun:
  call pBind
  ld hl,0
  ld (Anchor),hl
  xor a
  ld (PkIndexV),a
  ld hl,TextBase
  ld de,PkCanon
  call lklink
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
pLinkErr:
  ld (Cursor),hl
  push af
  call pArrive
  pop af
  ld de,Unfin
  dec a
  jp z,edError
  ld de,Dupl
  dec a
  jp z,edError
  ld de,Missing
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
  jp pArrive

NavKey:   DB    0
KeyArg:   DB    0
Unfin:    DB    "Unfinished line$"
Dupl:     DB    "Duplicate label$"
Missing:  DB    "Missing label$"
Normal:   DB    27,"[0m$"
Reverse:  DB    27,"[7m$"

pAcrossL:
  call pFlush
  ld hl,(Cursor)
  call pPrior
  jp z,pShow
  ld a,255
  ld (Pos),a
  jp pGo
pAcrossR:
  call pFlush
  ld hl,(Cursor)
  call rowAfter
  call pAtEnd
  jp z,pShow
  xor a
  ld (Pos),a
  jp pGo
