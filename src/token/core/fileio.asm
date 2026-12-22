; One disk file and one serial channel,
; for the editor and for BASIC.

%include "FILENAME.ASM"

; The part that is loaded gives ioCall, to
; call the BDOS, and ioError.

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

Backup:   DB    "~B2"
Temp:     DB    "~B1"
DestExt:  DS    3
Offset:   DB    0
Writing:  DB    0
DiskChan: DB    0
Serial:   DB    0
