; Empty document always has one row.
; Draft, transaction backup and search
; fields share the idle runtime stack.
; A build returns here, so reset any
; scroll region first.
pNew:
  ld de,Region
  call edMsg

; TN_ROW draws the rows from ABI 6.12 if
; a first call, placing the cursor at
; the home cell, succeeds. Serial, a
; claimed VDP or an earlier ROM leaves
; function 6.
  ld a,($C007)   ; ABIMIN
  cp 12
  ccf
  sbc a,a
  ld (RowOn),a   ; FFh from 6.12
  ld de,$0100    ; row 1, column 0
  ld b,e         ; no cells
  call nz,pRowSvc
  call pkInit
  ld hl,TextBase
  ld (Cursor),hl
  ld (hl),3
  inc hl
  ld (hl),255
  inc hl
  ld (hl),255
  inc hl
  call pSetEnd
  jp pFresh
pSetEnd:
  ld (TextEnd),hl
  ld (hl),0
  inc hl
  ld (hl),0
  ret

; A failed Open restores the previous
; dictionary. Old rows remain in place.
pLoad:
  call ioRead
  ld hl,LoadTop
  ld de,PkState
  call pState
  ld a,1
  ld (Loading),a
  ld hl,(MemTop)
  push hl
  call pkInit
  pop hl
  ld (Win),hl
  ld (MemTop),hl
  call pStage
  xor a
  ld (WasCR),a
pLine:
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
  ld hl,(Clip)
  call pkReloc
  ld hl,(Stage)
  ld de,(NewTail)
  ex de,hl
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ex de,hl
  ld de,TextBase
  ldir
  ex de,hl
  call pSetEnd
  inc hl
  ld (LResv),hl
  xor a
  ld (Loading),a
  ld (Rebind),a
  ld (Unswept),a
  ld (Pos),a
  ld hl,0
  ld (Anchor),hl
  ld hl,TextBase
  ld (Cursor),hl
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
  ld bc,57
  ldir
  ret

; Stream ASCII with CRLF between rows.
; The compiler hashes the same stream.
pSave:
  ld a,1
  jr pStream
pHash:
  xor a
pStream:
  ld (WriteOut),a
  ld hl,$FFFF
  ld (Sum),hl
  ld hl,TextBase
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
pAtEnd:
  ld de,(TextEnd)
  or a
  sbc hl,de
  add hl,de
  ; ADD does not change the zero flag.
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
  ld bc,57
  ldir
  ld a,1
  ld (Staging),a
pSpace:
  ld hl,(TextEnd)
  inc hl
  inc hl
  ld (Stage),hl
  ld (NewTail),hl
  ret
pAppend:
  ld hl,(NewTail)
  call pkStage
  jr c,pFull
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
  ld sp,(RetSP)
  ld hl,(RetPC)
  push hl
  jr pStage
pNoRoom:
  ld de,MsgMem
  jp edError
pLong:
  ld de,MsgLong
  jp edError
Staging:  DB    0
RetSP:    DW    0
RetPC:    DW    0
Loading:  DB    0
WriteOut: DB    0
WasCR:    DB    0
Sum:      DW    0
NewTail:  DW    0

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
  jp pClamp

; HL new top of the dictionary. Move
; in the direction safe for overlap.
; The old keys stay live until Open or
; the clipboard replacement succeeds.
pkReloc:
  ex de,hl
  ld hl,(Win)
  ld bc,(MemTop)
  or a
  sbc hl,bc
  ld b,h
  ld c,l
  ex de,hl
  push hl
  or a
  sbc hl,bc
  jr c,pFull
  push hl
  ld de,(TextEnd)
  inc de
  inc de
  or a
  sbc hl,de
  jr c,pFull
  pop de
  pop hl
  ld (Win),hl
  ld hl,(MemTop)
  ld (MemTop),de
  xor a
  ld (PkIndexV),a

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
