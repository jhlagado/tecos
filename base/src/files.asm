; One sequential disk and one serial
; channel. The editor owns the same
; disk slot while BASIC is stopped.

edOpen:
  call edAsk
  ld de,OpenMsg
  call edName
  call edLoad
  jp edShow
edLoad:
  call ioRead
  ld hl,(TextEnd)
  inc hl
  ld (Stage),hl
  ld b,0
edRead:
  push bc
  push hl
  call ioGet
  pop hl
  pop bc
  cp 26
  jr z,edLoaded
  cp 10
  jr nz,edNotLF
  ld a,b
  or a
  ld b,0
  jr nz,edRead
  ld a,13
  jr edStore
edNotLF:
  ld b,0
  cp 13
  jr nz,edAscii
  inc b
  jr edStore
edAscii:
  cp 9
  jr z,edStore
  cp 32
  jp c,ioError
  cp 127
  jp nc,ioError
edStore:
  push af
  ld de,(Clip)
  or a
  sbc hl,de
  jp nc,ioError
  add hl,de
  pop af
  ld (hl),a
  inc hl
  jr edRead
edLoaded:
  ld de,(Stage)
  or a
  sbc hl,de
  ld b,h
  ld c,l
  ex de,hl
  ld de,TextBase
  ld (Cursor),de
  ld a,b
  or c
  jr z,edEmpty
  ldir
edEmpty:
  ld a,26
  ld (de),a
  ld (TextEnd),de
  ld hl,FileFCB
  jp docSet

edSave:
  ld de,SaveMsg
  call edName
  call saveDoc
  jp edShow
saveDoc:
  call ioWrite
  ld hl,TextBase
edSaving:
  ld a,(hl)
  cp 26
  jr z,edSaved
  push hl
  call ioPut
  pop hl
  ld a,(hl)
  inc hl
  cp 13
  jr nz,edSaving
  push hl
  ld a,10
  call ioPut
  pop hl
  jr edSaving
edSaved:
  call ioCommit
  ld hl,DestFCB
  jp docSet
edClean:
  xor a
  ld (Dirty),a
  ret

edName:
  call edMsg
  ld a,14
  call getLine
  ld hl,INBUF+1
  ld b,(hl)
  inc hl
  ld a,b
  or a
  jp z,edShow

; Parse [drive:]name[.ext] at HL, B
; bytes. Reject patterns and the two
; reserved transaction extensions.

ioName:
  push hl
  push bc
  ld hl,FileFCB
  ld (hl),0
  inc hl
  ld b,11
ioPad:
  ld (hl),32
  inc hl
  djnz ioPad
  pop bc
  pop hl
  ld a,b
  or a
  jp z,ioError
  cp 2
  jr c,ioBase
  inc hl
  ld a,(hl)
  dec hl
  cp ':'
  jr nz,ioBase
  ld a,(hl)
  call upper
  sub 'A'
  cp 16
  jp nc,ioError
  inc a
  ld (FileFCB),a
  inc hl
  inc hl
  dec b
  dec b
  jp z,ioError
ioBase:
  ld de,FileFCB+1
  ld c,8
  call ioPart
  ret z
  inc hl
  dec b
  jp z,ioError
  ld de,FileFCB+9
  ld c,3
  call ioPart
  jp nz,ioError
  ld a,(FileFCB+9)
  cp '~'
  jp z,ioError
  ret
ioPart:
  ld a,(hl)
  cp '.'
  jp z,ioError
ioLetter:
  ld a,(hl)
  cp '.'
  jr z,ioDot
  dec c
  jp m,ioError
  call upper
  cp '_'
  jr z,ioValid
  cp '-'
  jr z,ioValid
  cp '0'
  jp c,ioError
  cp '9'+1
  jr c,ioValid
  cp 'A'
  jp c,ioError
  cp 'Z'+1
  jp nc,ioError
ioValid:
  ld (de),a
  inc de
  inc hl
  djnz ioLetter
  xor a
  ret
ioDot:
  or a
  ret

; Swap interpreter vectors around BDOS.
; Preserve the result across the swap.

ioCall:
  ld a,(Running)
  or a
  jp z,5
  push de
  push bc
  call RT_RSW
  pop bc
  pop de
  call 5
  push af
  call RT_RSW
  pop af
  ret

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

; OPEN n,"A:FILE","R" or "W".
; OPEN n,"TTY:" selects serial I/O.

ioNumber:
  rst $08
  call numWord
  call chkByte
  ld a,(de)
  rst $20
  or a
  jp z,ioError
  ret
xOpen:
  call ioNumber
  ld (NewChan),a
  push hl
  call ioUnused
  pop hl
  call comma
  rst $08
  call strTop
  push hl
  ex de,hl
  ld b,(hl)
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  ld a,b
  cp 4
  jr nz,ioDisk
  ld de,TtyName
ioCmp:
  ld a,(hl)
  call upper
  ld c,a
  ld a,(de)
  cp c
  jr nz,ioBack
  inc hl
  inc de
  djnz ioCmp
  ld a,(Serial)
  or a
  jp nz,ioError
  pop hl
  rst $20
  call ioEnd
  ld a,(NewChan)
  ld (Serial),a
  rst $28
