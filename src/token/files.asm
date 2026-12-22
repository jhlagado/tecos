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

%include "FILENAME.ASM"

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

%include "RECORDS.ASM"

; OPEN n,"A:FILE","R" or "W".
; OPEN n,"TTY:" selects serial I/O.

ioNumber:
  call byteVal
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
%include "ROUTING.ASM"

ioPrint:
  ld a,(Route)
  or a
  jp z,RT_PRINT
%include "CHARS.ASM"
ioEol:
  ld a,(Route)
  or a
  jp z,RT_EOL
  ld hl,Newline
  ld b,2
  jr ioChars
%include "RESETIO.ASM"

%include "READLINE.ASM"

%include "ABORT.ASM"

ioError:
  ld a,(Running)
  or a
  ld de,IoMsg
  jp z,edError
  call rtMsg
          DB    9,52
IoMsg:    DB    "?FILE I/O"
          DB    "$"
OpenMsg:  DB    "Open: $"
SaveMsg:  DB    "Save: $"
TtyName:  DB    "TTY:"
Backup:   DB    "~B2"
Temp:     DB    "~B1"
DestExt:  DS    3
Stage     EQU   CtA+138
Offset:   DB    0
Writing:  DB    0
DiskChan: DB    0
Serial:   DB    0
NewChan:  DB    0
Route:    DB    0
OldCol:   DB    0
