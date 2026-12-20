; A selection includes the anchor and
; cursor lines. Keep whole line bounds
; in [SelLo,SelHi), excluding ^Z.

Anchor    EQU   EdSpaceX+10
SelLo     EQU   EdSpaceX+12
SelHi     EQU   EdSpaceX+14
Clip:     DW    0
ClipLen:  DW    0
NavKey    EQU   EdSpaceX+16
KeyArg    EQU   EdSpaceX+17

edRange:
  ld hl,(Anchor)
  ld de,(LinePtr)
  ld a,h
  or l
  jr nz,edOrder
  ld h,d
  ld l,e
edOrder:
  or a
  sbc hl,de
  add hl,de
  jr c,edSorted
  ex de,hl
edSorted:
  ld (SelLo),hl
  ex de,hl
  call edEnd
  cp 13
  jr nz,edLimit
  inc hl
edLimit:
  ld (SelHi),hl
  ret

; Copy the range with a final CR even
; when the file lacks one. Check room
; before changing the old clipboard.

edCopy:
  call edRange
  ld de,(SelLo)
  or a
  sbc hl,de
  jp z,edShow
  ld b,h
  ld c,l
  ld hl,(SelHi)
  dec hl
  ld a,(hl)
  cp 13
  jr z,edCount
  inc bc
edCount:
  ld hl,(6)
  or a
  sbc hl,bc
  jp c,edFull
  ld de,(TextEnd)
  or a
  sbc hl,de
  jp c,edFull
  jp z,edFull
  add hl,de
  ld (Clip),hl
  ld (ClipLen),bc
  ex de,hl
  ld hl,(SelLo)
  ldir           ; last may be ^Z
  dec de
  ld a,13
  ld (de),a
  ret

edFull:
  ld de,MsgMem
  jp edError
edCut:
  call edCopy
  jr edDrop
edYank:
  call edCopy
  jp edShow
edKill:
  call edRange
edDrop:
  call edRemove
  jp edShow

; Move the tail including ^Z down.
; No byte beyond the terminator moves.

edRemove:
  ld de,(SelLo)
  ld (Cursor),de
  ld (LinePtr),de
  ld hl,(SelHi)
  or a
  sbc hl,de
  ret z
  ld de,(SelHi)
  ld hl,(TextEnd)
  or a
  sbc hl,de
  inc hl
  ld b,h
  ld c,l
  ex de,hl
  ld de,(SelLo)
  ldir
  dec de
  ld (TextEnd),de
  ld a,1
  ld (Dirty),a
  ret

edPaste:
  ld bc,(ClipLen)
  ld a,b
  or c
  jp z,edWait
  ld hl,(TextEnd)
  add hl,bc
  jp c,edFull
  ld de,(Clip)
  or a
  sbc hl,de
  jp nc,edFull
  add hl,de
  push hl
  ld hl,(TextEnd)
  ld de,(LinePtr)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  inc bc
  ld hl,(TextEnd)
  pop de
  ld (TextEnd),de
  lddr
  ld hl,(Clip)
  ld de,(LinePtr)
  ld (Cursor),de
  ld bc,(ClipLen)
  ldir
  ld a,1
  ld (Dirty),a
  jp edShow

; Reverse video marks whole lines.
; HL is the line start, including for
; a horizontally scrolled cursor row.

edMark:
  ld de,(Anchor)
  ld a,d
  or e
  ret z
  push hl
  ld de,(SelLo)
  or a
  sbc hl,de
  pop hl
  ret c
  push hl
  ld de,(SelHi)
  or a
  sbc hl,de
  pop hl
  ret nc
  push hl
  ld de,Reverse
  call edMsg
  pop hl
  ret
Reverse:  DB    27,"[7m$"
Normal:   DB    27,"[0m$"

; Bound the continuation wait so Esc
; alone cancels without eating a key.
edMore:
  ld b,0
edPoll:
  push bc
  call rawPoll
  pop bc
  or a
  ret nz
  djnz edPoll
  jp edShow

edEsc:
  call edMore
  cp '['
  jr z,edCSI
  cp 'O'
  jp nz,edShow
edCSI:
  xor a
  ld (KeyArg),a
  call edMore
  cp '@'
  jr nc,edFinal
  cp '1'
  jr z,edMod
  ld (KeyArg),a
  call edMore
  cp '~'
  jr nz,edIgnore
  ld a,(KeyArg)
  cp '5'
  jp z,edPgUp
  cp '6'
  jp z,edPgDn
  cp '3'
  jp z,edDelete
  jp edWait