ioBack:
  ld a,4
  sub b
  ld e,a
  ld d,0
  or a
  sbc hl,de
  ld b,4
ioDisk:
  ld a,(DiskChan)
  or a
  jp nz,ioError
  call ioName
  pop hl
  rst $20
  call comma
  rst $08
  call strTop
  push hl
  ex de,hl
  ld a,(hl)
  cp 1
  jp nz,ioError
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ld a,(de)
  call upper
  pop hl
  rst $20
  push af
  call ioEnd
  pop af
  push hl
  cp 'R'
  jr z,ioReader
  cp 'W'
  jp nz,ioError
  call ioWrite
  jr ioOpened
ioReader:
  call ioRead
ioOpened:
  ld a,(NewChan)
  ld (DiskChan),a
  pop hl
  rst $28
ioEnd:
  call atEnd
  ret z
  jp synErr
ioUnused:
  ld hl,DiskChan
  cp (hl)
  jp z,ioError
  ld hl,Serial
  cp (hl)
  jp z,ioError
  ret

xClose:
  call ioNumber
  call ioEndNo
  ld de,Serial
  ld a,(de)
  cp b
  jr nz,ioClose
  xor a
  ld (de),a
  rst $28
ioEndNo:
  push af
  call ioEnd
  pop af
  ld b,a
  ret
ioClose:
  ld a,(DiskChan)
  cp b
  jp nz,ioError
  push hl
  call ioFinish
  pop hl
  rst $28
ioFinish:
  xor a
  ld (DiskChan),a
  ld a,(Writing)
  or a
  ret z
  jp ioCommit

xPrFile:
  ld a,1         ; disk must be writable
  call ioSelect
  xor a
  ld (RT_COL),a
  jp xPrint

xInFile:
  xor a          ; disk must be readable
  call ioSelect
  ld b,0
  jp xInNoPr

; A selects read/write. Return with HL
; pointing at the first item.
ioSelect:
  push af
  call ioNumber
  push af
  call comma
  pop af
  ld b,a
  pop af
  ld c,a
  ld a,(Serial)
  cp b
  jr z,ioSer
  ld a,(DiskChan)
  cp b
  jp nz,ioError
  ld a,(Writing)
  cp c
  jp nz,ioError
  ld a,1
  jr ioRoute
ioSer:
  ld a,2
ioRoute:
  ld (Route),a
  ld a,(RT_COL)
  ld (OldCol),a
  ret
ioPrint:
  ld a,(Route)
  or a
  jp z,RT_PRINT
ioChars:
  push bc
  push hl
  ld a,(Route)
  cp 2
  ld a,(hl)
  jr z,ioPunch
  call ioPut
  jr ioNext
ioPunch:
  ld e,a
  ld c,4
  call ioCall
ioNext:
  ld hl,RT_COL
  inc (hl)
  pop hl
  pop bc
  inc hl
  djnz ioChars
  ret
ioEol:
  ld a,(Route)
  or a
  jp z,RT_EOL
  ld hl,Newline
  ld b,2
  jp ioChars
ioReset:
  ld a,(Route)
  or a
  ret z
  ld a,(OldCol)
  ld (RT_COL),a
  xor a
  ld (Route),a
  ret

ioByte:
  ld a,(Route)
  cp 2
  jp nz,ioGet
  ld c,3
  jp ioCall

ioLine:
  ld hl,INBUF+2
  ld b,0
ioGather:
  push hl
  push bc
  call ioByte
  pop bc
  pop hl
  cp 26
  jr nz,ioCheck
  inc b
  dec b
  jp z,ioError
  jr ioGotLn
ioCheck:
  cp 10
  jr nz,ioCR
  ld a,b
  or a
  jr z,ioGather
  jr ioGotLn
ioCR:
  cp 13
  jr z,ioGotLn
  ld c,a
  ld a,b
  cp 80
  jp nc,ioError
  ld (hl),c
  inc hl
  inc b
  jr ioGather
ioGotLn:
  ld a,b
  ld (INBUF+1),a
  jp inBuffer

ioAbortE:
  call ioAbort
  jr ioError

; Only delete the temporary file after
; this session successfully created it.
ioAbort:
  ld a,(Writing)
  or a
  ret z
  xor a
  ld (Writing),a
  ld (DiskChan),a
  call ioTarget
  ld hl,Temp
  call ioTemp
  ld c,19
  jp ioFile

ioError:
  ld a,(Running)
  or a
  ld de,IoMsg
  jp z,edError
  ld b,IoLen
  jp rtError
          DB    52
IoMsg:    DB    "?FILE I/O"
IoLen     EQU   $-IoMsg
          DB    "$"
OpenMsg:  DB    13,10,"Open: $"
SaveMsg:  DB    13,10,"Save: $"
TtyName:  DB    "TTY:"
Backup:   DB    "~B2"
Temp:     DB    "~B1"
DestFCB:  DS    12
Stage     EQU   EdSpaceX+19
Offset:   DB    0
Writing:  DB    0
DiskChan: DB    0
Serial:   DB    0
NewChan:  DB    0
Route:    DB    0
OldCol:   DB    0
