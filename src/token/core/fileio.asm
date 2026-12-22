; One disk file and one serial channel,
; for the editor and for BASIC.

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
%include "ABORT.ASM"

; Close the disk file, keeping what was
; written.
ioFinish:
  xor a
  ld (DiskChan),a
  ld a,(Writing)
  or a
  ret z
  jp ioCommit

ioError:
  ld a,(Running)
  or a
  ld de,IoMsg
  jp z,edError
  call rtMsg
          DB    9,52
IoMsg:    DB    "?FILE I/O$"
Backup:   DB    "~B2"
Temp:     DB    "~B1"
DestExt:  DS    3
Offset:   DB    0
Writing:  DB    0
DiskChan: DB    0
Serial:   DB    0
