; Documents: Open, Save and the name.

edOpen:
  call edAsk
  ld de,OpenMsg
  call edName
  call edLoad
  jp edShow
edLoad:
  jp pLoad
edSave:
  ld de,SaveMsg
  call edName
  call saveDoc
  jp edShow
saveDoc:
  call ioWrite
  call pSave
edSaved:
  call ioCommit
  call pSaved
  call ioTarget
  ld hl,FileFCB
  jp docSet
edClean:
  xor a
  ld (Dirty),a
  ret

edName:
  call pNote
  ld a,b         ; the room left
  cp 14
  jr c,edRoom
  ld a,14
edRoom:
  call getLine
  ld hl,INBUF+1
  ld b,(hl)
  inc hl
  ld a,b
  or a
  jp z,edShow
  jp ioName

; Fill the control block with the name of
; the document, or ask for one if it is
; untitled.
docFile:
  ld hl,DocName
  ld a,(DocName+1)
  cp 'n'         ; mixed-case Untitled
  ld de,SaveMsg
  jr z,edName
  ld a,'$'
  ld bc,15
  cpir
  ld a,14
  sub c
  ld b,a
  ld hl,DocName
  jp ioName

; Keep the document name separately
; from BASIC's reusable file slot.
; HL points to the successful FCB.

docSet:
  ld de,DocName
  ld a,(hl)
  or a
  jr z,docBase
  add a,'A'-1
  ld (de),a
  inc de
  ld a,':'
  ld (de),a
  inc de
docBase:
  inc hl
  ld b,8
  call docPart
  ld a,(hl)
  and $7F
  cp 32
  jr z,docEnd
  ld a,'.'
  ld (de),a
  inc de
  ld b,3
  call docPart
docEnd:
  ld a,'$'
  ld (de),a
  jp edClean
docPart:
  ld a,(hl)
  inc hl
  and $7F
  cp 32
  jr z,docNext
  ld (de),a
  inc de
docNext:
  djnz docPart
  ret
OpenMsg:  DB    "Open: $"
SaveMsg:  DB    "Save: $"
BasType:  DB    "BAS"
