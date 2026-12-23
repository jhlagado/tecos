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
  ld hl,FileFCB
  ld de,DestFCB
  ld bc,12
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
ioTemp:
  ld de,FileFCB+9
  ld bc,3
  ldir
  ret
ioRename:
  ld de,FileFCB+16
  ld bc,12
  ldir
  ld c,23
  call ioFile
  inc a
  ret
ioTarget:
  ld hl,DestFCB
  ld de,FileFCB
  ld bc,12
  ldir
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
  xor a
  call ioTarget
  call ioFind
  jr z,ioMove
  ld hl,DestFCB
  ld de,FileFCB+16
  ld bc,9
  ldir
  ld hl,Backup
  ld bc,3
  ldir
  ld c,23
  call ioFile
  inc a
  jp z,ioAbortE
ioMove:
  call ioTarget
  ld hl,Temp
  call ioTemp
  ld hl,DestFCB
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
  ld hl,DestFCB
  call ioRename
  jp ioAbortE

; Set DMA only for one record. Restore
; the CP/M default on every return.

ioRecord:
  ld de,Record
ioDma:
  push bc
  ld c,26
  call ioCall
  pop bc
  call ioFile
  push af
  ld c,26
  ld de,$80
  call ioCall
  pop af
  ret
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
