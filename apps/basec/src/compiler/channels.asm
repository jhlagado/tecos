; Files and TTY: in a compiled program.
; This is a module of BASEC.RTL. It
; follows the console and transfer
; modules, which start at one address
; with it, so the three have one
; relocation delta. The compiler changes
; words of the console and transfer
; modules to jump here.

; HL points at a string descriptor.
chText:
  ld b,(hl)
  inc hl
  ld e,(hl)
  inc hl
  ld d,(hl)
  ex de,hl
  ret

; A is the byte argument of OPEN.
chOpen:
  call chNum
  ld (NewChan),a
  ld hl,DiskChan
  cp (hl)
  jp z,ioError
  inc hl         ; Serial
  cp (hl)
  jp z,ioError
  ret

; Parse the name before evaluating
; the mode can recycle the string.

chFile:
  ld a,(DiskChan)
  or a
  jp nz,ioError
  call chText
  jp ioName

chMode:
  call chText
  dec b
  jp nz,ioError
  ld a,(hl)
  call upper
  cp 'R'
  jr z,chRead
  cp 'W'
  jp nz,ioError
  call ioWrite
  jr chReady
chRead:
  call ioRead
chReady:
  ld a,(NewChan)
  ld (DiskChan),a
  ret

chTty:
  call chText
  ld a,b
  cp 4
  jp nz,ioError
  ld de,TtyName
chCmp:
  ld a,(hl)
  call upper
  ld c,a
  ld a,(de)
  cp c
  jp nz,ioError
  inc hl
  inc de
  djnz chCmp
  ld a,(Serial)
  or a
  jp nz,ioError
  ld a,(NewChan)
  ld (Serial),a
  ret

chClose:
  call chNum
  ld hl,Serial
  cp (hl)
  jr nz,chDisk
  ld (hl),0
  ret
chDisk:
  dec hl         ; DiskChan
  cp (hl)
  jp nz,ioError
chFinish:
  xor a
  ld (DiskChan),a
  ld a,(Writing)
  or a
  ret z
  jp ioCommit

chNum:
  or a
  jp z,ioError
  ld b,a
  ret

chWrite:
  call chNum
  ld c,1
  call chRoute
  xor a
  ld (RT_COL),a
  ret
chInput:
  call chNum
  ld c,0
chRoute:
%include "ROUTING.ASM"
%include "RESETIO.ASM"

; PRBYTES preserves C and returns HL
; past the text. Console wrap never
; inserts characters into a file.

chPrint:
  ld a,b
  or a
  ret z
  ld a,(Route)
  or a
  jp z,PRLOOP
%include "CHARS.ASM"

; On END, commit before giving the
; program's vectors back to Tecos.

chExit:
  ld hl,0        ; END leaves BASIC
  ld (GOTRAP),hl
  call chFinish
  jp RSTSWAP

; Restore the console before printing
; any error. A trap retains its files.
; An unhandled error rolls back writes.

chRaise:
  push hl        ; current line
  call ioReset
  ld hl,(GOTRAP)
  ld a,h
  or l
  jr nz,chTrap
  push bc
  push de
  call ioAbort
  pop de
  pop bc
  ld hl,0
  jp rgCheck
chTrap:
  push hl
  ld hl,FileMsg
  or a
  sbc hl,de
  ld a,52
  jp z,RGCODE
  pop hl
  jp rgCheck

chFail:
  call ioAbort
  jp RSTSWAP

; BCALL keeps the machine registers
; needed by generated expressions.

ioCall:
  call RSTSWAP
  call BCALL
  push af
  call RSTSWAP
  pop af
  ret
edZero:
  xor a
chZero:
  ld (hl),a
  inc hl
  djnz chZero
  ret

%include "UPPER.ASM"
%include "FILENAME.ASM"
%include "RECORDS.ASM"
%include "ABORT.ASM"
ioError:
  ld hl,(RT_CTX)
  ld de,FileMsg
  ld b,FileLen
  jp RGERROR
FileMsg:  DB    "?FILE I/O ERROR IN "
FileLen   EQU   $-FileMsg
TtyName:  DB    "TTY:"
Backup:   DB    "~B2"
Temp:     DB    "~B1"
DestFCB:  DS    12
FileFCB:  DS    36
Record:   DS    128
Offset:   DB    0
Writing:  DB    0
; Serial must follow DiskChan.

DiskChan: DB    0
Serial:   DB    0
NewChan:  DB    0
Route:    DB    0
OldCol:   DB    0
