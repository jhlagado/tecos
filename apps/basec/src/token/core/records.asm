; Set the DMA address for each record, as
; a native call may have moved it. Leave
; the default one, so that a call of the
; program never writes in the record.
ioRecord:
  push bc
  ld de,(RecAt)
  call ioDma
  pop bc
  call ioFile
  push af
  ld de,$80
  call ioDma
  pop af
  ret
ioDma:
  ld c,26
  jp ioCall
ioFile:
  ld de,(FcbAt)
  jp ioCall

; Open the file with the extension at
; HL, or with ioFind the one that the
; control block names. Z if there is
; none.
ioSeek:
  call ioTemp
ioFind:
  ld hl,(ExtAt)
  inc hl
  inc hl
  inc hl
  ld b,24
  call edZero
  ld c,15
  call ioFile
  inc a
  ret
ioRead:
  call ioFind
  jp z,ioError
  ld hl,128      ; no record yet
ioState:
  ld (Offset),hl ; and Writing
  ret

; Write a sibling .~B1 file. Reserve
; .~B2 for the old version until the
; new one has been renamed successfully.

ioWrite:
  ld hl,(ExtAt)
  ld de,DestExt
  ld bc,3
  ldir
  ld hl,Backup
  call ioAbsent
  ld hl,Temp
  call ioAbsent
  ld c,22
  call ioFile
  inc a
  jp z,ioError
  ld hl,256      ; writing, from 0
  jr ioState
ioAbsent:
  call ioSeek
  jp nz,ioError
  ld a,h
  or a
  ret z
  jp ioError

ioTarget:
  ld hl,DestExt
ioTemp:
  ld de,(ExtAt)
ioExt:
  ld bc,3
  ldir
  ret

; Rename the file, giving it the
; extension at HL. NZ if it is done.
; ioBackTo renames the one with the
; extension at HL to the name asked for.
ioBackTo:
  call ioTemp
  ld hl,DestExt
ioRename:
  push hl
  ld hl,16
  ld de,(FcbAt)
  add hl,de
  ex de,hl
  ld bc,9
  ldir
  pop hl
  call ioExt
  ld c,23
  call ioFile
  inc a
  ret
ioCommit:
  ld a,26
  call ioPut
  ld a,(Offset)
  or a
  jr nz,ioCommit
  ld c,16
  call ioFile
  inc a
  jr z,ioFailed
  ld hl,DestExt
  call ioSeek
  jr nz,ioKeep
  ld a,h
  or a
  jr nz,ioFailed
  ld hl,Temp
  call ioBackTo
  jr z,ioFailed
  jr ioDone
ioKeep:
  ld hl,Backup
  call ioRename
  jr z,ioFailed
ioMove:
  ld hl,Temp
  call ioBackTo
  jr z,ioUndo
ioDone:
  xor a
  ld (Writing),a
  ld hl,Backup
  jr ioErase
ioUndo:
  ld hl,Backup
  call ioBackTo
  jr nz,ioFailed
  xor a          ; Keep both recovery
  ld (Writing),a ; files on disk.
  jp ioError
ioFailed:
  jr ioAbortE

ioGet:
  ld a,(Offset)
  cp 128
  jr c,ioHave
  ld c,20
  call ioRecord
  cp 1
  ld a,26
  ret z
  jp nc,ioError
  xor a
ioHave:
  call ioAddr
  ld a,(hl)
  cp 26
  ret nz
  ld hl,Offset
  dec (hl)       ; sticky text EOF
  ret
ioAddr:
  ld l,a
  ld h,0
  inc a
  ld (Offset),a
  ld de,(RecAt)
  add hl,de
  ret
ioPut:
  push af
  ld a,(Offset)
  call ioAddr
  pop af
  ld (hl),a
  ld a,(Offset)
  cp 128
  ret c
  ld c,21
  call ioRecord
  or a
  jr nz,ioFailed
  ld (Offset),a
  ret
