; Draft, transaction backup and search
; fields share the idle runtime stack.

; Rows stage at the foot of the gap and
; new names below the old ones. A failed
; Open restores the previous dictionary.
; Old rows remain in place until the end.
edLoad:
pLoad:
  call ioRead
  ld hl,LoadTop
  ld de,PkState
  call pState
  ld a,1
  ld (Loading),a
  ld hl,(MemTop)
  ld (Win),hl
  call pkInit
  call pStage
  xor a
  ld (WasCR),a
pLine:
  ld hl,(NewTail)
  call pSpareN
  ld hl,PkLine
pRead:
  push hl
  call ioGet
  pop hl
  cp 26
  jr z,pEof
  cp 10
  jr nz,pNotLF
  ld a,(WasCR)
  or a
  jr z,pBreak
  xor a
  ld (WasCR),a
  jr pRead
pNotLF:
  ld b,a
  xor a
  ld (WasCR),a
  ld a,b
  cp 13
  jr nz,pAscii
  ld (WasCR),a
pBreak:
  ld (hl),13
  call pAppend
  jr pLine
pAscii:
  cp 9
  jr z,pStore
  cp 32
  jp c,ioError
  cp 127
  jp nc,ioError
pStore:
  ld (hl),a
  ld de,PkLine+255
  or a
  sbc hl,de
  jp nc,pLong
  add hl,de
  inc hl
  jr pRead
pEof:
  ld (hl),13
  call pAppend

; The names wait in the line buffers while
; the rows move to the top of memory.
  ld hl,(Win)
  ld de,(MemTop)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  push bc
  ex de,hl
  ld de,PkLine
  call pMove
  ld hl,(NewTail)
  ld de,(Stage)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld hl,(TextEnd)
  or a
  sbc hl,bc
  ld (Win),hl
  ld (Cursor),hl
  ex de,hl
  call pMove
  pop bc
  ld hl,(Win)
  or a
  sbc hl,bc
  ld (MemTop),hl
  ex de,hl
  ld hl,PkLine
  call pMove
  xor a
  ld (Loading),a
  ld (Rebind),a
  ld (Unswept),a
  ld (Pos),a
  ld h,a
  ld l,a
  ld (Anchor),hl
  call pFresh
  ld hl,FileFCB
  jp docSet

; An error keeps the top row and drops
; the preferred column.
pCancel:
  ld hl,WantCol
  ld (hl),255
  push de
  call pRevert
  pop de
  ret

; Restore the dictionary an Open or a
; staged replacement started from.
pRevert:
  ld a,(Loading)
  ld hl,Staging
  or (hl)
  ret z
  xor a
  ld (Loading),a
  ld (hl),a
  ld hl,PkState
  ld de,LoadTop
pState:
  ld bc,StLen
  ldir
  ret

; Stream ASCII with CRLF between rows.
; The compiler hashes the same stream.
pSave:
  ld a,1
  jr pStream
bcHash:
pHash:
  xor a
pStream:
  ld (WriteOut),a
  ld hl,$FFFF
  ld (Sum),hl
  ld hl,(Win)
pSaveRow:
  ld a,(Changed)
  or a
  jr z,pStored
  ld de,(Cursor)
  or a
  sbc hl,de
  add hl,de
  jr nz,pStored
  call rowAfter
  push hl
  ld hl,Draft
  call pCopy
  call pSpare
  call pkScan
  jr c,pDraft
  ld hl,(PkStart)
  call pkExpand
  call pkUndo
pDraft:
  ld hl,PkLine
  ld de,KeyCopy
  ld bc,256
  ldir
  pop hl
  jr pEmit
pStored:
  call pkExpand
pEmit:
  push hl
  ld hl,PkLine
pSaveCh:
  ld a,(hl)
  cp 13
  jr z,pSep
  call pSend
  inc hl
  jr pSaveCh
pSep:
  pop hl
  call pAtEnd
  jr z,pFinish
  ld a,13
  call pSend
  ld a,10
  call pSend
  jr pSaveRow
pFinish:
  ld a,(WriteOut)
  or a
  ret nz
  ld a,26
  ld hl,(Sum)
  jp bcByte
pSend:
  push hl
  ld b,a
  ld a,(WriteOut)
  or a
  ld a,b
  jr z,pCrc
  call ioPut
  pop hl
  ret
pCrc:
  ld hl,(Sum)
  call bcByte
  ld (Sum),hl
  pop hl
  ret

