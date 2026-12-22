; One disk file, for the editor and for
; BASIC. Each part has its own copy, with
; its own control block, record and state:
; FileFCB, Record, DestExt, Offset,
; Writing and DiskChan.

%include "FILENAME.ASM"
%include "RECORDS.ASM"
%include "ABORT.ASM"

Backup:   DB    "~B2"
Temp:     DB    "~B1"
