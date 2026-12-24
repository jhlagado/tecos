; The document and the session. All of it
; outlives a run.

Dirty:    DB    0
Running:  DB    0
Console:  DB    0
; The default drive at the start, 0 for A.
Home:     DB    0
; The row of the cursor and its column.
Cursor:   DW    0
Pos:      DB    0
TextEnd:  DW    0
; While editing, the end of the clipboard
; that starts at Base. During a run, the
; top of the string space, below the
; clipboard, which waits under the names.
Clip:     DW    0
; KeepTop while both the editor and the
; interpreter are in memory. Foot, where
; the editor's work area ends, if only one
; is. Only the high byte is compared.
Base:     DW    KeepTop
; Where the editor waits while the card
; loads the interpreter, so that it comes
; back if the load fails. The high byte is
; 0 if there is no room for it.
SaveAt:   DW    0
; The state of RND goes on from one run
; to the next.
Seed:     DW    $1234,$5A4A
Builder:  DB    "BASEC "
DocName:  DB    "Untitled$"
          DS    6

; The scanner's names and types. See
; LAYOUT.INC for the fields.
LoadTop:  DS    36

; The output column, then a flag that is
; set while a program holds the display.
RT_COL:   DB    0,0

; The open disk file. A write goes to
; its .~B1 file and is on while Writing
; is 1. DiskChan is a program's channel.
; All are 0 when either part starts.
DestExt:  DS    3
Offset:   DB    0
Writing:  DB    0
DiskChan: DB    0

; What a run leaves for the editor: the
; line and the code of its end.
FaultNo:  DW    0
errCode:  DB    0

; The line getLine reads, after its limit
; and its length. The loader has its stack
; here, clear of both parts. The cold
; start uses it first. CP/M has loaded the
; whole file, so move each part to its
; place: the interpreter to where it waits
; and the editor, by way of free memory,
; to where it runs with the rest of the
; cold start after it.
INBUF:
launch:
  ld hl,EditMem
  ld de,KeepTop
  ld bc,EditLen
  ldir
  ld hl,RunMem
  ld de,KeepAt
  ld bc,RunLen
  ldir
  ld hl,KeepTop
  ld de,EditOrg
  ld bc,EditLen
  ldir

; A card error returns from the BDOS. By
; default Tecos would leave for the shell
; and the program in memory would go.
  ld e,255
  ld c,45
  call 5

; The CCP leaves 0 for BASE's drive if the
; command named none.
  ld c,25
  call 5
  ld (Home),a
  inc a
  ld b,a
  ld a,($50)
  or a
  jr nz,launched
  ld a,b
launched:
  ld (LdDrive),a
  jp EditWork
          DS    INBUF+82-$
LdStack:

Clear:    DB    27,"[2J",27,"[H$"
