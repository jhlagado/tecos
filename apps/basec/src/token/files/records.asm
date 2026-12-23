; Set the DMA address for each record, as
; a native call may have moved it. Leave
; the default one, so that a call of the
; program never writes in the record.
ioRecord:
  push bc
  ld de,Record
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
  ld de,FileFCB
  jp ioCall
ioFind:
  ld hl,FileFCB+12
  ld b,24
  call edZero
  ld c,15
  call ioFile
  inc a
  ret
ioRead:
  call ioFind
  jp z,ioError
  ld a,128
  ld (Offset),a
  xor a
  ld (Writing),a
  ret

; Write a sibling .~B1 file. Reserve
; .~B2 for the old version until the
; new one has been renamed successfully.

ioWrite:
  ld hl,FileFCB+9
  ld de,DestExt
  ld bc,3
  ldir
  ld hl,Backup
  call ioTemp
  call ioFind
  jp nz,ioError
  ld hl,Temp
  call ioTemp
  call ioFind
  jp nz,ioError
  ld c,22
  call ioFile
  inc a
  jp z,ioError
  xor a
  ld (Offset),a
  inc a
  ld (Writing),a
  ret
ioTarget:
  ld hl,DestExt
ioTemp:
  ld de,FileFCB+9
ioExt:
  ld bc,3
  ldir
  ret

; Rename the file, giving it the
; extension at HL. NZ if it is done.
ioRename:
  push hl
  ld hl,FileFCB
  ld de,FileFCB+16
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
  jp z,ioAbortE
  call ioTarget
  call ioFind
  jr z,ioMove
  ld hl,Backup
  call ioRename
  jp z,ioAbortE
ioMove:
  ld hl,Temp
  call ioTemp
  ld hl,DestExt
  call ioRename
  jr z,ioUndo
  xor a
  ld (Writing),a
  ld hl,Backup
  call ioTemp
  ld c,19
  jp ioFile
ioUndo:
  ld hl,Backup
  call ioTemp
  ld hl,DestExt
  call ioRename
  jp ioAbortE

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
  dec (hl)        ; sticky text EOF
  ret
ioAddr:
  ld l,a
  ld h,0
  inc a
  ld (Offset),a
  ld de,Record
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
  jp nz,ioAbortE
  ld (Offset),a
  ret