; A modifier must be exactly 1;2 or
; 1;5. Drain unknown sequences through
; their final byte without editing.
edMod:
  call edMore
  cp ';'
  jr nz,edIgnore
  call edMore
  cp '2'
  jr z,edModOk
  cp '5'
  jr nz,edIgnore
edModOk:
  sub '0'
  ld (KeyArg),a
  call edMore
edFinal:
  cp 'A'
  jr c,edIgnore
  ld (NavKey),a
  jr edArrow
edIgnore:
  cp '@'
  jp nc,edWait
  call edMore
  jr edIgnore

edArrow:
  ld hl,(Cursor)
  cp 'H'
  jp z,edFirst
  cp 'F'
  jp z,edLast
  sub 'A'
  cp 4
  jp nc,edShow
  ld a,(KeyArg)
  cp 2
  jp z,edShift
  cp 5
  jr z,edCtrl
  or a
  jp nz,edShow

; The matrix sends a plain arrow for
; Ctrl-arrow. Read the modifier row
; into the idle formatter's workspace.

  ld hl,DecBuf
  ld c,6         ; KEYS
  call $BF40
  ld a,(DecBuf)
  bit 1,a
  jr z,edPlain
edCtrl:
  ld a,(NavKey)
  cp 'A'
  jp z,edPgUp
  cp 'B'
  jp z,edPgDn
  ld hl,(Cursor)
  cp 'C'
  jr z,edToEnd
  call edHome
  ld de,TextBase
  jr edEdge
edToEnd:
  call edEnd
  ld de,(TextEnd)
edEdge:
  ld bc,(Cursor)
  or a
  sbc hl,bc
  add hl,bc
  jp nz,edMove
  ex de,hl
  jp edMove

edPgUp:
  ld a,'A'
  jr edPages
edPgDn:
  ld a,'B'
edPages:
  ld (NavKey),a
  ld a,(Height)
  dec a
  ld b,a
  jr edTravel

edPlain:
  ld hl,(Cursor)
  ld a,(NavKey)
  cp 'C'
  jp z,edRight
  cp 'D'
  jp z,edLeft
  ld b,1
edTravel:
  ld hl,(Anchor)
  ld a,h
  or l
  jr nz,edSlow
  ld a,b
  jr edUnmark
edSlow:
  xor a
edUnmark:
  ld (StepRows),a
  ld hl,0
  ld (Anchor),hl
  jr edSteps
edShift:
  xor a
  ld (StepRows),a
  ld a,(NavKey)
  cp 'C'
  jp nc,edShow
  ld hl,(Anchor)
  ld a,h
  or l
  jr nz,edMarked
  ld hl,(LinePtr)
  ld (Anchor),hl
edMarked:
  ld b,1
edSteps:
  ld hl,(LinePtr)
  ld a,(NavKey)
  cp 'A'
  jr z,edPrev
edNext:
  call edEnd
  cp 26
  jr z,edStop
  inc hl
  djnz edNext
  jr edVert
edStop:
  call edHome
  jr edVert
edPrev:
  ld de,TextBase
  or a
  sbc hl,de
  add hl,de
  jr z,edVert
  dec hl
  call edHome
  djnz edPrev
edVert:
  ld bc,(WantCol)
  ld a,b
  and c
  inc a
  jr nz,edAcross
  push hl
  ld hl,(Cursor)
  ld de,(LinePtr)
  or a
  sbc hl,de
  ld (WantCol),hl
  ld b,h
  ld c,l
  pop hl
edAcross:
  ld a,b
  or c
  jr z,edArrive
  ld a,(hl)
  cp 13
  jr z,edArrive
  cp 26
  jr z,edArrive
  inc hl
  dec bc
  jr edAcross
edArrive:
  ld (Cursor),hl
  ld a,(StepRows)
  cp 1
  jp nz,edPaint

; Plain Up or Down inside the window
; can reuse the visible rows unless
; the previous line was scrolled.
  ld hl,(PageX)
  ld de,(LinePtr)
  or a
  sbc hl,de
  jp nz,edPaint
  ld hl,(Cursor)
  call edHome
  ld de,(LinePtr)
  or a
  sbc hl,de
  add hl,de
  jp z,edPaint
  ld a,(Row)
  jr c,edHigher
  ld b,a
  ld a,(Height)
  cp b
  jp z,edPaint
  ld a,b
  inc a
  jr edSetRow
edHigher:
  cp 2
  jp z,edPaint
  dec a
edSetRow:
  ld (Row),a
  ld (LinePtr),hl
  ld (PageX),hl
  jp edOnRow
StepRows  EQU   EdSpaceX+18