; Validate all offsets before moving
; any byte of the live document.
; ADD does not change the zero flag.

; From the row at HL to the next, with
; Z past the last.
pNextRow:
  call rowAfter
pAtEnd:
  ld de,(TextEnd)
  or a
  sbc hl,de
  add hl,de
  ret
pStage:
  ld a,(Loading)
  or a
  jr nz,pSpace
  pop hl
  ld (RetPC),hl
  ld (RetSP),sp
  push hl
  ld hl,LoadTop
  ld de,PkState
  call pState
  ld a,1
  ld (Staging),a
; The staged rows overlay the row index.
; Low and High no longer bound the rows
; a cleared selection left to draw.
pSpace:
  xor a
  ld (PkIndexV),a
  ld (Some),a
  ld hl,(Clip)
  ld (Stage),hl
  ld (NewTail),hl
  ret
pAppend:
  ld hl,(NewTail)
  call pkStage
  jr c,pFull
  call pLook
  ld hl,(PkTail)
  ld de,(PkStart)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld de,(NewTail)
  add hl,de
  ld (NewTail),hl
  call pRoom
  ld hl,(PkStart)
  ldir
  ret

; HL bytes of growth above DE must end
; below MemTop without passing FFFFh.
pGrow:
  add hl,de
  jr c,pFull
  ld bc,(MemTop)
  sbc hl,bc
  ret c
  jr pFull
pRoom:
  push de
  ld de,(MemTop)
  or a
  sbc hl,de
  pop de
  ret c

; Out of room while staging, with names
; perhaps unused: restore the snapshot,
; sweep, and stage again from the same
; caller. The sweep clears Unswept, so
; a second failure reports.
pFull:
  ld a,(Unswept)
  ld hl,Staging
  and (hl)
  jr z,pNoRoom
  call pRevert
  call pkSweep
pAgain:
  ld sp,(RetSP)
  ld hl,(RetPC)
  push hl
  jp pStage
; The room that the interpreter takes may
; be enough. Give it up and stage again
; from the same caller, which may hold
; addresses in the clipboard.
pNoRoom:
  ld a,(Staging)
  or a
  jr z,pNoMem
  call pHeld
  jr nz,pNoMem
  call pRevert
  ld hl,(Clip)
  call pLetGo
  jr pAgain
pNoMem:
  ld de,MsgMem
  jp edError
pLong:
  ld de,MsgLong
  jp edError

; Z if the interpreter waits in memory.
pHeld:
  ld a,(Base+1)
  cp HIGH(KeepTop)
  ret

; What scans a row without staging it, and
; Open, cannot start again when room runs
; out. Before each row, give up the
; interpreter unless 1,280 bytes are free,
; more than a row, its growth and its new
; names take. The gap is in use up to HL
; from pSpareN.
pSpare:
  ld hl,(Clip)
pSpareN:
  call pHeld
  ret nz
  ex de,hl
  ld hl,(MemTop)
  or a
  sbc hl,de
  ld a,h
  cp 5
  ret nc
  ex de,hl

; Give up the interpreter. What the gap
; holds up to HL, the clipboard and the
; rows an Open has staged, moves down to
; Foot. The next Run needs the card.
pLetGo:
  ld de,KeepTop
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ld hl,Foot
  ld (Base),hl
  ex de,hl
  call pMove
  ld hl,(Stage)
  call pLower
  ld (Stage),hl
  ld hl,(NewTail)
  call pLower
  ld (NewTail),hl
  ld hl,(Clip)
  call pLower
  ld (Clip),hl
  ld (LResv),hl
  ld (PkState+34),hl
  xor a
  ld (PkIndexV),a
  ret
pLower:
  ld de,Foot-KeepTop
  add hl,de
  ret

; Change the display only once the
; file transaction has committed.
pSaved:
  ld a,(Changed)
  or a
  ret z
  ld hl,KeyCopy
  ld de,Draft
  ld bc,256
  ldir
  jp pRowOut

; Move BC bytes from HL to DE in the
; direction safe for overlap.
pMove:
  ld a,b
  or c
  ret z
  or a
  sbc hl,de
  add hl,de
  ret z
  jr c,pkHigher
  ldir
  ret
pkHigher:
  add hl,bc
  dec hl
  ex de,hl
  add hl,bc
  dec hl
  ex de,hl
  lddr
  ret
